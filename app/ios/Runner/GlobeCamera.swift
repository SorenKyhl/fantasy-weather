import Foundation
import simd

/// Position and its first derivative in the same coordinate system. The lens
/// uses log magnification, so a twofold pinch feels the same at any distance.
struct CameraAxis {
    var position: Double
    var velocity = 0.0
    var goal: Double
    private var sampled: Double
    private var timeLeft = 0.0
    private var fresh = false
    private var drag = 5.0
    private var spring = 10.5
    private var restOffset = 0.0

    init(_ value: Double) {
        position = value
        goal = value
        sampled = value
    }

    var hasInput: Bool { sampled != goal }

    mutating func grab(omega: Double = 94) {
        // Arrest inherited motion over a short travel instead of immediately
        // erasing velocity or pulling back to the exact point of contact.
        goal = position+velocity/omega
        sampled = goal
        timeLeft = 0
        fresh = false
    }

    mutating func translate(_ delta: Double) {
        position += delta
        sampled += delta
        goal += delta
    }

    mutating func aim(_ destination: Double, interval: Double) {
        goal = destination
        // With sparse input, consuming a large delta in one refresh causes
        // repeated accelerate/stop cycles. Spread it over the observed cadence.
        // An isolated move after a pause still starts in the first refresh.
        timeLeft = interval <= 0.16 ? max(0,interval) : 0
        fresh = true
    }

    private mutating func track(_ next: Double, over dt: Double, omega: Double) {
        guard dt > 0 else { return }
        let speed = (next-sampled)/dt
        let offset = position-sampled + speed/omega
        let b = velocity-speed + omega*offset
        let decay = exp(-omega*dt)
        position = next - speed/omega + (offset + b*dt)*decay
        velocity = speed + (velocity-speed - omega*b*dt)*decay
        sampled = next
    }

    // Exact critically damped response to a moving target. A 1/omega lead
    // keeps the fingertip close. Velocity is continuous across every knot.
    mutating func follow(_ dt: Double, omega: Double) {
        fresh = false
        if timeLeft > dt*1.12 {
            track(sampled + (goal-sampled)*dt/timeLeft, over: dt, omega: omega)
            timeLeft -= dt
        } else {
            track(goal, over: dt, omega: omega)
            timeLeft = 0
        }
    }

    mutating func settle(to target: Double, over dt: Double, omega: Double) {
        let error = position-target
        let b = velocity+omega*error
        let decay = exp(-omega*dt)
        position = target + (error+b*dt)*decay
        velocity = (velocity-omega*b*dt)*decay
    }

    mutating func release(drag: Double, spring: Double = 10.5) {
        self.drag = drag
        self.spring = spring
        restOffset = 0
        // At lift coast from the displayed state. Keep a last movement that
        // arrived in this refresh, before it had a chance to render.
        if !fresh { goal = sampled; timeLeft = 0 }
    }

    mutating func releaseLens() {
        let speed = abs(velocity)
        release(drag: 4.8+1.35*speed, spring: 10.5+1.5*max(0,speed-2))
        let range = GlobeCamera.zoomRange
        let d = position-min(range.upperBound,max(range.lowerBound,position))
        // An outward release keeps moving. Start the spring's rest point at
        // the lens and ease it to the edge, avoiding a sudden force spike.
        if d*velocity >= 0 { restOffset = d }
    }

    private mutating func returnLens(to edge: Double, over dt: Double) {
        // Exact solution of x'' + 2w x' + w²(x - edge - r) = 0, r' = -2w r.
        // Damping ratio is one. Both x and x' pass unchanged across release.
        let q = exp(-spring*dt)
        let a = position-edge-restOffset
        let b = velocity+spring*(a+2*restOffset)
        restOffset *= q*q
        position = edge+(a+b*dt)*q+restOffset
        velocity = (b-spring*(a+b*dt))*q-2*spring*restOffset
    }

    private mutating func free(_ dt: Double) {
        position -= velocity*expm1(-drag*dt)/drag
        velocity *= exp(-drag*dt)
    }

