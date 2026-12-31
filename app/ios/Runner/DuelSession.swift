import Foundation
import simd

enum DuelDissolve {
    case none
    case save
    case blend(Float)
}

struct DuelWeather {
    let leader, other: Int
    let unit: Float
}

struct DuelFrame {
    let pose: DuelPose
    let bars: [CityBar]
    var arc: DuelLine?
    var weather: DuelWeather?
    var labels: DuelLabelFrame?
    var segment: V4 = .zero
    var dots: Float = 0
    var dissolve: DuelDissolve = .none
}

/// A comparison is an overlay on the saved viewing frame, independent of
/// normal globe selection and the city-card Back stack.
final class DuelSession {
    let request: DuelRequest
    let returning: Bool
    let words: DuelWords?
    private let previousLabels: DuelLabelFrame?
    private let previousSegment: V4
    private let lead: Double
    private let path: DuelFlight
    private let morph: DuelMorph
    private let oldBars: [CityBar]
    private let oldArc: DuelLine?
    private let oldDots: Float
    private let duration: Double
    private var start: Double?
    private let dissolve: Bool
    var reduced: Bool
    private var layout: DuelLayout
    private var size: V2
    private var pitch: CameraAxis
    private var lastPitch: Float
    private var last: Double?
    private var holding = false
    var resisting: Bool { !layout.pitchRange.contains(pitch.goal) }
    var coasting: Bool { settled && !returning && (lens.moving || abs(pitch.velocity) > 0.0001) }
    private var lens = DuelElasticLens()
    private var notified = false
    private(set) var settled = false
    private(set) var animating = true

    init(_ request: DuelRequest, cities: [CityPoint], from view: Projection, bars: [CityBar],
         arc: DuelLine?, velocity: DuelVelocity, reduced: Bool, dots: Float = 1,
         returningTo saved: (view: Projection,bars: [CityBar])? = nil, roll: Float = 0,
         previousLabels: DuelLabelFrame? = nil, previousSegment: V4 = .zero) {
        self.request = request
        size = view.size
        oldBars = bars
        oldArc = arc
        oldDots = dots
        let target = DuelLayout(request,cities: cities,size: view.size)
        layout = target
        returning = saved != nil
        words = request.labels && saved == nil ? DuelWords(request,cities: cities) : nil
        self.previousLabels = previousLabels
        self.previousSegment = previousSegment
        let stationary = abs(velocity.logDistance)+abs(velocity.roll)+abs(velocity.elevation) < 0.001
        // Fade at rest before leaving. When a pinch hands us a moving
        // camera, keep its velocity and fade over the very first frames.
        lead = previousLabels != nil && stationary && !reduced && request.animate ? 0.12 : 0
        let dest = saved.map { DuelPose($0.view) } ?? target.camera
        path = DuelFlight(from: DuelPose(view,roll: roll),to: dest,velocity: velocity,returning: returning)
        pitch = CameraAxis(Double(target.camera.elevation))
        lastPitch = target.camera.elevation
        morph = DuelMorph(from: bars,to: saved?.bars ?? target.bars,path: path,duel: request,returning: returning)
        self.reduced = reduced
        dissolve = reduced && request.animate
        duration = request.animate ? (dissolve ? 0.22 : path.duration) : 0
    }

    // One slow cycle shared by both cities. The idle display rate is
    // sufficient for a 2.4 s pulse. A zero increment leaves the bar alone.
    static func segment(cuts: V2, age: Double, reduced: Bool, animated: Bool) -> V4 {
        guard cuts.x >= 0 || cuts.y >= 0 else { return .zero }
        let alpha = animated && !reduced ? ramp(0,0.26,Float(age)) : 1
        let phase = age.truncatingRemainder(dividingBy: 2.4)*(2*Double.pi/2.4)
        return V4(cuts.x,cuts.y,alpha,reduced ? 0 : -Float(cos(phase)))
    }

    func takeEvent(cities: [CityPoint]) -> [String:String]? {
        guard settled && !notified else { return nil }
        notified = true
        return ["state":returning ? "cleared" : "settled",
                "left":cities[request.left.id].key,"right":cities[request.right.id].key]
    }

