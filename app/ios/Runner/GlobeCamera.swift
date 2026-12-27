import Foundation
import simd

// Radians in Earth space. Holding a finger stops both an in-progress flight and
// inertia. There is no easing on a one-finger drag, only on release and zoom.
struct GlobeCamera {
    static let minZoom: Float = 0.87
    static let maxZoom: Float = 6.35
    static let poleLimit = 85 * radians

    private(set) var pose: Pose
    var tilt = true
    var rotation = true
    var inertia = true
    var flights = true
    var elasticity = true
    var targetOffset = V2.zero
    private(set) var offset = V2.zero
    var reducedMotion = false
    var size = V2(402,874)
    private(set) var held = false
    private(set) var velocity = V2.zero
    private var previous: Double?
    private var lastTouch: Double
    private var lastMove: Double = 0
    private var targetLog: Float
    private var rawLog: Float
    private var atLimit = 0
    private var focus: V2?
    private var flight: Flight?

    private struct Flight {
        let from, to: Pose
        let start: Double
        let duration: Float
    }

    init(pose: Pose, at time: Double) {
        self.pose = pose
        targetLog = log(pose.zoom)
        rawLog = targetLog
        lastTouch = time
    }

    var projection: Projection { Projection(pose: pose, size: size, tilt: tilt, offset: offset) }

    var moving: Bool {
        held || flight != nil || simd_distance_squared(offset,targetOffset)>0.000001 || simd_length_squared(velocity) > 0.000004 ||
            abs(log(pose.zoom)-targetLog) > 0.0001
    }

    mutating func begin(at time: Double) {
        held = true
        flight = nil
        lastTouch = time
        lastMove = time
        velocity = .zero
        targetLog = log(pose.zoom)
        rawLog = targetLog
        atLimit = 0
        focus = nil
    }

    private mutating func add(_ delta: V2) {
        pose.longitude = wrapped(pose.longitude+delta.x)
        pose.latitude = clamp(pose.latitude+delta.y,-Self.poleLimit,Self.poleLimit)
    }

    // Solve the change in viewed latitude first, then the residual east-west
    // offset. Near the limb use bounded angular speed to avoid a singularity.
    private mutating func pin(_ anchor: V3, to point: V2, bound: Float) {
        guard let at = projection.hit(point) else { return }
        let change = asin(clamp(anchor.y,-1,1))-asin(clamp(at.y,-1,1))
        add(V2(0,clamp(change,-bound,bound)))
        if let adjusted = projection.hit(point) {
            let turn = wrapped(atan2(anchor.x,anchor.z)-atan2(adjusted.x,adjusted.z))
            add(V2(clamp(turn,-bound,bound),0))
        }
    }

    mutating func pan(from start: V2, to end: V2, at time: Double, throwing: Bool) {
        let initial = pose
        let p = projection
        let delta = (end-start) * (p.distance/p.focal)
        let factor = 1/max(0.34,cos(pose.latitude))
        let fallback = V2(-delta.x*factor,delta.y)
        let limit = min(0.38, max(0.005, simd_length(delta)*3.0))
        if let touched = p.hit(start), p.hit(end) != nil,
           dot(touched, p.eye) > 1.05 {
            pin(touched, to: end, bound: limit)
        } else {
            add(fallback)
        }
        let elapsed = Float(time-lastMove)
        if throwing, elapsed > 0.0005 {
            let change = V2(wrapped(pose.longitude-initial.longitude),pose.latitude-initial.latitude)
            let speed = change/max(0.004,elapsed)
            let target = speed * min(1,4.2/max(0.001,simd_length(speed)))
            velocity += (target-velocity)*(1-exp(-elapsed*28))
        } else if !throwing {
            velocity = .zero
        }
        lastMove = time
        lastTouch = time
    }

    private mutating func zoom(_ amount: Float) {
        let anchor = focus.flatMap { projection.hit($0) }
        pose.zoom = exp(amount)
        if let anchor, let focus { pin(anchor, to: focus, bound: 0.13) }
    }