    /// Split a frame at the exact boundary time. Both the free coast and the
    /// critical return start with the preceding solution's position and speed.
    /// A deliberate inward flick can cross back into the ordinary coast.
    @discardableResult
    mutating func coast(_ dt: Double, within bounds: ClosedRange<Double>? = nil) -> Bool {
        guard let bounds else { free(dt); return false }
        if position > bounds.upperBound || position < bounds.lowerBound {
            let edge = position > bounds.upperBound ? bounds.upperBound : bounds.lowerBound
            if restOffset != 0 {
                returnLens(to: edge, over: dt)
                return true
            }
            let error = position-edge
            let b = velocity+spring*error
            let back = b*error < 0 ? -error/b : .infinity
            settle(to: edge, over: min(dt,back), omega: spring)
            if back < dt { free(dt-back) }
            return true
        }
        if velocity != 0 {
            let edge = velocity > 0 ? bounds.upperBound : bounds.lowerBound
            let fraction = (edge-position)*drag/velocity
            if fraction >= 0 && fraction < 1 {
                let crossing = -log1p(-fraction)/drag
                if crossing <= dt {
                    free(crossing)
                    settle(to: edge, over: dt-crossing, omega: spring)
                    return true
                }
            }
        }
        free(dt)
        return false
    }

    // Start at the incoming speed. The carried distance approaches a finite
    // value while the quintic blend brings position and speed to rest.
    func flight(to end: Double, elapsed: Double, duration: Double) -> CameraAxis {
        if elapsed >= duration { return CameraAxis(end) }
        let t = max(0,elapsed)
        let x = t/duration
        let blend = x*x*x*(10+x*(-15+6*x))
        let slope = 30*x*x*(1-x)*(1-x)/duration
        let k = 9+abs(velocity)
        let carried = position - velocity*expm1(-k*t)/k
        var next = CameraAxis(carried + (end-carried)*blend)
        next.velocity = velocity*exp(-k*t)*(1-blend) + (end-carried)*slope
        return next
    }
}

struct GlobeCamera {
    static let minZoom: Float = 0.87
    // ~100 km along the centre row, 84.8 m / native pixel on iPhone 15 Pro.
    static let maxZoom: Float = 100
    static let poleLimit = 85 * radians
    static let zoomRange = log(Double(minZoom))...log(Double(maxZoom))
    private static let latitudes = -Double(poleLimit)...Double(poleLimit)

    private var yaw, north, lens: CameraAxis
    private var pitch = CameraAxis(1)
    private var framing = CameraAxis(0)
    var matchup = false
    private var shiftX = CameraAxis(0), shiftY = CameraAxis(0)
    private var previous: Double?
    private var lastTouch: Double
    private var rawLog: Double
    private var lastPan = 0.0
    private var lastPinch = 0.0
    private var focus: V2?
    private var anchorRate = SIMD2<Double>.zero
    private var idleRate = 0.0
    private var trackingLens = false
    private var armed = false
    private var pendingFeedback = false
    private var flight: Flight?
    private(set) var held = false
    private(set) var pinching = false
    var tilt = true
    var rotation = true
    var inertia = true
    var flights = true
    var elasticity = true
    var targetOffset = V2.zero
    var reducedMotion = false
    var size = V2(402,874)

    private struct Flight {
        let yaw, north, lens: CameraAxis
        let longitude, latitude, magnification: Double
        let start, duration: Double
    }

    init(pose: Pose, at time: Double) {
        yaw = CameraAxis(Double(pose.longitude))
        north = CameraAxis(Double(pose.latitude))
        rawLog = log(Double(pose.zoom))
        lens = CameraAxis(rawLog)
        lastTouch = time
    }

    // atan joins the normal range with unit slope and zero curvature. Its
    // derivative 1/(1+(k*x)^2) is positive for every finite finger distance.
    private static func resisted(_ x: Double, within range: ClosedRange<Double>, k: Double) -> Double {
        let edge = min(range.upperBound, max(range.lowerBound,x))
        return edge + atan((x-edge)*k)/k
    }

    static func elastic(_ x: Double) -> Double {
        resisted(x, within: zoomRange, k: 3.7)
    }

    private func pickup(_ x: Double) -> Double {
        let edge = min(Self.zoomRange.upperBound, max(Self.zoomRange.lowerBound,x))
        return edge + tan(min(1.55,max(-1.55,(x-edge)*3.7)))/3.7
    }

    var pose: Pose {
        var p = Pose(0,0,Float(exp(lens.position)))
        p.longitude = Float(atan2(sin(yaw.position),cos(yaw.position)))
        p.latitude = Float(Self.resisted(north.position, within: Self.latitudes, k: 19))
        return p
    }

    // Only used to compare scripted game routes with and without the Flutter
    // overlay. No touch positions, gesture events or user identifiers.
    struct Viewpoint: Codable {
        var time: Double
        var longitude, latitude, logZoom, pitch, framing, x, y: Double
        var selected: Int?
    }

