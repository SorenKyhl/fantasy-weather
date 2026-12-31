import Foundation

enum RenderQuality: String {
    case automatic, full, efficient
}

/// Keep both ends exact. At a reversal, take the current mix as the
/// starting point so that a manual override can't step the image.
private struct QualityFade {
    private var from: Float
    private var start = -Double.infinity
    private(set) var destination: Float
    private(set) var blend: Float

    init(_ reduced: Bool) {
        from = reduced ? 1 : 0
        destination = from
        blend = from
    }

    mutating func advance(_ reduced: Bool, at time: Double, duration: Double) -> Bool {
        let elapsed = Float((time-start)/duration)
        if elapsed >= 1 { blend = destination }
        else { blend = from + (destination-from)*ramp(0,1,elapsed) }
        let request: Float = reduced ? 1 : 0
        guard request != destination else { return false }
        start = time
        from = blend
        destination = request
        return true
    }
}

/// Lower the cost of the sky first. If the device still needs relief,
/// shade the distant ground on the same grid. Restore terrain before air.
/// Projection, streaming, the limb, depth tests and overlays stay native.
struct AdaptiveQuality {
    static let cooldown = 45.0
    static let fade = 0.36
    static let groundDelay = 1.0
    static let groundFade = 0.30
    private var warm = false
    private var nominalSince, skyReady: Double?
    private var reduceGround = false
    private var distant: Bool
    private var air, terrain: QualityFade
    var destination: Float { air.destination }
    var blend: Float { air.blend }
    var groundDestination: Float { terrain.destination }
    private(set) var groundBlend: Float
    var fading: Bool { blend != destination || terrain.blend != groundDestination }

    init(_ mode: RenderQuality = .automatic, zoom: Float = 1) {
        distant = zoom <= 7
        air = QualityFade(mode == .efficient)
        terrain = QualityFade(mode == .efficient && zoom <= 7)
        groundBlend = terrain.blend
    }

    static func pixels(_ points: CGSize, drawable: CGSize) -> CGSize {
        CGSize(width: min(drawable.width, (points.width*2).rounded()),
               height: min(drawable.height, (points.height*2).rounded()))
    }

    @discardableResult
    mutating func update(at time: Double, heat: ProcessInfo.ThermalState, mode: RenderQuality,
                         pressure: Bool = false, zoom: Float = 1) -> Bool {
        if heat != .nominal || pressure {
            warm = true
            nominalSince = nil
        } else if warm {
            let since = nominalSince ?? time
            nominalSince = since
            if time-since >= Self.cooldown { warm = false }
        }
        let reduceSky = mode == .efficient || (mode == .automatic && warm)
        // Never need two independent fractional resolutions in a draw.
        // On the way back let the ground finish first.
        let skyChanged = air.advance(reduceSky || terrain.blend > 0, at: time, duration: Self.fade)
        if reduceSky && blend == 1 && destination == 1 {
            // A brief thermal notification does not qualify the ground.
            // The GPU signal already requires three consecutive windows.
            if heat == .nominal { skyReady = nil }
            else if skyReady == nil { skyReady = time }
            let sustained = skyReady.map { time-$0 >= Self.groundDelay } ?? false
            if mode == .efficient || heat == .serious || heat == .critical || sustained || pressure {
                reduceGround = true
            }
        } else {
            skyReady = nil
            reduceGround = false
        }

        // At 7× a native pixel is still over a kilometre wide. Use a
        // deadband to avoid running two passes at a stationary zoom, and
        // a spatial envelope for pinches faster than the temporal fade.
        if zoom >= 7 { distant = false }
        if zoom <= 6.4 { distant = true }
        let groundChanged = terrain.advance(reduceGround && distant, at: time, duration: Self.groundFade)
        groundBlend = min(terrain.blend,1-ramp(7,11,zoom))
        return skyChanged || groundChanged
    }
}

/// The live game draws a second, translucent scene above Metal. Budget
/// for it before the first 120 Hz callback. A cold GPU cannot pay for
/// two copies of the ground during a quality change as the card opens.
struct GameScenery {
    private var motion: Float = 0
    private var previous: Double?
    private var restoreAfter = -Double.infinity
    private var compact = false

    // UIKit owns the drawable. Send only the edges of the distance
    // bands once the lens settles. A pan, drag or duel at the current
    // lens needs no resize, and the finger always stays in view points.
    mutating func surface(shared: Bool, zoom: Float, moving: Bool) -> Bool? {
        if shared && moving { return nil }
        let next = shared && (compact ? zoom < 7 : zoom <= 6.4)
        guard compact != next else { return nil }
        compact = next
        return compact
    }

    // The projected terrain and lighting already share a 2x grid in
    // Efficient. Change only its viewport, never its texture allocation,
    // during a flight. Full restores the original inline shading path.
    static func mode(_ preference: RenderQuality, week: Bool) -> RenderQuality {
        week && preference == .automatic ? .efficient : preference
    }

    // The Flutter sheet composites above the drawable. Reserve part of the
    // pixel budget for it while the camera moves. The linear scene retains
    // more samples than the light grid so even thin towers stay readable.
    static func coverage(_ viewport: Float, drawable: SIMD2<Float>, density: Float = 3) -> SIMD2<Float> {
        guard viewport < 1, density > 1.65 else { return drawable }
        let weight = clamp((1-viewport)/0.375)
        let dimensions = drawable*(1-(1-1.65/density)*weight)
        return SIMD2(max(1,dimensions.x.rounded()),max(1,dimensions.y.rounded()))
    }

