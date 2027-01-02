import Foundation

/// The welcome stage owns this blend. It never edits the weather textures,
/// effect switches, camera, daylight clock or cast playback.
struct WelcomeMood {
    // Same two vectors as WelcomeFrame in Welcome.metal.
    struct Frame: Equatable {
        let weights: V4  // snow, rain, heat, cold
        let timing: V4   // animation seconds, flash, strike X, handedness
    }

    private var from = V4.zero
    private var to = V4.zero
    private var changed = 0.0
    private var started = 0.0
    private var storm = 0.0
    var visible: Bool { from != .zero || to != .zero }

    private func weights(at time: Double) -> V4 {
        let u = ramp(0,0.4,Float(time-changed))
        return u == 1 ? to : from + (to-from)*u
    }

    /// A repeat keeps both clocks and an interruption starts at the color
    /// already on screen. A populated roster always wins a navigation race.
    mutating func select(_ value: Any?, at time: Double, reduced: Bool, hasRoster: Bool) -> Bool {
        let next: V4
        if value == nil || value is NSNull { next = .zero }
        else {
            switch value as? String {
            case "snow": next = V4(1,0,0,0)
            case "rain": next = V4(0,1,0,0)
            case "heat": next = V4(0,0,1,0)
            case "cold": next = V4(0,0,0,1)
            default: return false
            }
        }
        if hasRoster { self = Self(); return true }
        guard next != to else { return true }
        let current = weights(at: time)
        if current == .zero { started = time }
        if current.y == 0 && next.y > 0 { storm = time }
        from = reduced ? next : current
        to = next
        changed = time
        return true
    }

    mutating func sample(at time: Double, reduced: Bool, fixed: Float? = nil) -> Frame? {
        guard visible else { return nil }
        if reduced || time-changed >= 0.4 { from = to }
        let blend = weights(at: time)
        guard blend != .zero else { return nil }
        // One localized flash at the mascot's weatherRain hit (256/600 s).
        // No rapid double flashes. The next cell lights after 2.8 seconds.
        let still: Float? = reduced ? 0.48 : fixed
        let seconds = still ?? Float(max(0,time-started))
        let rain = still ?? Float(max(0,time-storm))
        let phase = rain.truncatingRemainder(dividingBy: 2.8)
        let mirror: Float = rain.truncatingRemainder(dividingBy: 5.6) < 2.8 ? 1 : -1
        let flash = ramp(0.34,0.43,phase)*(1-ramp(0.47,0.83,phase))
        return Frame(weights: blend,timing: V4(seconds,flash,-0.12*mirror,mirror))
    }
}