    func snapshot(at time: Double, selected: Int?) -> Viewpoint {
        Viewpoint(time: time,longitude: yaw.position,latitude: north.position,
                  logZoom: lens.position,pitch: pitch.position,framing: framing.position,
                  x: shiftX.position,y: shiftY.position,selected: selected)
    }

    mutating func restore(_ view: Viewpoint) {
        flight = nil
        matchup = true
        yaw = CameraAxis(view.longitude)
        north = CameraAxis(view.latitude)
        rawLog = view.logZoom
        lens = CameraAxis(rawLog)
        pitch = CameraAxis(view.pitch)
        framing = CameraAxis(view.framing)
        shiftX = CameraAxis(view.x)
        shiftY = CameraAxis(view.y)
        targetOffset = offset
    }

    var velocity: V2 {
        let beyond = max(0,abs(north.position)-Double(Self.poleLimit))*19
        return V2(Float(yaw.velocity + anchorRate.x + idleRate),
                  Float((north.velocity + anchorRate.y)/(1+beyond*beyond)))
    }
    var flying: Bool { flight != nil }
    var resisting: Bool {
        !Self.latitudes.contains(north.goal) || (elasticity &&
            (!Self.zoomRange.contains(lens.goal) || !Self.zoomRange.contains(lens.position)))
    }
    var coasting: Bool {
        !held && !flying && inertia && !reducedMotion &&
            (abs(lens.velocity)+abs(yaw.velocity)+abs(north.velocity) > 0.0002 ||
             yaw.hasInput || north.hasInput || lens.hasInput)
    }
    var zoomSpeed: Double { exp(lens.position)*lens.velocity }
    var zoomTarget: Double { exp(lens.goal) }
    var tiltWeight: Float { Float(pitch.position) }
    var tiltDegrees: Double {
        let z = exp(lens.position), a = Projection.tiltDegrees(zoom: z)
        let b = Projection.tiltDegrees(zoom: z, matchup: true)
        return (a + framing.position*(b-a))*pitch.position
    }
    var tiltSpeed: Double {
        let z = exp(lens.position), a = Projection.tiltDegrees(zoom: z)
        let b = Projection.tiltDegrees(zoom: z, matchup: true)
        let da = Projection.tiltSlope(zoom: z), db = Projection.tiltSlope(zoom: z, matchup: true)
        let speed = (da+framing.position*(db-da))*zoomSpeed + (b-a)*framing.velocity
        return speed*pitch.position + (a+framing.position*(b-a))*pitch.velocity
    }
    var offset: V2 { V2(Float(shiftX.position),Float(shiftY.position)) }

    var projection: Projection { projection(for: pose, size: size) }

    func projection(for pose: Pose, size: V2) -> Projection {
        Projection(pose: pose, size: size, tilt: tilt, offset: offset, tiltWeight: tiltWeight,
                   matchup: framing.position)
    }

    var labelsMoving: Bool { moving || idleRate != 0 }

    // Give a resized view or new set of bar tips a stationary interval.
    // Carry any existing idle velocity into the same eased flight as a retarget.
    mutating func delayRotation(at time: Double) {
        if idleRate != 0 && !moving { fly(to: pose,at: time,duration: 0.30) }
        lastTouch = time
    }

    var moving: Bool {
        held || flight != nil || simd_distance_squared(offset,targetOffset)>0.000001 ||
            abs(yaw.velocity)+abs(north.velocity)+abs(lens.velocity)+abs(pitch.velocity)>0.0002 ||
            abs(framing.velocity)>0.0002 ||
            !Self.zoomRange.contains(lens.position) && abs(lens.velocity)>0.000001
    }

    private mutating func carryRotation() {
        yaw.velocity += anchorRate.x+idleRate
        north.velocity += anchorRate.y
        anchorRate = .zero
        idleRate = 0
        focus = nil
    }

    /// The duel borrows the lens, leaving the map and Back stack in place.
    /// The separate flight has already inherited the outgoing velocity.
    mutating func park(at time: Double) {
        let previousMode = matchup
        restore(snapshot(at: time,selected: nil))
        matchup = previousMode
        lastTouch = time
        idleRate = 0
        anchorRate = .zero
        held = false
        pinching = false
        trackingLens = false
        focus = nil
        armed = false
        pendingFeedback = false
    }

