import Foundation
import simd

// Animation clocks are in seconds. No step depends on the refresh rate.
enum CastBeat {
    static let tau: Float = 2 * .pi

    // Zero velocity and acceleration where a hold meets a movement.
    static func ease(_ from: Float, _ to: Float, _ t: Float) -> Float {
        let u = clamp((t-from)/(to-from))
        return clamp(u*u*u*(10+u*(6*u-15)))
    }

    static func hold(_ a: Float, _ b: Float, _ c: Float, _ d: Float, _ t: Float) -> Float {
        ease(a,b,t)*(1-ease(c,d,t))
    }

    /// A damped oscillator from rest with an exact end. The envelope
    /// converges before the final trim so it is safe to splice into a hold.
    static func spring(_ t: Float, _ duration: Float, waves: Float = 1.42, drag: Float = 7.2) -> Float {
        guard t > 0 else { return 0 }
        let u = t/duration
        guard u < 1 else { return 1 }
        let w = tau*waves
        return 1-exp(-drag*u)*(cos(w*u)+drag/w*sin(w*u))*(1-ease(0.72,1,u))
    }

    /// Signed follow-through. The first small acceleration is spread
    /// across the first 26 ms so a new accent does not kick the velocity.
    static func ring(_ t: Float, _ duration: Float, waves: Float = 1.68) -> Float {
        let u = t/duration
        guard u > 0, u < 1 else { return 0 }
        return sin(tau*waves*u)*exp(-4.8*u)*ease(0,0.026,t)*(1-ease(0.76,1,u))
    }

    static func blink(_ t: Float, at center: Float, width: Float = 0.19) -> Float {
        hold(center-0.41*width,center-0.04*width,center+0.04*width,center+0.59*width,t)
    }

    static func volume(_ y: Float) -> V3 {
        let x = 1/sqrt(y)
        return V3(x,y,x)
    }
}

/// An interrupted reading keeps the motion of the liquid. The glass
/// bounds constrain the reading, even when the new destination is zero.
struct CastLevel {
    static let duration = 1.2
    private var from: Float
    private(set) var target: Float
    private var velocity: Float = 0
    private var began = 0.0
    private var style: String

    init(_ value: Float, model: String = "") {
        style = model
        from = value
        target = value
    }

    mutating func rise(at time: Double) {
        from = 0
        velocity = 0
        began = time
    }

    // Each material has a different attack and arrival, but the command
    // always settles by 1.2 s. The meniscus is the authoritative reading.
    private var timing: (delay: Float,arrival: Float,rebound: Float) {
        switch style {
        case "snowGauge": return (0.032,0.81,0.058)
        case "rainGauge": return (0,0.66,0.094)
        case "heatGauge": return (0.085,0.764,0.066)
        case "coldGauge": return (0.012,0.915,0.04)
        case "lightning": return (0.222,0.524,0.052)
        default: return (0,0.78,0.075)
        }
    }

    func response(_ now: Double, reduced: Bool) -> CastPulse {
        guard !reduced, from != target else { return .rest }
        let arrival = began+Double(timing.arrival)*Self.duration
        let amount = min(1,0.412+abs(target-from))
        return CastPulse(elapsed: Float(now-arrival),amount: amount)
    }

    private func sample(_ now: Double) -> Float {
        let u = Float((now-began)/Self.duration)
        guard u > 0 else { return from }
        guard u < 1 else { return target }
        // Lift, a little meniscus overshoot and a second, smaller return.
        let f = CastBeat.ease(timing.delay,timing.arrival,u)
        let start = timing.arrival-0.102
        let settle = CastBeat.ring(u-start,1-start,waves: 1.27)
        let coast = u*exp(-11*u)*(1-CastBeat.ease(0.46,0.76,u))
        let room = min(1-target,target)
        let rebound = min(abs(target-from)*timing.rebound,room*0.72)
        let excess = target >= from ? rebound : -rebound
        return clamp(from+(target-from)*f+excess*settle+velocity*coast)
    }

