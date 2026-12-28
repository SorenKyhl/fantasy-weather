import Foundation

enum RenderQuality: String {
    case automatic, full, efficient
}

/// Only the cloud and atmosphere targets change size. The drawable,
/// projection, surface footprint, labels and picking always stay native.
struct SkyQuality {
    static let cooldown = 45.0
    static let fade = 0.36
    private var warm = false
    private var nominalSince: Double?
    private var from: Float = 0
    private var start = -Double.infinity
    private(set) var destination: Float
    private(set) var blend: Float

    init(_ mode: RenderQuality = .automatic) {
        blend = mode == .efficient ? 1 : 0
        destination = blend
    }

    static func pixels(_ points: CGSize, drawable: CGSize) -> CGSize {
        CGSize(width: min(drawable.width, (points.width*2).rounded()),
               height: min(drawable.height, (points.height*2).rounded()))
    }

    /// Start every automatic launch at full detail. A new warm notification
    /// restarts the nominal dwell even after 44 seconds of cooling.
    @discardableResult
    mutating func update(at time: Double, heat: ProcessInfo.ThermalState, mode: RenderQuality,
                         pressure: Bool = false) -> Bool {
        if heat != .nominal || pressure {
            warm = true
            nominalSince = nil
        } else if warm {
            let since = nominalSince ?? time
            nominalSince = since
            if time-since >= Self.cooldown { warm = false }
        }

        let request: Float = mode == .efficient || (mode == .automatic && warm) ? 1 : 0
        let elapsed = Float((time-start)/Self.fade)
        if elapsed >= 1 { blend = destination }
        else { blend = from + (destination-from)*ramp(0,1,elapsed) }
        guard request != destination else { return false }
        start = time
        from = blend
        destination = request
        return true
    }
}

/// Report the whole eight-frame window. A single sample every eight frames
/// can repeatedly hit the cost of a texture upload or a Flutter transition.
/// Metal calls this from its completion handlers, off the display thread.
final class GPUWindow {
    private let lock = NSLock()
    private var rate = 0
    private var count = 0
    private var total = 0.0

    func add(_ milliseconds: Double, hz: Int) -> Double? {
        guard milliseconds > 0 && milliseconds.isFinite else { return nil }
        lock.lock()
        defer { lock.unlock() }
        if rate != hz {
            rate = hz
            count = 0
            total = 0
        }
        guard hz >= 60 else { return nil }
        // Let each window cover eight actual frames, even when one of
        // them includes a cold pipeline, page upload or overlay transaction.
        total += milliseconds
        count += 1
        guard count == 8 else { return nil }
        let mean = total/8
        total = 0
        count = 0
        return mean
    }
}

/// Leave headroom for composition. Slow ambient motion costs half as many
/// frames as a one-finger drag. Use hysteresis to avoid hunting between rates.
struct FramePacing {
    private(set) var recentGPU: Double?
    private(set) var boost = true
    private(set) var heat: ProcessInfo.ThermalState
    private(set) var lowPower: Bool
    // Cold shader work and low clocks can fill the first window at 40+ ms.
    // Only estimate steady state after the display has run up to speed.
    private var warming = 8
    private var pressureWindows = 0
    private var lateWindows = 0
    private var retry = Double.infinity
    private var retryDelay = 4.0
    private var healthyWindows = 0
    var pressure: Bool { pressureWindows >= 3 }

    init(heat: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState,
         lowPower: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled) {
        self.heat = heat
        self.lowPower = lowPower
    }

    mutating func changingQuality() {
        retryDelay = 4
        startTrial()
    }

    private mutating func startTrial() {
        guard !hot, !lowPower else { return }
        boost = true
        recentGPU = nil
        warming = 8
        lateWindows = 0
        healthyWindows = 0
        pressureWindows = 0
        retry = .infinity
    }

    mutating func updatePower() {
        heat = ProcessInfo.processInfo.thermalState
        lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    // An idle or resumed display is a new trial, at every magnification.
    // A 60 Hz GPU can stay downclocked even with plenty of headroom.
    mutating func beginMotion(at time: Double) {
        if boost || time >= retry { startTrial() }
    }

    mutating func observe(milliseconds: Double, requestedHz: Int = 120, at time: Double = 0) {
        guard milliseconds > 0 && milliseconds.isFinite else { return }
        if requestedHz == 60, !boost, time >= retry {
            startTrial()
            return
        }
        guard requestedHz == 120, boost else { return }
        if warming > 0 {
            warming -= 1
            return
        }
        let value = recentGPU.map { $0*0.7 + milliseconds*0.3 } ?? milliseconds
        recentGPU = value
        // Try the smaller cloud/air buffers before reducing refresh. Give
        // clock changes and the cross-fade room to complete. Isolated late
        // frames or one UI transition cannot strand the display at 60.
        pressureWindows = value > 7.60 && milliseconds > 7.60 ? min(3,pressureWindows+1) : 0
        healthyWindows = milliseconds <= 8.33 ? min(30,healthyWindows+1) : 0
        if healthyWindows == 30 { retryDelay = 4 }
        lateWindows = milliseconds > 9.6 ? lateWindows+1 : max(0,lateWindows-2)
        if lateWindows >= 16 {
            boost = false
            // A warm device forced to Full may actually need 60. Space
            // failed trials apart instead of hitching every four seconds.
            retry = time+retryDelay
            retryDelay = min(60,retryDelay*3)
        }
    }

    var thermalName: String {
        switch heat {
        case .nominal: return "nominal"
        case .fair: return "fair"
        case .serious: return "serious"
        case .critical: return "critical"
        @unknown default: return "unknown"
        }
    }

    var hot: Bool { heat == .critical || heat == .serious }

    func rate(maximum: Int, interacting: Bool) -> Int {
        if hot { return interacting ? 30 : 15 }
        if !interacting { return lowPower ? 20 : 30 }
        return maximum >= 120 && boost && !lowPower ? 120 : 60
    }
}