    mutating func begin(at time: Double) {
        carryRotation()
        held = true
        flight = nil
        lastTouch = time
        yaw.grab()
        north.grab()
        lens.grab(omega: 78)
        trackingLens = true
        lastPan = time
        pinching = false
        armed = false
    }

    mutating func beginPinch(at time: Double) {
        if !held { begin(at: time) }
        if pinching { return }
        carryRotation()
        pinching = true
        trackingLens = true
        armed = true
        lastPinch = time
        lens.grab(omega: 78)
        rawLog = pickup(lens.goal)
        lastTouch = time
    }

    // Blend from exact globe-space picking to the screen-space fallback near
    // the limb. The latter remains well conditioned when the ray misses.
    private func correction(_ anchor: V3, to point: V2, fallback: V2, bound: Float) -> V2 {
        let p = projection
        guard let at = p.hit(point) else { return fallback }
        let facing = dot(at,normalize(p.eye-at))
        let w = ramp(0.02,0.27,facing)
        // A latitude change rotates about camera right. The component along
        // this axis is invariant, even for an off-center pinch. Solve the
        // remaining circle first, then align longitude without a second ray.
        let east = dot(at,p.right)
        let horizontal = at.z*p.right.x-at.x*p.right.z
        let radius = max(1e-6,hypot(horizontal,at.y))
        let from = atan2(at.y,horizontal)
        let target = asin(clamp(anchor.y/radius,-1,1))
        let a = wrapped(target-from)
        let b = wrapped(.pi-target-from)
        let change = clamp(abs(a) <= abs(b) ? a : b,-bound,bound)
        let aligned = horizontal*cos(change)-at.y*sin(change)
        let turn = wrapped(atan2(anchor.x,anchor.z)-pose.longitude-atan2(east,aligned))
        let exact = V2(clamp(turn,-bound,bound),change)
        return fallback + (exact-fallback)*w
    }

    mutating func pan(from start: V2, to end: V2, at time: Double) {
        let p = projection
        let delta = (end-start)*(p.distance/p.focal)
        let fallback = V2(-delta.x/max(0.34,cos(pose.latitude)),delta.y)
        let bound = min(0.38,max(0.005,simd_length(delta)*3))
        let change = p.hit(start).map {
            correction($0, to: end, fallback: fallback, bound: bound)
        } ?? fallback
        yaw.aim(yaw.goal+Double(change.x), interval: time-lastPan)
        north.aim(north.goal+Double(change.y), interval: time-lastPan)
        lastPan = time
        lastTouch = time
    }

    mutating func pinch(ratio: Float, around point: V2, at time: Double) {
        guard ratio.isFinite, ratio > 0 else { return }
        if !pinching { beginPinch(at: time) }
        rawLog += log(Double(ratio))
        focus = point
        if elasticity {
            lens.aim(Self.elastic(rawLog), interval: time-lastPinch)
        } else {
            // With overtravel disabled, approach the edge from just inside it.
            let shoulder = Double.pi/(2*0.06)
            let inner = (Self.zoomRange.lowerBound+0.06)...(Self.zoomRange.upperBound-0.06)
            lens.aim(Self.resisted(rawLog, within: inner, k: shoulder), interval: time-lastPinch)
        }
        lastPinch = time
        lastTouch = time
    }

    mutating func endPinch(at time: Double) {
        guard trackingLens else { return }
        pinching = false
        trackingLens = false
        lastTouch = time
        lens.releaseLens()
        if !reducedMotion && inertia { return }
        lens.velocity = 0
    }

    mutating func end(at time: Double, cancelled: Bool = false) {
        held = false
        endPinch(at: time)
        lastTouch = time
        let friction = 3.65+0.48*hypot(yaw.velocity,north.velocity)
        yaw.release(drag: friction)
        north.release(drag: friction)
        if cancelled || reducedMotion || !inertia {
            yaw.velocity = 0
            north.velocity = 0
            if cancelled {
                armed = false
                lens.velocity = 0
                yaw.grab()
                north.grab()
                lens.grab(omega: 78)
            }
        }
    }

    mutating func takeLimitFeedback() -> Bool {
        defer { pendingFeedback = false }
        return pendingFeedback
    }

