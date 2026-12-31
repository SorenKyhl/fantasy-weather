import Foundation
import simd

// Airport observations carry precipitation type, unlike radar reflectivity.
// The three channels can coexist (e.g. +TSRA). Wind points downwind in
// east/north coordinates, in metres per second.
struct CityConditions: Equatable {
    var levels: V3 = .zero
    var wind: V2 = .zero

    init(rain: Float = 0, snow: Float = 0, thunder: Float = 0, wind: V2 = .zero) {
        levels = V3(rain,snow,thunder)
        self.wind = wind
    }

    static func wind(from degrees: Float, knots: Float) -> V2 {
        -0.514444 * knots * V2(sin(degrees*radians),cos(degrees*radians))
    }
}

// Fixed, independent station reports for matched A/B exports. These
// explicit launch options never infer conditions from weekly score totals.
struct WeatherStudy {
    enum Variant: Int {
        case A, B
        var label: String { self == .A ? "A" : "B" }
    }
    static let routes: Set<String> = ["weather", "weatherCost", "weatherViews"]
    // ABBA between matched control frames. Rotate the first variant
    // on every group so no treatment owns the same slot throughout a run.
    static func comparison(_ index: Int) -> Variant? {
        let j = min(index%6,5-index%6)
        return j == 0 ? nil : Variant(rawValue: (j-1+index/6)%2)
    }
    enum Example: String, CaseIterable {
        case rain, snow, lightning
        var city: String {
            switch self {
            case .rain: return "Bangor"
            case .snow: return "Buffalo"
            case .lightning: return "New Orleans"
            }
        }
        var report: CityConditions {
            switch self {
            // KBGR 2026-12-29 11:02Z 03013G25KT +RA BR
            case .rain: return CityConditions(rain: 1,wind: CityConditions.wind(from: 30,knots: 13))
            // KBUF 2026-12-25 20:54Z 27012G29KT +SN BLSN
            case .snow: return CityConditions(snow: 1,wind: CityConditions.wind(from: 270,knots: 12))
            // KMSY 2026-12-23 05:33Z 12005KT +TSRA BR, overhead thunder
            case .lightning: return CityConditions(rain: 1,thunder: 1,wind: CityConditions.wind(from: 120,knots: 5))
            }
        }
    }
    let variant: Variant
    let example: Example?
    let isFixture: Bool
    let still: Bool
    let film: Bool
    let benchmark: Bool

    init(_ env: [String:String] = [:]) {
        let sample = env["GLOBE_LOCAL_STUDY"] ?? ""
        example = Example(rawValue: sample)
        let mode = env["GLOBE_MODE"] ?? ""
        film = mode == "capture" && sample == "film"
        benchmark = Self.routes.contains(mode)
        isFixture = example != nil || sample == "reports" || film || benchmark
        still = isFixture && env["GLOBE_LOCAL_STILL"] == "1"
        variant = isFixture && env["GLOBE_LOCAL_VARIANT"] == "A" ? .A : .B
    }
}

// Mirrors LocalAir in CityWeather.metal. Paired by index with the same
// Tower as the bar shaders. No particle or per-drop state is kept here.
struct WeatherInstance {
    var levels = V4.zero   // observed strengths, focus
    var flow = V4.zero     // downwind displacement, cap growth, seed
    var clock = V4.zero    // seconds, flash, strike ordinal, particle weight
    var style = V4.zero    // display unit in Earth radii, variant, LOD, density
    var active: Bool { levels.x > 0 || levels.y > 0 || levels.z > 0 }
    var dropCount: Int {
        guard clock.w > 0, max(levels.x,levels.y) > 0 else { return 0 }
        return Int(ceil(style.w * (levels.y > levels.x ? 520 : 900)))
    }
}

