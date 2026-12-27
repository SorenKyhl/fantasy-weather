import Foundation

/// Leave headroom for composition. Slow ambient motion costs half as many
/// frames as a one-finger drag. Use hysteresis to avoid hunting between rates.
struct FramePacing {
    private(set) var recentGPU: Double?
    private(set) var boost = true
    private(set) var heat = ProcessInfo.processInfo.thermalState
    private(set) var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    mutating func updatePower() {
        heat = ProcessInfo.processInfo.thermalState
        lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    mutating func observe(milliseconds: Double) {
        guard milliseconds > 0 && milliseconds.isFinite else { return }
        let value = recentGPU.map { $0*0.7 + milliseconds*0.3 } ?? milliseconds
        recentGPU = value
        if value > 6.8 { boost = false }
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