    mutating func fly(to target: Pose, at time: Double, duration: Float = 0.86) {
        carryRotation()
        held = false
        pinching = false
        trackingLens = false
        armed = false
        lastTouch = time
        let longitude = yaw.position+Double(wrapped(target.longitude-pose.longitude))
        let latitude = Double(target.latitude)
        let magnification = log(Double(target.zoom))
        if reducedMotion || !flights {
            flight = nil
            yaw = CameraAxis(longitude)
            north = CameraAxis(latitude)
            lens = CameraAxis(magnification)
        } else {
            // The sampled state is the preceding rendered frame. Advance it
            // immediately on a retarget even when the command arrives at vsync.
            let start = previous.map { time-$0 < 0.075 ? $0 : time } ?? time
            flight = Flight(yaw: yaw, north: north, lens: lens, longitude: longitude, latitude: latitude,
                            magnification: magnification, start: start,
                            duration: max(0.001,Double(duration)))
        }
    }

    @discardableResult
    mutating func doubleTap(_ point: V2, at time: Double) -> Bool {
        guard let n = projection.hit(point) else { return false }
        let zoom: Float = pose.zoom > Self.maxZoom*0.95 ? 1 : min(Self.maxZoom, max(2.35,pose.zoom*2.35))
        var target = pose
        target.latitude = clamp(asin(n.y),-Self.poleLimit,Self.poleLimit)
        target.longitude = atan2(n.x,n.z)
        target.zoom = zoom
        let octaves = abs(log2(zoom / pose.zoom))
        fly(to: target, at: time, duration: 0.86+0.14*max(0,octaves-1.5))
        return true
    }

    mutating func step(at time: Double) {
        let dt = min(0.075,max(0,time-(previous ?? time)))
        let initial = previous == nil
        previous = time
        if initial || reducedMotion {
            shiftX = CameraAxis(Double(targetOffset.x))
            shiftY = CameraAxis(Double(targetOffset.y))
            pitch = CameraAxis(tilt ? 1 : 0)
            framing = CameraAxis(matchup ? 1 : 0)
        } else {
            shiftX.settle(to: Double(targetOffset.x), over: dt, omega: 28)
            shiftY.settle(to: Double(targetOffset.y), over: dt, omega: 28)
            pitch.settle(to: tilt ? 1 : 0, over: dt, omega: 16)
            framing.settle(to: matchup ? 1 : 0, over: dt, omega: 21)
        }
        if let path = flight {
            let t = max(0,time-path.start)
            yaw = path.yaw.flight(to: path.longitude, elapsed: t, duration: path.duration)
            north = path.north.flight(to: path.latitude, elapsed: t, duration: path.duration)
            lens = path.lens.flight(to: path.magnification, elapsed: t, duration: path.duration)
            if t >= path.duration { flight = nil; lastTouch = time }
            return
        }
        guard dt > 0 else { return }
        if held || yaw.hasInput || north.hasInput {
            yaw.follow(dt, omega: 94)
            north.follow(dt, omega: 94)
            if !held {
                let friction = 3.65+0.48*hypot(yaw.velocity,north.velocity)
                yaw.release(drag: friction)
                north.release(drag: friction)
            }
        } else {
            if !inertia || reducedMotion {
                yaw.velocity = 0
                if Self.latitudes.contains(north.position) { north.velocity = 0 }
            }
            yaw.coast(dt)
            north.coast(dt, within: Self.latitudes)
        }
        let old = lens.position
        if trackingLens || lens.hasInput {
            lens.follow(dt, omega: 78)
            if !trackingLens { lens.releaseLens() }
        } else {
            if (!inertia || reducedMotion) && Self.zoomRange.contains(lens.position) { lens.velocity = 0 }
            let returning = lens.coast(dt, within: Self.zoomRange)
            if returning && armed {
                pendingFeedback = true
                armed = false
            }
        }
        anchorRate = .zero
        if let focus, abs(lens.position-old) > 0.0000002 {
            var before = pose
            before.zoom = Float(exp(old))
            let p = projection(for: before, size: size)
            if let anchor = p.hit(focus) {
                let change = correction(anchor, to: focus, fallback: .zero, bound: 0.13)
                yaw.translate(Double(change.x))
                north.translate(Double(change.y))
                anchorRate = SIMD2<Double>(Double(change.x),Double(change.y))/dt
            }
        } else if !trackingLens && abs(lens.velocity) < 0.00001 {
            focus = nil
        }
        if !held && !reducedMotion && rotation {
            let gain = ramp(4,6,Float(time-lastTouch))
            idleRate = Double(gain)*0.0105/exp(2*lens.position)
            yaw.translate(idleRate*dt)
        } else {
            idleRate = 0
        }
    }
}