// Only the blend weights and discrete feedback edges live on the display
// thread. The vertex shader reconstructs each drop from its seed and time.
final class CityWeather {
    static let capacity = 72
    private struct State {
        var report = CityConditions()
        var levels = V3.zero
        var wind = V2.zero
        var focal: Float = 0
        var accumulation: Float = 0
        var pulse: Float = 0
        var bolt = 0
        var entered: Double?
        var departure: (time: Double, focal: Float)?
        var firstFlash: Double?
        var ordinal = -1
        var thunderDue: Double?
    }
    private var stations: [State]
    private let study: WeatherStudy
    private var previous: Double?
    private var pressureSince: Double?
    private var lastWarm = -Double.infinity
    private var density: Float = 1
    private var detail: Float = 1
    private(set) var cells = [WeatherInstance](repeating: WeatherInstance(),count: capacity)
    private(set) var hasWeather = false
    private(set) var visible = GlobeWeatherVisible()
    private(set) var needsMotion = false
    private(set) var feedback = false
    private(set) var flash = V4.zero
    private(set) var focus: Int?
    private(set) var rendered = 0
    private(set) var drops = 0
    // One ordinary subject or two in a duel. Keep the largest four
    // envelopes so the old and new cells can overlap during a handoff.
    private(set) var cloudIndices = SIMD4<Int32>(repeating: -1)
    private(set) var cloudCount = 0

    private func includeCloud(_ i: Int) {
        guard cells[i].style.z > 0.025 else { return }
        var slot = cloudCount
        while slot > 0 && cells[Int(cloudIndices[slot-1])].style.z < cells[i].style.z {
            if slot < 4 { cloudIndices[slot] = cloudIndices[slot-1] }
            slot -= 1
        }
        if slot < 4 {
            cloudIndices[slot] = Int32(i)
            cloudCount = min(4,cloudCount+1)
        }
    }

    init(cities: [CityPoint], study: WeatherStudy) {
        self.study = study
        stations = Array(repeating: State(),count: cities.count)
        if study.isFixture {
            for sample in WeatherStudy.Example.allCases where study.example == nil || study.example == sample {
                if let id = cities.firstIndex(where: { $0.name == sample.city }) {
                    stations[id].report = sample.report
                }
            }
        }
    }

    func replace(_ reports: [CityConditions]) {
        for id in stations.indices {
            stations[id].report = reports.indices.contains(id) ? reports[id] : CityConditions()
        }
    }

    private func candidate(_ bars: [CityBar], selected: Int?, view: Projection, zoom: Float) -> Int? {
        var best = Float.greatestFiniteMagnitude
        var near: Int?
        for bar in bars {
            guard stations.indices.contains(bar.id), stations[bar.id].report.levels != .zero,
                  let point = view.project(bar.model.axis),
                  point.x >= 0, point.x <= view.size.x, point.y >= 0, point.y <= view.size.y else { continue }
            if let selected {
                if bar.id == selected { return selected }
            } else if zoom >= (focus == bar.id ? 2.55 : 2.85) {
                let d = simd_distance(point,view.center)/min(view.size.x,view.size.y)
                let score = d - (focus == bar.id ? 0.08 : 0)
                if score < 0.32 && score < best { best = score; near = bar.id }
            }
        }
        return near
    }

