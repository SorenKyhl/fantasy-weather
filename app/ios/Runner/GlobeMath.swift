import Foundation
import simd

typealias V2 = SIMD2<Float>
typealias V3 = SIMD3<Float>
typealias V4 = SIMD4<Float>

let radians = Float.pi / 180

func clamp(_ x: Float, _ lo: Float = 0, _ hi: Float = 1) -> Float {
    min(hi, max(lo, x))
}

func ramp(_ a: Float, _ b: Float, _ x: Float) -> Float {
    let t = clamp((x-a) / (b-a))
    return t*t*(3-2*t)
}

func wrapped(_ longitude: Float) -> Float {
    atan2(sin(longitude), cos(longitude))
}

// World Y points north. Longitude zero meets the equator on +Z. +X is east.
func radial(latitude: Float, longitude: Float) -> V3 {
    V3(sin(longitude)*cos(latitude), sin(latitude), cos(longitude)*cos(latitude))
}

// US Naval Observatory's low precision solar ephemeris. UTC approximates UT1.
func sunDirection(at date: Date) -> V3 {
    let days = date.timeIntervalSince1970 / 86400 - 10957.5
    let rad = Double.pi / 180
    let g = (357.529 + 0.98560028 * days) * rad
    let lambda = (280.459 + 0.98564736 * days + 1.915*sin(g) + 0.020*sin(2*g)) * rad
    let epsilon = (23.439 - 0.00000036 * days) * rad
    let ra = atan2(cos(epsilon)*sin(lambda), cos(lambda))
    let dec = asin(sin(epsilon)*sin(lambda))
    let gmst = (280.46061837 + 360.98564736629 * days) * rad
    return radial(latitude: Float(dec), longitude: Float((ra-gmst).truncatingRemainder(dividingBy: 2 * .pi)))
}

struct Pose {
    var latitude: Float
    var longitude: Float
    var zoom: Float

    init(_ degreesNorth: Float, _ degreesEast: Float, _ zoom: Float = 1) {
        latitude = degreesNorth * radians
        longitude = degreesEast * radians
        self.zoom = zoom
    }

    var normal: V3 { radial(latitude: latitude, longitude: longitude) }

    // Only prioritize the fixed US radar feed when its footprint is near
    // the focus. A little hysteresis keeps the footer steady on its edge.
    func nearRadar(retaining: Bool) -> Bool {
        let margin = (retaining ? Float(15) : 12) * radians / zoom
        return abs(latitude-37.5*radians) <= 17.5*radians+margin
            && abs(wrapped(longitude+95*radians)) <= 35*radians+margin
    }
}

// One projection for the GPU, city markers and finger picking.
struct Projection {
    static let orbitRadius: Float = 0.467
    let eye, right, up, forward: V3
    let size, center: V2
    let focal: Float
    let distance: Float

    // Zero first and second derivatives where the view leaves nadir. The
    // horizon continues easing toward 62° through elastic overtravel.
    // The matchup opens in a shallower orbit. Keep the same smooth
    // response, starting the tilt earlier to put the horizon above the US.
    static func tiltDegrees(zoom: Double, matchup: Bool = false) -> Double {
        let x = max(0, matchup ? (zoom-1)/0.75 : (zoom-1.6)/2.6)
        let cube = x*x*x
        return 62*cube/(1+cube)
    }

    static func tiltSlope(zoom: Double, matchup: Bool = false) -> Double {
        let range = matchup ? 0.75 : 2.6
        let x = max(0, (zoom-(matchup ? 1 : 1.6))/range)
        let d = 1+x*x*x
        return (186/range)*x*x/(d*d)
    }

    init(pose: Pose, size: V2, tilt: Bool, offset: V2 = .zero, tiltWeight: Float? = nil,
         matchup: Double = 0) {
        center = size*(V2(repeating: 0.5)+offset)
        self.size = size
        let short = min(size.x, size.y)
        focal = 1.48 * short
        let radius = Self.orbitRadius
        let height = sqrt(1 + pow(1.48 / radius, 2)) - 1
        distance = height / pose.zoom
        let n = pose.normal
        right = V3(cos(pose.longitude), 0, -sin(pose.longitude))
        let north = cross(n, right)
        let zoom = Double(pose.zoom)
        let standard = Self.tiltDegrees(zoom: zoom)
        let degrees = standard + matchup*(Self.tiltDegrees(zoom: zoom, matchup: true)-standard)
        let angle = Float(degrees) * radians * (tiltWeight ?? (tilt ? 1 : 0))
        forward = sin(angle)*north - cos(angle)*n
        up = cos(angle)*north + sin(angle)*n
        eye = n - distance*forward
    }

    init(eye: V3, right: V3, up: V3, forward: V3, size: V2, center: V2,
         focal: Float, distance: Float) {
        self.eye = eye
        self.right = right
        self.up = up
        self.forward = forward
        self.size = size
        self.center = center
        self.focal = focal
        self.distance = distance
    }