    mutating func update(at time: Double, moving: Bool, zoom: Float, enabled: Bool) -> Float {
        let dt = Float(max(0,min(1.0/30,time-(previous ?? time))))
        previous = time
        guard enabled else { motion = 0; restoreAfter = -.infinity; return 1 }
        if moving { restoreAfter = time+0.065 }
        motion = clamp(motion + (time < restoreAfter ? 1/0.048 : -1/0.32)*dt)
        // Reach the normal 2x viewport before the native terrain handoff.
        return 1 - 0.375*ramp(0,1,motion)*(1-ramp(5.9,6.4,zoom))
    }
}

/// A full static relight every few frames made the GPU miss the budget
/// even when average cost was low. Sweep the fixed view from top to bottom
/// instead. Adjacent bands use sunlight sampled one short interval apart.
struct SceneryRefresh {
    static let bands = 5
    private var next = 0
    private var last = -Double.infinity

    mutating func rows(at time: Double, height: Int, matching: Bool) -> Range<Int>? {
        let elapsed = time-last
        if !matching || elapsed < 0 || elapsed > 0.12 || height < Self.bands {
            next = 0
            last = time
            return 0..<height
        }
        guard elapsed >= 0.030 else { return nil }
        last = time
        let rows = next*height/Self.bands..<(next+1)*height/Self.bands
        next = (next+1)%Self.bands
        return rows
    }
}

/// Ambient drift, radar and wind can tick slowly when the camera rests.
/// Move back to the interactive request on contact, before the first delta.
struct InteractionClock {
    static let tail = 0.8
    private var lastMotion = -Double.infinity

    mutating func wake(at time: Double) {
        lastMotion = time
    }

    mutating func active(at time: Double, moving: Bool, animating: Bool, scripted: Bool) -> Bool {
        if moving || animating || scripted { wake(at: time) }
        return time-lastMotion < Self.tail
    }
}

/// GPU completion and display callbacks use different queues. Reuse
/// GPUWindow's existing lock to increment three counters, then drain them
/// only when an active window closes. Nothing is published per frame.
struct GlobeGPUCosts {
    private(set) var samples = 0
    private(set) var over = 0
    private var total = 0.0
    var average: Double { samples > 0 ? total/Double(samples) : 0 }

    mutating func add(_ ms:Double, at hz:Int) {
        guard hz > 0, ms > 0, ms.isFinite else { return }
        total += ms
        samples += 1
        if ms > 1000/Double(hz) { over += 1 }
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

    private var costs = GlobeGPUCosts()

    func drain() -> GlobeGPUCosts {
        lock.lock()
        defer { lock.unlock() }
        let result = costs
        costs = GlobeGPUCosts()
        return result
    }

    func add(_ milliseconds: Double, hz: Int, active: Bool = false) -> Double? {
        guard milliseconds > 0 && milliseconds.isFinite else { return nil }
        lock.lock()
        defer { lock.unlock() }
        if active { costs.add(milliseconds,at:hz) }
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
    private var nearCapacity = false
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
        nearCapacity = false
        retry = .infinity
    }

    mutating func updatePower(heat next: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState,
                              lowPower: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled) -> [String:Int]? {
        self.lowPower = lowPower
        let prior = heat
        heat = next
        return prior == next ? nil : ["from":prior.rawValue,"to":next.rawValue]
    }

    // An idle or resumed display is a new trial, at every magnification.
    // A 60 Hz GPU can stay downclocked even with plenty of headroom.
    mutating func beginMotion(at time: Double) {
        if boost || time >= retry { startTrial() }
    }

    mutating func observe(milliseconds: Double, requestedHz: Int = 120, at time: Double = 0) {
        guard milliseconds > 0 && milliseconds.isFinite else { return }
        if !boost {
            // Allow the 60 Hz GPU to downclock. Before a continuous fair
            // run can probe again, reserve 25% for composition for 64
            // frames. A fresh touch after idle still gets its own trial.
            if heat == .fair {
                guard requestedHz == 60 else { return }
                healthyWindows = milliseconds <= 12.5 ? min(8,healthyWindows+1) : 0
                guard healthyWindows == 8 else { return }
            }
            if time >= retry { startTrial() }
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
        if healthyWindows == 30 && heat == .nominal { retryDelay = 4 }
        lateWindows = milliseconds > 9.6 ? lateWindows+1 : max(0,lateWindows-2)
        // A fair phone can still run at 120 Hz. In the sustained trace,
        // the first missed draws followed two consecutive windows at the
        // edge of the budget. Waiting for two 9.6 ms means, then a further
        // five windows at 80 Hz, kept feeding an already saturated queue.
        let warm = heat == .fair
        let saturated = nearCapacity && milliseconds > 1000/120.0
        nearCapacity = milliseconds > 7.6
        if warm ? saturated : lateWindows >= 16 {
            boost = false
            lateWindows = 0
            healthyWindows = 0
            let delay = warm ? max(12,retryDelay) : retryDelay
            retry = time+delay
            retryDelay = min(60,delay*3)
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
        if heat == .critical { return interacting ? 30 : 15 }
        if heat == .serious { return interacting ? 60 : 15 }
        if !interacting { return lowPower ? 20 : 30 }
        guard maximum >= 120 && !lowPower else { return 60 }
        return boost ? 120 : 60
    }
}