    func update(_ bars: [CityBar], selected: Int?, view: Projection, zoom: Float, settled: Bool,
                time: Double, seconds: Float, fixed: Bool, enabled: Bool, reduced: Bool,
                heat: ProcessInfo.ThermalState, pressure: Bool, variant: WeatherStudy.Variant? = nil,
                pair: DuelWeather? = nil) {
        hasWeather = false
        visible = GlobeWeatherVisible()
        cloudCount = 0
        cloudIndices = SIMD4(repeating: -1)
        rendered = 0
        drops = 0
        needsMotion = false
        feedback = false
        flash = .zero
        let dt = Float(min(0.10,max(0,time-(previous ?? time))))
        previous = time
        // Preserve the curtain while shedding the smaller, more numerous
        // particles first. Hold the lower setting through brief cool spells.
        if heat != .nominal || pressure {
            if pressureSince == nil { pressureSince = time }
            lastWarm = time
        } else if time-lastWarm > 8 { pressureSince = nil }
        let lower = pressureSince != nil
        let age = time-(pressureSince ?? time)
        let farOnly = lower && (age > 6 || (age > 0.35 && (heat == .serious || heat == .critical)))
        density = clamp(density + (lower ? -3.4 : 1.1)*dt,0.35,1)
        detail = clamp(detail + (farOnly ? -2.5 : 1.3)*dt)

        let picked = enabled ? pair?.leader ?? candidate(bars,selected: selected,view: view,zoom: zoom) : nil
        focus = picked
        let instant = fixed || reduced
        let unit = pair?.unit ?? CityBars.displayUnit(zoom)
        let near = pair == nil ? ramp(1.55,4.72,zoom) : 1
        let amount = instant ? 1 : 1-exp(-dt*6.8)
        for id in stations.indices {
            var s = stations[id]
            let report = enabled ? s.report.levels : V3.zero
            s.levels += (report-s.levels)*amount
            if simd_length_squared(s.levels-report) < 0.000001 { s.levels = report }
            s.wind += (s.report.wind-s.wind)*amount
            let close = picked == id || (pair?.other == id && !lower)
            if close && report != .zero && (settled || fixed) {
                if s.entered == nil { s.entered = time }
                s.departure = nil
            } else {
                // A flight or card drag leaves the wind-sheared curtain in
                // place. Retire close work smoothly, even if the camera is
                // still pointed at the same city. Do not carry a pending
                // thunder tap or a missed impact into the next hold.
                if !settled && s.focal > 0 && s.departure == nil {
                    s.departure = (time,s.focal)
                }
                s.entered = nil
                s.firstFlash = nil
                s.thunderDue = nil
                s.ordinal = -1
            }
            let elapsed = Float(time-(s.entered ?? time))
            let target: Float = s.entered == nil ? 0 : (instant ? 1 : ramp(0.065,0.48,elapsed))
            if let departure = s.departure, !instant {
                s.focal = departure.focal*(1-ramp(0,0.14,Float(time-departure.time)))
            } else {
                s.focal += (target-s.focal)*(instant ? 1 : 1-exp(-dt*(target > s.focal ? 13 : 8)))
            }
            if abs(target-s.focal) < 0.001 { s.focal = target }
            // A change of target retracts the old cornice from its last
            // visible height. Re-entering never snaps accumulation to zero.
            let progress = fixed ? seconds : elapsed
            if instant {
                s.accumulation = s.entered == nil ? 0 : (reduced ? 1 : ramp(0.06,1.75,progress))
            } else if s.entered == nil {
                s.accumulation = max(0,s.accumulation-1.8*dt)
            } else {
                s.accumulation = max(s.accumulation,ramp(0.06,1.75,progress))
            }
            if instant { s.pulse = 0 }
            else { s.pulse *= exp(-dt*10) }
            if s.pulse < 0.004 { s.pulse = 0 }
            if s.focal > 0 || s.levels != report || (s.entered != nil && !instant) {
                needsMotion = needsMotion || (!reduced && (s.focal > 0 && detail > 0 || elapsed < 0.7 || s.levels != report))
            }
            stations[id] = s
        }
        for i in 0..<min(Self.capacity,bars.count) {
            let bar = bars[i], id = bar.id
            cells[i] = WeatherInstance()
            guard stations.indices.contains(id) else { continue }
            var s = stations[id]
            guard s.levels != .zero else { continue }
            let emphasis = s.focal
            let body = s.levels * bar.model.reference.z
            let intensity = max(body.x,max(body.y,body.z))
            let scale = clamp(0.072*simd_length(s.wind),0,0.64)
            let drift = s.wind * (scale/max(0.0001,simd_length(s.wind)))
            let close = near*emphasis*detail
            let amount = (0.37+0.63*intensity)*(0.45+0.55*ramp(3,8,zoom))*density
            let flakes = reduced ? Float(0) : close
            let since = fixed ? seconds : Float(time-(s.entered ?? time))
            // The solid roof is the score ruler. Nest the snow cap within
            // its highlight so snow cannot change the apparent winner.
            let growth = emphasis*s.accumulation*detail*(pair == nil ? 1 : 0.12)
            if !reduced, body.z > 0, s.entered != nil, emphasis > 0.45, detail > 0 {
                // A single impact frame followed by an exponential tail.
                let interval = 6.8 - 2.6*Double(s.levels.z)
                let t = Double(since) - 1.20
                if t >= 0 {
                    let number = Int(t/interval)
                    if number != s.ordinal {
                        s.ordinal = number
                        s.bolt = number
                        s.firstFlash = fixed ? time-t.truncatingRemainder(dividingBy: interval) : time
                        if !fixed { s.thunderDue = time + 0.245 }
                    }
                    if let strike = s.firstFlash {
                        let age = fixed ? Float(t.truncatingRemainder(dividingBy: interval)) : Float(time-strike)
                        s.pulse = age < 0.0001 ? 1 : 0.72*exp(-age*10)
                    }
                    if let due = s.thunderDue, time >= due {
                        feedback = time-due < 0.1
                        s.thunderDue = nil
                    }
                }
            } else {
                s.thunderDue = nil
            }
            stations[id] = s
            let pulse = s.pulse < 0.004 ? 0 : s.pulse*emphasis*body.z*detail
            if pulse > flash.w {
                flash = V4(normalize(bar.model.axis+bar.model.east*(0.62*unit)),pulse)
            }
            let treatment: WeatherStudy.Variant = emphasis > 0 && detail > 0 ? (variant ?? study.variant) : .A
            cells[i] = WeatherInstance(
                levels: V4(body,emphasis*detail),
                flow: V4(drift.x,drift.y,growth,Float(id)),
                clock: V4(reduced ? 0 : seconds,pulse,Float(s.bolt),flakes),
                style: V4(unit,Float(treatment.rawValue),close,amount))
            // Use the same front-facing test as focus picking. Reports
            // behind Earth and beyond the viewport are not appearances.
            if let point = view.project(bar.model.axis), point.x >= 0, point.x <= view.size.x,
               point.y >= 0, point.y <= view.size.y {
                visible.include(id,body)
            }
            includeCloud(i)
            rendered += 1
            drops += cells[i].dropCount
            hasWeather = true
        }
    }
}

