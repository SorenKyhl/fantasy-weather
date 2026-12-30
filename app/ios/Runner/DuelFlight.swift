import Foundation
import simd

private func ease(_ x: Float) -> Float {
    let t = clamp(x)
    return t*t*t*(10+t*(-15+6*t))
}

/// A retarget begins with the tangent velocity of the two most recent
/// pictures, including a pan already in progress on the ordinary globe.
struct DuelVelocity {
    var angular = V3.zero
    var logDistance: Float = 0
    var elevation: Float = 0
    var roll: Float = 0
    var center = V2.zero

    init() {}
    init(_ a: DuelPose, _ b: DuelPose, dt: Double) {
        guard dt > 0.0001 && dt < 0.09 else { return }
        let rate = Float(1/dt)
        let north = cross(cross(a.normal,a.right),cross(b.normal,b.right))
        angular = (cross(a.normal,b.normal)+cross(a.right,b.right)+north)*(0.5*rate)
        logDistance = log(b.distance/a.distance)*rate
        elevation = (b.elevation-a.elevation)*rate
        roll = (b.roll-a.roll)*rate
        center = (b.center-a.center)*rate
    }
}

/// Parallel transport the local east axis along the shorter great-circle
/// route. Apply the remaining heading about the moving vertical. In
/// particular a 180° reversal never flips the horizon through the screen.
struct DuelFlight {
    let from, to: DuelPose
    let velocity: DuelVelocity
    let duration: Double
    private let travel: simd_quatf
    private let heading: Float
    private let pullback: Float

    init(from: DuelPose, to: DuelPose, velocity: DuelVelocity, returning: Bool) {
        self.from = from
        self.to = to
        self.velocity = velocity
        let arc = simd_quatf(from: from.normal, to: to.normal)
        travel = arc
        let carried = arc.act(from.right)
        let yaw = atan2(dot(cross(carried,to.right),to.normal),dot(carried,to.right))
        heading = yaw
        let span = simd_length(from.normal-to.normal)
        // Give a cross-country retarget enough altitude for both places to
        // remain identifiable while heading changes. No overshoot at rest.
        pullback = max(0,0.94*span - 0.48*sqrt(from.distance*to.distance))
        let cost = 0.6*span + 0.23*abs(yaw) + 0.085*abs(log(to.distance/from.distance))
        duration = Double(0.62 + 0.48*clamp(cost)) * (returning ? 0.70 : 1)
    }

    func sample(_ elapsed: Double) -> DuelPose {
        if elapsed <= 0 { return from }
        if elapsed >= duration { return to }
        let t = Float(elapsed/duration)
        let w = ease(t)
        let dt = Float(elapsed)
        func carry(_ speed: Float) -> Float {
            let k = 9+abs(speed)
            return (1-w)*(-expm1(-dt*k))/k
        }
        let speed = length(velocity.angular)
        let residual = simd_quatf(angle: speed*carry(speed),
                                   axis: speed > 1e-6 ? velocity.angular/speed : from.normal)
        let swing = simd_slerp(simd_quatf(angle: 0,axis: from.right),travel,w)
        let n = normalize(residual.act(swing.act(from.normal)))
        let yaw = simd_quatf(angle: heading*w,axis: n)
        let right = normalize(yaw.act(residual.act(swing.act(from.right))))
        let logD = log(from.distance) + w*log(to.distance/from.distance)
            + velocity.logDistance*carry(velocity.logDistance)
        let up = from.elevation + w*(to.elevation-from.elevation)
            + velocity.elevation*carry(velocity.elevation)
        let center = from.center + w*(to.center-from.center) + velocity.center*carry(length(velocity.center))
        let d = exp(logD)+pullback*(16*t*t*(1-t)*(1-t))
        var pose = DuelPose(normal: n,right: right,elevation: up,distance: d,center: center)
        if from.roll != 0 || velocity.roll != 0 {
            pose.roll = from.roll+w*(to.roll-from.roll)+velocity.roll*carry(velocity.roll)
        }
        return pose
    }
}

/// Heights are interpolated relative to the current lens distance. A bar
/// matched at both ends therefore cannot surge in size as we approach it.
struct DuelMorph {
    private struct Column {
        let id: Int
        let from, to: BarInstance
        let start, finish: Float
        let turn: Float
    }
    private let columns: [Column]

    init(from: [CityBar], to: [CityBar], path: DuelFlight, duel: DuelRequest, returning: Bool) {
        func indexed(_ items: [CityBar], distance: Float) -> [Int:BarInstance] {
            Dictionary(uniqueKeysWithValues: items.map { ($0.id,$0.model.scaled(1/distance)) })
        }
        let before = indexed(from,distance: path.from.distance)
        let after = indexed(to,distance: path.to.distance)
        let keys = Set(before.keys).union(after.keys).sorted()
        let center = returning ? path.from.normal : path.to.normal
        let seconds = Float(path.duration)
        columns = keys.compactMap { id in
            guard let item = before[id] ?? after[id] else { return nil }
            let a = before[id] ?? item.absent
            let b = after[id] ?? item.absent
            let far = ramp(0,0.95,length(item.axis-center))
            let start, finish: Float
            if after[id] == nil {
                start = (1-far)*0.048/seconds
                finish = start + 0.132/seconds
            } else if returning {
                start = before[id] == nil ? 0.25+0.24*far : 0
                finish = before[id] == nil ? 0.81+0.19*far : 0.86
            } else {
                start = 0.39
                finish = id == duel.leader.id ? 1 : 0.91
            }
            // A chamfered square repeats every 90 degrees. Choose the
            // closest equivalent tangent to avoid spinning a column.
            let angle = atan2(dot(cross(a.east,b.east),a.axis),dot(a.east,b.east))
            let turn = angle - (angle/(Float.pi/2)).rounded()*(Float.pi/2)
            return Column(id: id,from: a,to: b,start: start,finish: finish,turn: turn)
        }
    }

    func sample(_ fraction: Float, view: Projection) -> [CityBar] {
        columns.compactMap { row in
            let a = row.from, b = row.to
            let t = ease((fraction-row.start)/(row.finish-row.start))
            let angle = t*row.turn
            let east = cos(angle)*a.east+sin(angle)*cross(a.axis,a.east)
            let facing = dot(a.axis,normalize(view.eye-a.axis))
            var ref = a.reference+t*(b.reference-a.reference)
            ref.z *= ramp(0,0.038,facing)
            guard ref.z > 0.002 else { return nil }
            let height = (a.height + t*(b.height-a.height))*view.distance
            let width = (a.halfWidth + t*(b.halfWidth-a.halfWidth))*view.distance
            guard height > 1e-7 && width > 1e-7 else { return nil }
            let pigment = a.pigmentGlow + t*(b.pigmentGlow-a.pigmentGlow)
            ref.x *= view.distance
            return CityBar(id: row.id,model: BarInstance(axisHeight: V4(a.axis,height),
                eastWidth: V4(east,width),pigmentGlow: pigment,reference: ref))
        }
    }
}

private extension BarInstance {
    func scaled(_ factor: Float) -> Self {
        var ref = reference
        ref.x *= factor
        return Self(axisHeight: V4(axis,height*factor),eastWidth: V4(east,halfWidth*factor),
                    pigmentGlow: pigmentGlow,reference: ref)
    }
    var absent: Self {
        Self(axisHeight: V4(axis,0),eastWidth: V4(east,0),
             pigmentGlow: V4(pigmentGlow.x,pigmentGlow.y,pigmentGlow.z,0),reference: V4(0,reference.y,0,reference.w))
    }
}
