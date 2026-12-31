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

/// GPU completion and display callbacks use different queues. Reuse
/// GPUWindow's existing lock to increment three counters, then drain them
/// only when an active window closes. Nothing is published per frame.
struct GlobeGPUCosts {
    private(set) var samples = 0
    private(set) var over = 0
    private var total = 0.0
    var average: Double { samples > 0 ? total/Double(samples) : 0 }

    mutating func add(_ ms:Double, at hz:Int) {
        guard hz > 0, ms > 0, ms.isFinite else { return }
        total += ms
        samples += 1
        if ms > 1000/Double(hz) { over += 1 }
    }
}

struct GlobeBudget {
    private var previous: Double?
    private var lastRate = 0
    private var duration = 0.0
    private var frames = 0
    private var missed = 0
    private var longest = 0.0
    private var priorReport = -Double.infinity

    mutating func pause() { previous = nil }

    /// A callback that could not submit and an absent callback are separate
    /// misses. Do not charge a rate transition or a background interval.
    mutating func frame(at now:Double, hz:Int, submitted:Bool, active:Bool) -> Bool {
        guard active, hz > 0, now.isFinite else { pause(); return false }
        if let before = previous, now > before {
            let dt = min(10,now-before)
            duration += dt
            if hz == lastRate {
                longest = max(longest,dt*1000)
                missed += max(0,Int((dt*Double(hz)).rounded())-1)
            }
        }
        previous = now
        lastRate = hz
        if submitted { frames += 1 } else { missed += 1 }
        return duration >= 10 && now-priorReport >= 10
    }

    mutating func report(gpu:GlobeGPUCosts, thermal:Int) -> [String:Any] {
        let row: [String:Any] = [
            "duration_ms":GlobeGesture.ms(duration), "frames":frames, "over_budget":gpu.over,
            "missed":missed, "requested_hz":lastRate, "gpu_ms":(gpu.average*1000).rounded()/1000,
            "max_ms":(longest*1000).rounded()/1000, "thermal":thermal
        ]
        priorReport = previous ?? priorReport
        duration = 0
        frames = 0
        missed = 0
        longest = 0
        return row
    }
}

/// A durable quality tier, not the transient viewport ramp during a pan.
/// The drawable comes from the texture submitted by Metal. A size request
/// can arrive a few frames ahead of the drawable that actually uses it.
struct GlobeResolution: Equatable {
    let mode: RenderQuality
    let scale: Int
    let sky, ground: Bool

    init(mode:RenderQuality, density:Float, quality:AdaptiveQuality) {
        self.mode = mode
        scale = density >= 2.5 ? 3 : density >= 1.5 ? 2 : 1
        sky = quality.destination == 1
        ground = quality.groundDestination == 1
    }

    private var name: String {
        if scale <= 2 { return "\(scale)x" }
        return ground ? "3x_scene2x" : sky ? "3x_sky2x" : "3x"
    }

    func change(from previous:Self?, hz:Int, thermal:Int) -> [String:Any]? {
        guard let previous, previous != self, previous.name != name || previous.mode != mode else { return nil }
        return ["from":previous.name,"to":name,"mode":mode.rawValue,
                "requested_hz":hz,"thermal":thermal]
    }
}

/// A short fixed-size bit set per effect. Mixed reports survive the
/// transition from curtain to near particles and do not re-fire per flash.
struct GlobeWeatherVisible {
    private var rain = SIMD2<UInt64>.zero, snow = SIMD2<UInt64>.zero, lightning = SIMD2<UInt64>.zero

    mutating func include(_ id:Int, _ levels:V3) {
        guard (0..<CityWeather.capacity).contains(id) else { return }
        let index = id >> 6, flag = UInt64(1) << (id & 63)
        if levels.x > 0.001 { rain[index] |= flag }
        if levels.y > 0.001 { snow[index] |= flag }
        if levels.z > 0.001 { lightning[index] |= flag }
    }

    func appearances(after old:Self, _ emit:(Int,String)->Void) {
        func added(_ ids:SIMD2<UInt64>, _ before:SIMD2<UInt64>, _ effect:String) {
            guard ids != before else { return }
            for index in 0...1 {
                var bits = ids[index] & ~before[index]
                while bits != 0 {
                    emit(index*64+bits.trailingZeroBitCount,effect)
                    bits &= bits-1
                }
            }
        }
        added(rain,old.rain,"rain")
        added(snow,old.snow,"snow")
        added(lightning,old.lightning,"lightning")
    }
}

struct GlobeSubmission {
    let density: Float
    let weather: GlobeWeatherVisible
}

/// Bounded kinds only. Any URL, header, task ID and error text stay local.
enum GlobeLoadReason:String {
    case network, timeout, http, rateLimit = "rate_limit", invalid, decode

    static func classify(status:Int?, error:Error?) -> Self? {
        if status == 429 { return .rateLimit }
        if let status, status >= 300 { return .http }
        switch (error as? URLError)?.code {
        case .cancelled: return nil
        case .timedOut: return .timeout
        default: return error == nil ? .invalid : .network
        }
    }
}

struct GlobeLoadFailures {
    enum Source:String {
        case gibs = "tile_gibs", eox = "tile_eox", bundled = "tile_local"
        case clouds, goes, radar, wind, lightning
    }
    private struct Key:Hashable {
        let source:Source
        let reason:GlobeLoadReason
        func row(_ count:Int) -> [String:Any] {
            ["source":source.rawValue,"reason":reason.rawValue,"count":count]
        }
    }
    private var counts = [Key:Int]()
    private var deadline = Double.infinity
    var pending:Bool { !counts.isEmpty }

    /// Report each new failure kind immediately. A queue of six simultaneous
    /// tiles only adds one trailing row with the remaining count.
    mutating func observe(_ source:Source, _ reason:GlobeLoadReason, at time:Double) -> [String:Any]? {
        if counts.isEmpty { deadline = time+10 }
        let key = Key(source:source,reason:reason)
        if let count = counts[key] {
            counts[key] = count+1
            return nil
        }
        counts[key] = 0
        return key.row(1)
    }

    mutating func flush(at time:Double) -> [[String:Any]] {
        guard pending, time >= deadline else { return [] }
        defer { counts.removeAll(keepingCapacity:true); deadline = .infinity }
        return counts.compactMap { $0.value > 0 ? $0.key.row($0.value) : nil }
    }
}
