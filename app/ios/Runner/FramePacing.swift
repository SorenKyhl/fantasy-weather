import Foundation

/// Leave headroom for composition. Slow ambient motion costs half as many
/// frames as a one-finger drag. Use hysteresis to avoid hunting between rates.
struct FramePacing {
    private(set) var recentGPU: Double?
    private(set) var boost = true
    private(set) var heat = ProcessInfo.processInfo.thermalState
    private(set) var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    private var warming = 0
    private var lastTrial = -Double.infinity

    mutating func updatePower() {
        heat = ProcessInfo.processInfo.thermalState
        lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    // At 30 or 60 Hz the phone can lower GPU clocks. Those timings alone
    // must not prevent the next drag at orbit from ever trying ProMotion.
    mutating func beginMotion(at time: Double, zoom: Float) {
        guard zoom <= 1.25, time-lastTrial >= 6, !lowPower, heat == .nominal else { return }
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
        let value = recentGPU.map { $0*0.7 + milliseconds*0.3 } ?? milliseconds
        recentGPU = value
        // A steady 7.1–7.3 ms still presented on time at 120 Hz in the
        // skyline run. Reserve 9% of the refresh for variation. Keep the
        // separate thermal, low-power and immediate overrun protections.
        if value > 1000.0/120*0.91 || milliseconds > 12 { boost = false }
        if value < 5.3 { boost = true }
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
        return maximum >= 120 && boost && heat == .nominal && !lowPower ? 120 : 60
    }
}