    // The caption owns horizontal paging. A vertical drag on the planet
    // changes elevation only. A deliberate zoom-out pinch returns to the row.
    func input(_ sample: TouchSample, previous: TouchSample?, cancelled: Bool) -> Bool {
        guard !returning else { return false }
        if holding && (cancelled || sample.count != 1) {
            pitch.release(drag: 8)
            holding = false
        }
        if lens.input(sample,cancelled: cancelled) { return true }
        guard settled, !cancelled, sample.count == 1, let previous, previous.count == 1 else { return false }
        if !holding { pitch.grab(); holding = true }
        let delta = Double((sample.point.y-previous.point.y)/max(size.y,1))*1.15
        pitch.aim(pitch.goal+delta,interval: sample.time-previous.time)
        return false
    }

    func frame(at now: Double, cities: [CityPoint], base: Projection, list: [CityBar]) -> DuelFrame {
        let dt = min(0.08,max(0,now-(last ?? now)))
        last = now
        if start == nil {
            start = now
            if dissolve {
                return DuelFrame(pose: path.from,bars: oldBars,arc: oldArc,labels: previousLabels,
                                 segment: previousSegment,dots: oldDots,dissolve: .save)
            }
        }
        lens.step(dt)
        let age = now-(start ?? now)
        let elapsed = max(0,age-lead)
        let t = duration > 0 ? clamp(Float(elapsed/duration)) : 1
        settled = t >= 1
        let fade: DuelDissolve = dissolve && !settled ? .blend(1-ramp(0,1,t)) : .none
        animating = !settled
        if !settled && !dissolve {
            var retiring = age < 0.12 ? previousLabels : nil
            let remaining = 1-ramp(0,0.12,Float(age))
            retiring?.alpha *= remaining
            var prior = previousSegment
            prior.z *= remaining
            let pose = lens.apply(path.sample(elapsed),window: layout.window,size: base.size)
            if age < lead {
                return DuelFrame(pose: pose,bars: oldBars,arc: oldArc,labels: retiring,segment: prior,dots: oldDots)
            }
            let view = pose.projection(base.size)
            var arc = oldArc
            // Keep the old guide anchored at both ends as it fades. Never
            // restore the list markers for a frame between two rows.
            arc?.style.z *= 1-ramp(0,0.084,t)
            if arc?.style.z == 0 { arc = nil }
            let dots = returning ? oldDots+(1-oldDots)*ramp(0.58,1,t) : oldDots*(1-ramp(0,0.19,t))
            let items = morph.sample(t,view: view)
            if prior.z > 0 && items.count == 2 && oldBars.count == 2 {
                if items[0].id == oldBars[1].id { prior = V4(prior.y,prior.x,prior.z,prior.w) }
                if !items.allSatisfy({ item in oldBars.contains { $0.id == item.id } }) { prior = .zero }
            } else { prior = .zero }
            return DuelFrame(pose: pose,bars: items,arc: arc,labels: retiring,segment: prior,dots: dots)
        }
        if returning {
            return DuelFrame(pose: DuelPose(base),bars: list,dots: 1,dissolve: fade)
        }

        if holding || pitch.hasInput { pitch.follow(dt,omega: 72) }
        else { pitch.coast(dt,within: layout.pitchRange) }
        let angle = Float(pitch.position)
        if abs(angle-lastPitch) > 0.000001 || size != base.size {
            size = base.size
            lastPitch = angle
            layout = DuelLayout(request,cities: cities,size: size,elevation: angle)
        }
        animating = animating || holding || lens.moving || abs(pitch.velocity) > 0.0001
        var line = layout.arc
        if line != nil && request.animate && !dissolve {
            line?.style.x = ramp(0.08,0.43,Float(elapsed-duration))
            animating = animating || elapsed < duration+0.43
        }
        let weather = request.aid == .weather
            ? DuelWeather(leader: request.leader.id,other: request.other.id,unit: layout.weatherUnit) : nil
        let pose = lens.apply(layout.camera,window: layout.window,size: size)
        var labels: DuelLabelFrame?
        if let words, settled || dissolve {
            // With Reduce Motion the whole new picture, lettering included,
            // already fades in under the outgoing one in the post pass.
            let opacity = request.animate && !dissolve ? ramp(0,0.22,Float(elapsed-duration)) : 1
            labels = DuelLabelFrame(words: words,view: pose.projection(size),window: layout.window,
                                    bars: layout.bars,arc: layout.arc,alpha: opacity)
            animating = animating || opacity < 1
        }
        let segment = Self.segment(cuts: layout.cuts,age: elapsed-duration,
                                   reduced: reduced,animated: request.animate)
        if segment.z > 0 && segment.z < 1 { animating = true }
        return DuelFrame(pose: pose,bars: layout.bars,arc: line,weather: weather,labels: labels,
                         segment: segment,dissolve: fade)
    }
}