    mutating func read(_ now: Double, reduced: Bool) -> Float {
        guard !reduced else {
            self = Self(target,model: style)
            return target
        }
        return sample(now)
    }

    mutating func set(_ value: Float, at now: Double, reduced: Bool) {
        if reduced { self = Self(value,model: style); return }
        guard target != value else { return }
        let y = sample(now)
        let slope = (y-sample(now-Self.duration/960))*960
        from = y
        velocity = slope
        target = value
        began = now
    }
}

struct CastPulse {
    let elapsed, amount: Float
    static let rest = Self(elapsed: 2,amount: 0)
    var glint: Float { amount*CastBeat.hold(-0.21,0.005,0.071,0.41,elapsed) }
    var reflection: Float { CastBeat.ease(-0.216,0.392,elapsed) }
    var flex: Float { amount*CastBeat.ring(elapsed+0.068,0.69) }
}

/// Choose the rotation direction once per command. A live target can
/// pass 180° from the incoming wrist in mid-blend. Switching to the
/// opposite arc then would be nearly a half-turn in one display frame.
struct CastArc {
    let from, to: simd_quatf
    init(_ a: CastTransform, _ b: CastTransform) {
        from = a.rotation
        let end = b.rotation
        to = simd_dot(from.vector,end.vector) < 0 ? -end : end
    }

    func followsLongArc(_ a: simd_quatf, _ b: simd_quatf) -> Bool {
        let sign = simd_dot(a.vector,from.vector)*simd_dot(b.vector,to.vector)
        return sign*simd_dot(a.vector,b.vector) < 0
    }
}

extension CastTransform {
    // A negative or greater-than-one weight is only used to carry the
    // outgoing tangent for a few milliseconds during an interruption.
    func blended(to end: Self, _ u: Float, arc: CastArc? = nil) -> Self {
        let a = rotation, b = end.rotation
        let spin = arc?.followsLongArc(a,b) == true ? simd_slerp_longest(a,b,u) : simd_slerp(a,b,u)
        return Self(shift: shift+u*(end.shift-shift),
                    size: simd_max(.zero,size+u*(end.size-size)),axis: spin)
    }

    static func blend(_ a: [String:Self], _ b: [String:Self], _ u: Float,
                      arcs: [String:CastArc] = [:]) -> [String:Self] {
        var values = [String:Self](minimumCapacity: max(a.count,b.count))
        for (k,x) in a { values[k] = x.blended(to: b[k] ?? Self(),u,arc: arcs[k]) }
        for (k,y) in b where a[k] == nil { values[k] = Self().blended(to: y,u,arc: arcs[k]) }
        return values
    }
}

extension CastPose {
    /// Keep the first derivative of the outgoing motion. Even an
    /// interruption inside another blend needs only two pose snapshots.
    func mix(_ target: Self, _ u: Float, arcs: [String:CastArc] = [:]) -> Self {
        if u == 0 { return self }
        if u == 1 { return target }
        var result = Self()
        result.expression = simd_clamp(expression+u*(target.expression-expression),V4.zero,V4(repeating: 1))
        result.expression.y = min(result.expression.y,1-result.expression.x)
        result.detail = detail+u*(target.detail-detail)
        result.accent = accent+u*(target.accent-accent)
        result.rise = rise+u*(target.rise-rise)
        result.shadow = max(0,shadow+u*(target.shadow-shadow))
        result.shadowWidth = shadowWidth+u*(target.shadowWidth-shadowWidth)
        result.studio = (studio ?? 0)+u*((target.studio ?? 0)-(studio ?? 0))
        result.light = clamp(light+u*(target.light-light))
        result.joints = CastTransform.blend(joints,target.joints,u,arcs: arcs)
        result.prop = CastProp.blend(prop,target.prop,u)
        return result
    }
}