    static func elastic(_ logZoom: Float) -> Float {
        let clipped = clamp(logZoom,log(minZoom),log(maxZoom))
        let over = logZoom-clipped
        return clipped+over/(1+abs(over)*7.5)
    }

    /// Returns true exactly once per excursion beyond a limit.
    mutating func pinch(ratio: Float, around point: V2, at time: Double) -> Bool {
        guard ratio.isFinite, ratio > 0 else { return false }
        rawLog += log(ratio)
        let hit = rawLog > log(Self.maxZoom) ? 1 : (rawLog < log(Self.minZoom) ? -1 : 0)
        let feedback = hit != 0 && hit != atLimit
        if hit != 0 || (rawLog > log(Self.minZoom)+0.035 && rawLog < log(Self.maxZoom)-0.035) {
            atLimit = hit
        }
        focus = point
        targetLog = elasticity ? Self.elastic(rawLog) : clamp(rawLog,log(Self.minZoom),log(Self.maxZoom))
        let current = log(pose.zoom)
        zoom(current+(targetLog-current)*0.74)
        velocity = .zero
        lastTouch = time
        return feedback
    }

    mutating func end(at time: Double, cancelled: Bool = false) {
        held = false
        if cancelled || time-lastMove > 0.095 || reducedMotion || !inertia { velocity = .zero }
        lastTouch = time
        targetLog = clamp(targetLog,log(Self.minZoom),log(Self.maxZoom))
        rawLog = targetLog
    }

    mutating func fly(to target: Pose, at time: Double, duration: Float = 0.86) {
        held = false
        velocity = .zero
        focus = nil
        lastTouch = time
        targetLog = log(target.zoom)
        rawLog = targetLog
        if reducedMotion || !flights {
            flight = nil
            pose = target
        } else {
            flight = Flight(from: pose,to: target,start: time,duration: duration)
        }
    }

    mutating func doubleTap(_ point: V2, at time: Double) {
        guard let n = projection.hit(point) else { return }
        let zoom: Float = pose.zoom > 5.5 ? 1 : min(Self.maxZoom, max(2.35,pose.zoom*2.1))
        var target = pose
        target.latitude = clamp(asin(n.y),-Self.poleLimit,Self.poleLimit)
        target.longitude = atan2(n.x,n.z)
        target.zoom = zoom
        fly(to: target, at: time)
    }

    mutating func step(at time: Double) {
        let dt = clamp(Float(time-(previous ?? time)),0,0.05)
        previous = time
        if reducedMotion || simd_distance_squared(offset,targetOffset) < 0.00000005 {
            offset = targetOffset
        } else {
            offset += (targetOffset-offset)*(1-exp(-dt*23))
        }
        if !inertia || reducedMotion { velocity = .zero }
        if let path = flight {
            let x = clamp(Float(time-path.start)/path.duration)
            let e = x*x*x*(x*(x*6-15)+10)
            pose.latitude = path.from.latitude + (path.to.latitude-path.from.latitude)*e
            pose.longitude = wrapped(path.from.longitude + wrapped(path.to.longitude-path.from.longitude)*e)
            let za = log(path.from.zoom), zb = log(path.to.zoom)
            pose.zoom = exp(za+(zb-za)*e)
            if x >= 1 { flight = nil; pose = path.to }
            return
        }
        let dz = targetLog-log(pose.zoom)
        if abs(dz)>0.00005 {
            zoom(targetLog-dz*exp(-dt*(held ? 32 : 17)))
        } else if !held {
            focus = nil
            pose.zoom = exp(targetLog)
        }
        guard !held && !reducedMotion else { return }
        let drag: Float = 3.75
        let decay = exp(-dt*drag)
        if simd_length_squared(velocity)>0.000004 {
            add(velocity*((1-decay)/drag))
            velocity *= decay
        } else {
            velocity = .zero
        }
        if rotation {
            let gain = ramp(4,6,Float(time-lastTouch))
            add(V2(gain*dt*0.0105/(pose.zoom*pose.zoom),0))
        }
    }
}
