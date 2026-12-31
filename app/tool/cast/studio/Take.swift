// Read a motion-only sidecar. The mesh and its inverse bind hierarchy
// remain the existing CST1 asset. Read and validate once, off the display link.
import Foundation
import simd

struct CastTake {
    struct Sheet: Codable {
        let version: Int
        let rig, name: String
        let duration, still: Int
        let impacts: [Int]
        let hit, seconds: Double
        let loop: Bool
        let curves: [String: [Int]]
    }

    enum Failure: Error { case invalidSheet, invalidCurve, wrongRig }

    struct Curve {
        let name: String
        let kind: Character
        let ticks: [Int]
        let values: [V4]

        init(_ path: String, _ keys: [Int], duration: Int) throws {
            let name = String(path.dropLast(2))
            guard let kind = path.last, path == name + "." + String(kind),
                  !name.isEmpty, name.utf8.count <= 40, (name != "$" && "tqs".contains(kind)) ||
                  (name == "$" && "fdag".contains(kind)) else { throw Failure.invalidCurve }
            self.kind = kind
            self.name = name
            let width = kind == "t" || kind == "s" ? 4 : 5
            guard keys.count >= width, keys.count % width == 0, keys[0] == 0,
                  keys.count <= width*(duration+1) else { throw Failure.invalidCurve }
            var ticks = [Int](), values = [V4]()
            for i in stride(from: 0, to: keys.count, by: width) {
                guard keys[i] > (ticks.last ?? -1), keys[i] <= duration else { throw Failure.invalidCurve }
                var value = V4.zero
                for c in 1..<width {
                    guard (-160000...160000).contains(keys[i+c]) else { throw Failure.invalidCurve }
                    value[c-1] = Float(keys[i+c]) / 10000
                }
                if kind == "s", min(value.x, value.y, value.z) < 0 { throw Failure.invalidCurve }
                if kind == "q" {
                    guard abs(length_squared(value)-1) < 0.001,
                          dot(values.last ?? value, value) >= 0 else { throw Failure.invalidCurve }
                }
                ticks.append(keys[i])
                values.append(value)
            }
            self.ticks = ticks
            self.values = values
        }

        func read(_ tick: Float) -> V4 {
            if tick >= Float(ticks.last!) { return values.last! }
            var lo = 0, hi = ticks.count-1
            while hi-lo > 1 {
                let mid = (lo+hi)/2
                if Float(ticks[mid]) <= tick { lo = mid } else { hi = mid }
            }
            let u = (tick-Float(ticks[lo])) / Float(ticks[hi]-ticks[lo])
            return values[lo] + u*(values[hi]-values[lo])
        }
    }

    let name, rig: String
    let duration, still: Int
    let impacts: [Int]
    let loop: Bool
    let hit: Double
    let curves: [Curve]

    init(data: Data) throws {
        guard data.count <= 1_000_000 else { throw Failure.invalidSheet }
        let raw = try (data as NSData).decompressed(using: .lzfse) as Data
        guard raw.count <= 4_000_000 else { throw Failure.invalidSheet }
        let sheet = try JSONDecoder().decode(Sheet.self, from: raw)
        guard sheet.version == 1, (1...12000).contains(sheet.duration),
              (0...sheet.duration).contains(sheet.still),
              sheet.hit == Double(sheet.impacts.first ?? 0)/600, sheet.seconds == Double(sheet.duration)/600,
              zip(sheet.impacts,sheet.impacts.dropFirst()).allSatisfy({ $0.0 < $0.1 }),
              sheet.impacts.allSatisfy({ (0...sheet.duration).contains($0) }),
              (1...256).contains(sheet.curves.count) else { throw Failure.invalidSheet }
        name = sheet.name
        rig = sheet.rig
        duration = sheet.duration
        loop = sheet.loop
        still = sheet.still
        impacts = sheet.impacts
        hit = sheet.hit
        curves = try sheet.curves.keys.sorted().map { path in
            try Curve(path, sheet.curves[path]!, duration: sheet.duration)
        }
    }

    func check(model: String, bones: [CastMesh.Joint]) throws {
        guard rig == model || (rig == "city" && model.hasPrefix("city")) else { throw Failure.wrongRig }
        let names = Set(bones.map(\.name))
        guard curves.allSatisfy({ $0.name == "$" || names.contains($0.name) }) else { throw Failure.wrongRig }
    }

    // A cue replaces only the authored channels. A city retains the
    // independent movement of its claws, wheel, tail or other small parts.
    func sample(_ seconds: Float, reduced: Bool = false, over base: CastPose = CastPose()) -> CastPose {
        let elapsed = max(0, seconds)*600
        let tick = reduced ? Float(still) : (loop ? elapsed.truncatingRemainder(dividingBy: Float(duration))
                                                 : min(elapsed, Float(duration)))
        var pose = base
        for curve in curves {
            let v = curve.read(tick)
            switch curve.kind {
            case "t": pose[curve.name].shift = V3(v.x,v.y,v.z)
            case "s": pose[curve.name].size = V3(v.x,v.y,v.z)
            case "q": pose[curve.name].axis = simd_quatf(vector: normalize(v))
            case "f": pose.expression = v
            case "d": pose.detail = v
            case "a": pose.accent = v
            case "g": (pose.shadow,pose.shadowWidth,pose.studio,pose.light) = (v.x,v.y,v.z,v.w)
            default: break
            }
        }
        if reduced { pose.light = 0 }
        return pose
    }
}
