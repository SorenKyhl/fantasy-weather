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
    var dots: Float = 0
    var dissolve: DuelDissolve = .none
}

/// A comparison is an overlay on the saved viewing frame, independent of
/// normal globe selection and the city-card Back stack.
final class DuelSession {
    let request: DuelRequest
    let returning: Bool
    private let path: DuelFlight
    private let morph: DuelMorph
    private let oldBars: [CityBar]
    private let oldArc: DuelLine?
    private let oldDots: Float
    private let duration: Double
    private var start: Double?
    private let dissolve: Bool
    private var layout: DuelLayout
    private var size: V2
    private var pitch: CameraAxis
    private var lastPitch: Float
    private var last: Double?
    private var holding = false
    private var pinchSpan: Float?
    private var notified = false
    private(set) var settled = false
    private(set) var animating = true

    init(_ request: DuelRequest, cities: [CityPoint], from view: Projection, bars: [CityBar],
         arc: DuelLine?, velocity: DuelVelocity, reduced: Bool, dots: Float = 1,
         returningTo saved: (view: Projection,bars: [CityBar])? = nil) {
        self.request = request
        size = view.size
        oldBars = bars
        oldArc = arc
        oldDots = dots
        let target = DuelLayout(request,cities: cities,size: view.size)
        layout = target
        returning = saved != nil
        let dest = saved.map { DuelPose($0.view) } ?? target.camera
        path = DuelFlight(from: DuelPose(view),to: dest,velocity: velocity,returning: returning)
        pitch = CameraAxis(Double(target.camera.elevation))
        lastPitch = target.camera.elevation
        morph = DuelMorph(from: bars,to: saved?.bars ?? target.bars,path: path,duel: request,returning: returning)
        dissolve = reduced && request.animate
        duration = request.animate ? (dissolve ? 0.22 : path.duration) : 0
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
        if cancelled || sample.count == 0 {
            pinchSpan = nil
            return false
        }
        if sample.count == 2 && sample.span > 0 {
            if let span = pinchSpan { return sample.span < span*0.78 }
            pinchSpan = sample.span
        } else { pinchSpan = nil }
        guard settled, sample.count == 1, let previous, previous.count == 1 else { return false }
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
                return DuelFrame(pose: path.from,bars: oldBars,arc: oldArc,
                                 dots: oldDots,dissolve: .save)
            }
        }
        let elapsed = now-(start ?? now)
        let t = duration > 0 ? clamp(Float(elapsed/duration)) : 1
        settled = t >= 1
        let fade: DuelDissolve = dissolve && !settled ? .blend(1-ramp(0,1,t)) : .none
        animating = !settled
        if !settled && !dissolve {
            let pose = path.sample(elapsed)
            let view = pose.projection(base.size)
            var arc = oldArc
            // Keep the old guide anchored at both ends as it fades. Never
            // restore the list markers for a frame between two rows.
            arc?.style.z *= 1-ramp(0,0.084,t)
            if arc?.style.z == 0 { arc = nil }
            let dots = returning ? oldDots+(1-oldDots)*ramp(0.58,1,t) : oldDots*(1-ramp(0,0.19,t))
            return DuelFrame(pose: pose,bars: morph.sample(t,view: view),arc: arc,dots: dots)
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
        animating = animating || holding || abs(pitch.velocity) > 0.0001
        var line = layout.arc
        if line != nil && request.animate && !dissolve {
            line?.style.x = ramp(0.08,0.43,Float(elapsed-duration))
            animating = animating || elapsed < duration+0.43
        }
        let weather = request.aid == .weather
            ? DuelWeather(leader: request.leader.id,other: request.other.id,unit: layout.weatherUnit) : nil
        return DuelFrame(pose: layout.camera,bars: layout.bars,arc: line,weather: weather,dissolve: fade)
    }
}
