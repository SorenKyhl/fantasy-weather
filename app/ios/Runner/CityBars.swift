import Foundation
import simd

enum BarMetric: String, CaseIterable {
    case rain, snow, temperature

    // Paper D pigments, converted once from sRGB to linear scene light.
    var pigment: V3 {
        switch self {
        case .rain: return Self.linear(0x5B9DFF)
        case .snow: return Self.linear(0x7FE3F5)
        case .temperature: return Self.linear(0xFF8E6B)
        }
    }
    private static func linear(_ hex: Int) -> V3 {
        func channel(_ shift: Int) -> Float {
            let x = Float((hex >> shift) & 255) / 255
            return x <= 0.04045 ? x/12.92 : pow((x+0.055)/1.055, 2.4)
        }
        return V3(channel(16),channel(8),channel(0))
    }
}

enum BarPeriod: String { case week, season }

/// Dimensionless display heights. One is the city's own scoring normal.
/// Retain a short plinth for a measured zero. Missing data has no geometry.
struct BarComparison {
    let actual, normal, glow: Float

    init?(metric: BarMetric, observed: Float, baseline: Float) {
        guard observed.isFinite && baseline.isFinite else { return nil }
        if metric == .temperature {
            // Signed Fahrenheit departure. Both warm and cold weeks remain
            // above ground, with the zero departure marked by the white tick.
            let delta = observed - baseline
            normal = 1
            actual = 1 + 0.88*tanh(delta/6.5)
            glow = ramp(4,9,delta)
        } else {
            guard observed >= 0, baseline >= 0 else { return nil }
            let foot: Float = 0.16
            normal = baseline == 0 ? foot : 1
            if baseline == 0 {
                actual = observed > 0 ? 2.06 : foot
                glow = observed > 0 ? 1 : 0
            } else {
                // Bounded, monotone mapping through (1,1). A storm several
                // times the local normal cannot swallow the rest of the draft.
                let ratio = observed/baseline
                let power = pow(ratio,1.70)
                actual = foot + 1.90*power / (1.90/(1-foot)-1+power)
                glow = ramp(1.30,1.95,ratio)
            }
        }
    }
}

struct BarInstance {
    // One GPU instance. Unit radial and east directions define the local
    // tangent frame. All lengths are in Earth radii.
    let axisHeight, eastWidth, pigmentGlow, reference: V4

    var axis: V3 { V3(axisHeight.x, axisHeight.y, axisHeight.z) }
    var east: V3 { V3(eastWidth.x,eastWidth.y,eastWidth.z) }
    var height: Float { axisHeight.w }
    var halfWidth: Float { eastWidth.w }
    var tick: Float { reference.x }
    var tip: V3 { axis * (1 + height) }
}

struct CityBar {
    let id: Int
    let model: BarInstance

    /// First choose the closest solid along the camera ray. The fallback
    /// includes the hollow part of an outline and expands short bars to a
    /// comfortable finger target. Both use the exact last rendered geometry.
    static func pick(_ point: V2, in bars: [CityBar], projection p: Projection) -> Int? {
        let xy = (point-p.center)/p.focal
        let ray = normalize(p.forward+p.right*xy.x-p.up*xy.y)
        var hit: (id: Int, distance: Float)?
        var touch: (id: Int, distance: Float)?
        for bar in bars {
            let m = bar.model
            guard let a = p.project(m.axis), let b = p.project(m.axis*(1+max(m.height,m.tick))) else { continue }
            let d = b-a
            let t = clamp(dot(point-a,d)/max(0.0001,dot(d,d)))
            let distance = simd_distance(point,a+d*t)
            let width = m.halfWidth * p.focal/max(0.01,dot(m.tip-p.eye,p.forward))
            guard distance <= max(22,width*1.7+6) else { continue }
            if distance < (touch?.distance ?? .infinity) { touch = (bar.id,distance) }
            let local = simd_float3x3(columns: (m.east, cross(m.axis,m.east), m.axis)).transpose
            let origin = local*(p.eye-m.axis)
            let direction = local*ray
            let span = V3(m.halfWidth,m.halfWidth,m.height*0.5)
            let center = V3(0,0,span.z)
            var entry: Float = 0, exit = Float.infinity
            for i in 0..<3 {
                let delta = center[i]-origin[i]
                if abs(direction[i]) < 1e-7 {
                    if abs(delta) > span[i] { exit = -1 }
                } else {
                    let u = (delta-span[i])/direction[i], v = (delta+span[i])/direction[i]
                    entry = max(entry,min(u,v))
                    exit = min(exit,max(u,v))
                }
            }
            if entry <= exit && entry < (hit?.distance ?? .infinity) { hit = (bar.id,entry) }
        }
        return hit?.id ?? touch?.id
    }
}

/// Data arrives from the Flutter roster once. Animate on the native display
/// clock with no round trips for frames or touch positions.
struct CityBars {
    private struct Tower {
        let id: Int
        let axis, east, pigment: V3
        let roster: DraftRoster
        let value: BarComparison
    }
    private var rows: [String: Any] = [:]
    private var towers: [Tower] = []
    private var outgoing: [(tower: Tower, height: Float)] = []
    private var start = -Double.infinity
    private var transition = 0.0
    private var pairedDraft = false
    private var lastDeparture = -Double.infinity
    private static let retract = 0.135
    private static let stagger = 0.026
    private(set) var metric: BarMetric = .rain
    private(set) var period: BarPeriod = .week
    private(set) var enabled = false
    static let orbit = Pose(6,-86.5,1)
    static let skyline = Pose(29,-92.6,4.97)

    mutating func load(_ tables: [String: Any], metric: BarMetric, period: BarPeriod) {
        rows = tables
        self.metric = metric
        self.period = period
    }

