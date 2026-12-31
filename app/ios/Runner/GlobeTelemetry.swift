import Foundation
import simd

/// These values describe the virtual camera. No screen point, real device
/// location, name, slot, system error text or URL belongs in a tracker event.
struct GlobeViewReading {
    let pose: Pose
    let tilt, bearing: Double

    init(_ camera: GlobeCamera) {
        pose = camera.pose
        tilt = camera.tiltDegrees
        bearing = 0
    }

    init(_ view: DuelPose) {
        pose = view.ground
        tilt = 90-Double(view.elevation/radians)
        let east = V3(cos(pose.longitude),0,-sin(pose.longitude))
        let north = cross(view.normal,east)
        let yaw = atan2(dot(view.right,north),dot(view.right,east))
        bearing = Double(wrapped(yaw+view.roll)/radians)
    }

    func append(_ prefix: String, to fields: inout [String:Any]) {
        func write(_ key: String, _ value: Double) {
            if value.isFinite { fields[prefix+"_"+key] = (value*10000).rounded()/10000 }
        }
        write("lat",Double(pose.latitude/radians))
        write("lon",Double(pose.longitude/radians))
        write("zoom",Double(pose.zoom))
        write("tilt",tilt)
        write("bearing",bearing)
    }
}

struct GlobeHit {
    enum Target: String { case empty, controls, marker, bar, label, toy, inset }
    var target: Target = .empty
    var city: String?
}

/// Accumulate only thresholds and extrema during a gesture. Build the
/// dictionary once at release even when 1 → 2 → 1 fingers are involved.
struct GlobeGesture {
    struct Stroke {
        let start: GlobeViewReading
        let began: Double
        let duel: Bool
        var fingers = 0
        var translation = V2.zero
        var zoom: Float = 0
        var turn: Float = 0
        var panned = false
        var pinched = false
        var rotated = false
        var tilted = false
        var rubberBand = false
        var pinchExit = false
        var explored = false
        var limitFeedback = false
        var radarChanged = false

        mutating func add(_ sample: TouchSample, previous: TouchSample?) {
            fingers = max(fingers,sample.count)
            guard let old = previous, old.count == sample.count, sample.count > 0 else { return }
            translation += sample.point-old.point
            if duel {
                tilted = tilted || (sample.count == 1 && abs(translation.y) > 2)
            } else {
                panned = panned || length_squared(translation) > 49
            }
            guard sample.count == 2, min(old.span,sample.span) > 0 else { return }
            // A pair can be enumerated in either order on successive moves.
            let angle = 2*(sample.angle-old.angle)
            turn += 0.5*atan2(sin(angle),cos(angle))
            zoom += log(sample.span/old.span)
            pinched = pinched || abs(zoom) > 0.012
            rotated = rotated || abs(turn) > 0.035
            if duel && (pinched || rotated) { rubberBand = true }
        }

        func fields(end: GlobeViewReading, at time: Double, cancelled: Bool, coast: Bool,
                    hit: GlobeHit, tap: Bool, double: Bool) -> [String:Any] {
            let rotation = rotated && !pinchExit && (!pinched || abs(turn) > abs(zoom))
            let pinch = !rotation && (pinched || pinchExit || fingers == 2 && !panned && !tilted)
            let kind = double ? "double_tap" : tap ? "tap" : rotation ? "rotate" :
                pinch ? "pinch" : tilted ? "tilt" : "pan"
            var fields: [String:Any] = [
                "kind":kind, "target":hit.target.rawValue, "fingers":fingers,
                "duration_ms":GlobeGesture.ms(time-began), "duel":duel,
                "rubber_band":rubberBand, "pinch_exit":pinchExit, "cancelled":cancelled,
                "coast":coast, "panned":panned, "pinched":pinched || pinchExit,
                "tilted":tilted, "rotated":rotated, "explored":explored,
                "limit_feedback":limitFeedback, "radar_changed":radarChanged
            ]
            fields["city_id"] = hit.city
            start.append("start",to:&fields)
            end.append("end",to:&fields)
            return fields
        }
    }

    private(set) var active: Stroke?
    private var pending: (until: Double, began: Double, start: GlobeViewReading, fields:[String:Any])?

    static func ms(_ duration: Double) -> Int {
        guard duration.isFinite else { return 0 }
        return Int((min(86400,max(0,duration))*1000).rounded())
    }

    mutating func begin(_ sample: TouchSample, previous: TouchSample?,
                        reading: @autoclosure () -> GlobeViewReading, duel: Bool) {
        if active == nil && sample.count > 0 {
            active = Stroke(start:reading(),began:sample.time,duel:duel)
        }
        active?.add(sample,previous:previous)
    }

    mutating func resistance(_ hit: Bool) { if hit { active?.rubberBand = true } }
    mutating func explore() { active?.explored = true }
    mutating func radar() { active?.radarChanged = true }
    mutating func feedback() { active?.limitFeedback = true }
    mutating func exit() {
        active?.pinchExit = true
        active?.rubberBand = true
    }

    /// Single taps keep the exact finger-up snapshot while the existing
    /// recognizer can still turn them into a double tap. No timers, extra
    /// display work or delay in city selection and haptic feedback.
    mutating func flush(at now: Double, force: Bool = false) -> [String:Any]? {
        guard let tap = pending, force || now >= tap.until else { return nil }
        pending = nil
        return tap.fields
    }

    mutating func finish(at time: Double, end: GlobeViewReading, cancelled: Bool = false,
                         coast: Bool = false, hit: GlobeHit = GlobeHit(), tap: Bool = false,
                         double: Bool = false, until: Double? = nil) -> [[String:Any]] {
        guard let stroke = active else { return [] }
        active = nil
        var result = [[String:Any]]()
        var fields = stroke.fields(end:end,at:time,cancelled:cancelled,coast:coast,
                                   hit:hit,tap:tap,double:double)
        if double, let first = pending {
            first.start.append("start",to:&fields)
            fields["duration_ms"] = Self.ms(time-first.began)
            pending = nil
        } else if let previous = flush(at:time,force:true) {
            result.append(previous)
        }
        if tap, !double, !cancelled, let until, until > time {
            pending = (until,stroke.began,stroke.start,fields)
        } else {
            result.append(fields)
        }
        return result
    }
}

struct GlobeFlight {
    let source: String
    let city: String?
    let start: Double

    func properties(_ phase: String, at time: Double) -> [String:Any] {
        var item: [String:Any] = ["phase":phase,"source":source,
                                  "duration_ms":GlobeGesture.ms(time-start)]
        item["city_id"] = city
        return item
    }
}