    /// Preserve the exact framing when crossing from points to native pixels.
    func scaled(to pixels: V2) -> Self {
        let ratio = pixels/size
        return Self(eye: eye,right: right,up: up,forward: forward,size: pixels,
                    center: center*ratio,focal: focal*min(ratio.x,ratio.y),distance: distance)
    }

    func project(_ n: V3) -> V2? {
        let ray = n-eye
        let z = dot(ray, forward)
        guard z > 0 && dot(n, eye) > 1 else { return nil }
        return center + V2(dot(ray, right), -dot(ray, up)) * (focal/z)
    }

    func hit(_ point: V2) -> V3? {
        let p = (point-center) / focal
        let ray = normalize(forward + right*p.x - up*p.y)
        let b = -dot(ray, eye)
        let h = 1 + b*b - dot(eye,eye)
        guard h >= 0, b > 0 else { return nil }
        return normalize(eye + ray * (b-sqrt(h)))
    }
}

// The macOS turntable renderer shares the camera and solar projection above.
#if os(iOS)
struct Look {
    var stage = 6
    var fixedUTC: Date?
    var mode = ""
    var pose = Pose(25, -73)
    var frame: Float?
    var clean = false
    var weatherStudy = WeatherStudy()
    var flags = Look.defaults
    var quality: RenderQuality = .automatic
    // Explicit simulator rehearsal only. The trace keeps its actual system
    // state and identifies the simulated quality input separately.
    #if targetEnvironment(simulator)
    private(set) var rehearseTransition = false
    #else
    let rehearseTransition = false
    #endif
    var recordTransition: Bool { mode == "sustained" || rehearseTransition }
    static let defaults: Set<String> = [
        "terrain", "water", "night", "atmosphere", "clouds", "shadows", "drift",
        "radar", "lightning", "bloom", "stars", "vignette", "tilt", "rotation", "cities", "detail", "network", "tone", "haptics",
        "fresnel", "parallax", "crests", "fineClouds", "goes", "rayleigh", "mie", "limb", "aerial",
        "twilight", "sunset", "inertia", "flight", "elastic", "cityWeather",
    ]

    static let allowed = defaults.union(["wind", "cityBars"])
    static let barRoutes: Set<String> = ["bars", "sustained", "costs"]

    init() {
        let env = ProcessInfo.processInfo.environment
        stage = Int(env["GLOBE_STAGE"] ?? "") ?? 6
        mode = env["GLOBE_MODE"] ?? ""
        weatherStudy = WeatherStudy(env)
        #if targetEnvironment(simulator)
        rehearseTransition = mode == "bars" && env["GLOBE_REHEARSE_SKY"] == "1"
        #endif
        if let str = env["GLOBE_UTC"] { fixedUTC = ISO8601DateFormatter().date(from: str) }
        let coords = (env["GLOBE_POSE"] ?? "").split(separator: ",").compactMap { Float($0) }
        if mode == "metro" { pose = Pose(37.77,-122.42,GlobeCamera.maxZoom) }
        if coords.count == 3 { pose = Pose(coords[0], coords[1], coords[2]) }
        frame = Float(env["GLOBE_FRAME"] ?? "")
        func keys(_ name: String) -> [String] {
            (env[name] ?? "").split(separator: ",").map(String.init)
        }
        // Fixed comparisons stay reproducible unless a capture explicitly
        // requests the dated network layer. Normal play opts in by default.
        if ["offline","capture","benchmark","motion","gestures","cast"].contains(mode) {
            flags.remove("network")
        }
        // Also accept the flag used by earlier A/B capture scripts.
        quality = RenderQuality(rawValue: env["GLOBE_QUALITY"] ?? "")
            ?? (keys("GLOBE_ENABLE").contains("efficient") ? .efficient : .automatic)
        flags.formUnion(Self.allowed.intersection(keys("GLOBE_ENABLE")))
        if mode == "replay" { flags.insert("cityBars") }
        if weatherStudy.isFixture {
            flags.insert("cityBars")
            flags.remove("network")
            flags.remove("rotation")
            if weatherStudy.benchmark || weatherStudy.film {
                pose = Pose(10,-73,1.02)
                flags.remove("radar")
                flags.remove("lightning")
                flags.remove("wind")
                if fixedUTC == nil {
                    fixedUTC = ISO8601DateFormatter().date(from: "2026-05-24T00:46:00Z")
                }
            }
        }
        flags.subtract(keys("GLOBE_DISABLE"))
        if Self.barRoutes.contains(mode) { flags.insert("cityBars") }
        if flags.contains("cityBars"), coords.count != 3, !weatherStudy.benchmark && !weatherStudy.film {
            pose = CityBars.orbit
        }
    }

    func on(_ id: String, since: Int = 1) -> Bool { stage >= since && flags.contains(id) }
}
#endif