/// A comparison has one resting magnification. Retain unbounded finger
/// travel on both axes. Only the lens response compresses it, with slope
/// continuous at zero. Twist rolls about the optical axis, never orbits
/// one of the two cities closer to the eye than its opponent.
struct DuelElasticLens {
    static let dismissal: Float = 0.60
    private var startSpan: Float = 0
    private var contact: TouchSample?
    private var travel = 0.0
    private var turn = 0.0
    private var pinch = CameraAxis(0)
    private var twist = CameraAxis(0)
    private var dismissed = false
    private let tracking = 98.0

    var moving: Bool {
        contact != nil || abs(pinch.position)+abs(twist.position) > 0.00001
            || abs(pinch.velocity)+abs(twist.velocity) > 0.0001
    }

    // Keep raw input unbounded. Spring the *displayed* change, otherwise
    // very large pinches would spend their first frames in the flat tail.
    private func limit(_ value: Double) -> Double { value > 0 ? 0.055 : 0.115 }

    private func recover(_ amount: Double, radius: Double) -> Double {
        // Only a re-grab during the spring needs this inverse. Preserve
        // any inherited velocity even very close to the asymptote.
        radius*tan(min(1.57,max(-1.57,amount/radius)))
    }

    mutating func input(_ sample: TouchSample, cancelled: Bool) -> Bool {
        guard sample.count == 2, sample.span > 0, !cancelled else {
            if contact != nil {
                pinch.release(drag: 0)
                twist.release(drag: 0)
                contact = nil
            }
            return false
        }
        guard !dismissed else { return false }
        defer { contact = sample }
        guard let old = contact else {
            startSpan = sample.span
            pinch.grab(omega: tracking)
            twist.grab(omega: tracking)
            travel = recover(pinch.goal,radius: limit(pinch.goal))
            turn = recover(twist.goal,radius: 0.034)
            return false
        }
        let dt = sample.time-old.time
        travel += 0.67*log(Double(sample.span)/Double(old.span))
        let k = limit(travel)
        pinch.aim(k*atan(travel/k),interval: dt)
        // UITouch enumeration can reverse on any move, adding π to the
        // axis. The doubled angle removes that jump without sorting IDs.
        let delta = 2*Double(sample.angle-old.angle)
        turn += 0.23*atan2(sin(delta),cos(delta))
        twist.aim(0.034*atan(turn/0.034),interval: dt)
        dismissed = sample.span <= startSpan*Self.dismissal
        return dismissed
    }

    mutating func step(_ dt: Double) {
        if contact != nil || pinch.hasInput { pinch.follow(dt,omega: tracking) }
        else { pinch.settle(to: 0,over: dt,omega: 19) }
        if contact != nil || twist.hasInput { twist.follow(dt,omega: tracking) }
        else { twist.settle(to: 0,over: dt,omega: 19) }
    }

    func apply(_ rest: DuelPose, window: V4, size: V2) -> DuelPose {
        guard pinch.position != 0 || twist.position != 0 else { return rest }
        let scale = Float(exp(pinch.position))
        let angle = Float(twist.position)
        var pose = rest
        pose.distance /= scale
        pose.roll += angle
        // Keep the *comparison* centered, not the midpoint on the
        // ground, which would push both roofs toward the header.
        let mid = 0.5*V2(window.x+window.z,window.y+window.w)
        let d = (rest.center*size-mid)*scale
        let shifted = cos(angle)*d + sin(angle)*V2(-d.y,d.x)
        pose.center = (mid+shifted)/size
        return pose
    }
}