    mutating func set(_ visible: Bool, metric next: BarMetric, period span: BarPeriod,
                      cities: [CityPoint], at now: Double, immediate: Bool = false) {
        guard visible != enabled || next != metric || span != period else { return }
        // Snapshot the current heights. A second change during growth
        // retracts from the actual displayed height of each column.
        var current: [(Tower, Float)] = []
        if !immediate { visit(at: now, reduced: false) { current.append(($0,$1)) } }
        outgoing = current
        transition = now
        start = immediate ? -Double.infinity : now + (outgoing.isEmpty ? 0 : Self.retract)
        lastDeparture = start + Self.stagger*Double(current.map { $0.0.id }.max() ?? 0)
        enabled = visible
        pairedDraft = cities.count > 8
        metric = next
        period = span
        towers = []
        guard visible else { return }
        let pigment = metric.pigment
        for (id,city) in cities.enumerated() {
            guard let data = rows[city.name] as? [String: Any],
                  let series = data[metric.rawValue] as? [String: Any],
                  let row = series[period.rawValue] as? [String: Any],
                  let actual = row["actual"] as? NSNumber,
                  let normal = row["normal"] as? NSNumber,
                  let value = BarComparison(metric: metric, observed: actual.floatValue, baseline: normal.floatValue)
            else { continue }
            let lon = city.target.longitude
            towers.append(Tower(id: id, axis: city.target.normal, east: V3(cos(lon),0,-sin(lon)),
                                pigment: pigment, roster: city.roster, value: value))
        }
    }

    func settled(at time: Double, reduced: Bool) -> Bool {
        if reduced { return true }
        if time < lastDeparture { return false }
        guard let last = towers.last else { return true }
        return time >= start + Self.stagger*Double(last.id) + 0.9
    }

    static func rise(_ seconds: Double) -> Float {
        guard seconds > 0 else { return 0 }
        guard seconds < 0.9 else { return 1 }
        // Unit step of a damped spring. Rest velocity at t=0, 3.2% overshoot.
        let u = seconds*12
        return Float(1-exp(-1.1*u)*(cos(u)+1.1*sin(u)))
    }

    // Reserve a city's base through its zero-height frame. Otherwise the
    // ordinary teal marker flashes between retraction and spring growth.
    func represents(_ id: Int) -> Bool { towers.contains { $0.id == id } }

    private func visit(at time: Double, reduced: Bool, _ block: (Tower, Float) -> Void) {
        if !reduced, time < lastDeparture {
            for (item, height) in outgoing {
                let age = time-transition-Double(item.id)*Self.stagger
                if age < Self.retract {
                    block(item, height*(1-ramp(0,Float(Self.retract),Float(age))))
                }
            }
        }
        for item in towers {
            let age = time-start-Double(item.id)*Self.stagger
            if reduced || age > 0 { block(item, reduced ? 1 : Self.rise(age)) }
        }
    }

    // One normal unit in the scoreboard miniature. Local cloud bases,
    // wind displacement and ground splashes all use this same length.
    static func displayUnit(_ zoom: Float) -> Float {
        0.144 / (pow(zoom,0.61)*pow(max(1,zoom/6),0.39*ramp(6,11,zoom)))
    }

    func drawables(_ projection: Projection, zoom: Float, selected: Int?,
                   time: Double, reduced: Bool) -> [CityBar] {
        guard enabled || time < lastDeparture else { return [] }
        // Continue shrinking in world space at metro scale. This keeps the
        // cap on screen and in front of the eye through elastic overtravel.
        let ratio = max(1,zoom/6)
        let transition = ramp(6,11,zoom)
        let size = Self.displayUnit(zoom)
        // Portland and Seattle are only 1.85° apart. Give both rings room at
        // orbit and return to full thickness before reaching the skyline.
        let widthScale: Float = pairedDraft ? 0.73+0.27*ramp(1.25,3.6,zoom) : 1
        let halfWidth = 0.0176*widthScale / (pow(zoom,0.66)*pow(ratio,0.34*transition))
        var result: [CityBar] = []
        result.reserveCapacity(max(towers.count,outgoing.count))
        visit(at: time, reduced: reduced) { item, growth in
            let n = item.axis
            // Suppress entire towers on the far side, even where a tall tip
            // could otherwise peek around the geometric limb.
            let cosView = dot(n,normalize(projection.eye-n))
            guard cosView > 0 else { return }
            let visibility = ramp(0,0.068,cosView)*growth
            guard visibility > 0.002 else { return }
            let highlighted = item.id == selected
            let w = halfWidth * (highlighted ? 1.14 : 1) * ramp(0,0.18,visibility)
            let h = size * visibility
            let model = BarInstance(
                axisHeight: V4(n, h*item.value.actual), eastWidth: V4(item.east, w),
                pigmentGlow: V4(item.pigment, item.value.glow*min(visibility,1)),
                reference: V4(h*item.value.normal, highlighted ? 1 : 0, min(visibility,1),
                              item.roster == .opponent ? 1 : 0))
            result.append(CityBar(id: item.id, model: model))
        }
        return result
    }
}

struct BarSample {
    let metric: BarMetric
    let period: BarPeriod
    let count: Int
    let onScreen: Int

    init(metric: BarMetric, period: BarPeriod, items: [CityBar], view: Projection) {
        self.metric = metric
        self.period = period
        count = items.count
        onScreen = items.filter { bar in
            guard let p = view.project(bar.model.axis) else { return false }
            return p.x >= 0 && p.x < view.size.x && p.y >= 0 && p.y < view.size.y
        }.count
    }

    var fields: [String] { [metric.rawValue,period.rawValue,String(count),String(onScreen)] }
}