// Deterministic route for comparing ON and OFF. The film uses the same
// sequence with the holds shortened. Camera motion is the app's flight.
struct WeatherCue {
    let phase: String
    let subject: WeatherStudy.Example?
    let pose: Pose
    let duration: Float

    init(time: Double, film: Bool) {
        let t = time/(film ? 1 : 1.38)
        switch t {
        case ..<0.52:
            phase = "orbit"; subject = .rain; pose = Pose(10,-73,1.02); duration = 0
        case ..<3.12:
            phase = "rain"; subject = .rain; pose = Pose(45.32,-68.82,12.5); duration = 1.38
        case ..<6.04:
            phase = "snow"; subject = .snow; pose = Pose(43.51,-78.74,14); duration = 0.94
        case ..<9.63:
            phase = "lightning"; subject = .lightning; pose = Pose(30.56,-90.28,15); duration = 1.18
        default:
            phase = "exit"; subject = nil; pose = Pose(9,-90,1.02); duration = 1.46
        }
    }
}

struct WeatherComparison {
    let subject: WeatherStudy.Example
    let pose: Pose
    let night: Bool
    let phase: String
    static let dayUTC = ISO8601DateFormatter().date(from: "2026-05-24T21:02:00Z")!
    static let nightUTC = ISO8601DateFormatter().date(from: "2026-05-24T05:18:00Z")!

    // Each of eighteen camera and light setups gets a full second.
    // Only a masked run alternates the drawing modes.
    init(second: Int) {
        let slot = min(17,max(0,second))
        night = slot >= 9
        switch slot%9 {
        case 0: subject = .rain; pose = Pose(10,-73,1.02); phase = "rain-orbit"
        case 1: subject = .rain; pose = Pose(40.3,-68.82,4.65); phase = "rain-mid"
        case 2: subject = .rain; pose = Pose(45.42,-68.82,16); phase = "rain-tilt"
        case 3: subject = .snow; pose = Pose(8.1,-86,1.02); phase = "snow-orbit"
        case 4: subject = .snow; pose = Pose(38.4,-78.7367,4.65); phase = "snow-mid"
        case 5: subject = .snow; pose = Pose(43.56,-78.7367,16); phase = "snow-tilt"
        case 6: subject = .lightning; pose = Pose(-4,-90,1.02); phase = "lightning-orbit"
        case 7: subject = .lightning; pose = Pose(25.65,-90.2778,4.65); phase = "lightning-mid"
        default: subject = .lightning; pose = Pose(30.64,-90.2778,16); phase = "lightning-tilt"
        }
    }
}

struct WeatherReading {
    let variant: String
    let cells, particles: Int
    let pulse: Float
    let haptic, moving, sheet: Bool
    let close: Int
    static let columns = ["city_weather","weather_cells","particles","flash_intensity","thunder_request",
                          "camera_moving","sheet_active","local_clouds"]
    var fields: [String] {
        [variant,String(cells),String(particles),String(pulse),haptic ? "1" : "0",
         moving ? "1" : "0",sheet ? "1" : "0",String(close)]
    }
}
