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
    mutating func update(at time: Double, heat: ProcessInfo.ThermalState, mode: RenderQuality) -> Bool {
        if heat != .nominal {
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
    private var rampFrames = 0

    func add(_ milliseconds: Double, hz: Int) -> Double? {
        guard milliseconds > 0 && milliseconds.isFinite else { return nil }
        lock.lock()
        defer { lock.unlock() }
        if rate != hz {
            rate = hz
            count = 0
            total = 0
            rampFrames = hz == 120 ? 24 : 0
        }
        guard hz >= 60 else { return nil }
        // During the initial clock ramp, report whole windows so a cold
        // first drawable cannot cancel the trial. A sustained 12 ms window
        // still backs off. After ramp-up a single 12 ms frame is sufficient.
        if rampFrames > 0 {
            rampFrames -= 1
        } else if hz == 120 && milliseconds > 12 {
            total = 0
            count = 0
            return milliseconds
        }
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
    private var warming = 0
    private var lastTrial = -Double.infinity

    init(heat: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState,
         lowPower: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled) {
        self.heat = heat
        self.lowPower = lowPower
    }

    // A fair phone can still deliver 120 Hz with the smaller sky targets.
    // Reset the previous load estimate during the 360 ms fade. A serious
    // thermal state, Low Power Mode or a severe GPU overrun still wins.
    mutating func changingQuality() {
        guard !hot, !lowPower else { return }
        boost = true
        recentGPU = nil
        warming = 7
    }

    mutating func updatePower() {
        heat = ProcessInfo.processInfo.thermalState
        lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    // At 30 or 60 Hz the phone can lower GPU clocks. Those timings alone
    // must not prevent the next drag at orbit from ever trying ProMotion.
    mutating func beginMotion(at time: Double, zoom: Float) {
        guard zoom <= 1.25, time-lastTrial >= 6, !lowPower, !hot else { return }
        lastTrial = time
        boost = true
        recentGPU = nil
        // One observation per eight frames. Allow up to 200 ms to ramp.
        warming = 3
    }

    mutating func observe(milliseconds: Double, requestedHz: Int = 120) {
        guard milliseconds > 0 && milliseconds.isFinite else { return }
        guard requestedHz >= 60 else { return }
        if requestedHz == 120 && warming > 0 && milliseconds < 12 {
            warming -= 1
            return
        }
        warming = 0
        let value = recentGPU.map { $0*0.8 + milliseconds*0.2 } ?? milliseconds
        recentGPU = value
        // A steady 7.1–7.3 ms still presented on time at 120 Hz in the
        // skyline run. Reserve 9% of the refresh for variation. Keep the
        // separate thermal, low-power and immediate overrun protections.
        if value > 1000.0/120*0.91 || milliseconds > 1000.0/120 {
            boost = false
        } else if value < 5.3 {
            boost = true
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
