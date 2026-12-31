// Decode both actors on the same clock. Use skinned geometry for the
// read of the impact, including any low, wide toys in the player pool.
import Foundation
import simd

enum WeatherCheck {
    struct Stage {
        let skin: [Sample]
        let bones: [CastMesh.Joint]

        init(_ mesh: CastMesh, _ include: (String) -> Bool) {
            bones = mesh.joints
            skin = Sample.read(mesh,where: include)
            precondition(!skin.isEmpty)
        }

        func extent(_ pose: CastPose) -> (low: V3,high: V3) {
            let parts = pose.matrices(bones)
            var low = V3(repeating: Float.infinity), high = -low
            for v in skin {
                let p = v.position(parts)
                low = min(low,p)
                high = max(high,p)
            }
            return (low,high)
        }
    }

    static func verify(_ all: [String:CastTake], models: [String:CastMesh]) {
        let eyes = Stage(models["mascot"]!) { $0.hasPrefix("eye") }
        let ribbons = Stage(models["heatShimmer"]!) { $0.hasPrefix("wave") }
        var clearance: Float = 100
        for tick in 0...all["bigHeatHero"]!.duration {
            let t = Float(tick)/600
            let prop = all["heatShimmerHero"]!.sample(t)
            guard prop["wave0"].size.y > 0.01 else { continue }
            let waves = ribbons.extent(prop)
            let gaze = eyes.extent(all["bigHeatHero"]!.sample(t))
            if waves.high.y > gaze.low.y && waves.low.y < gaze.high.y {
                clearance = min(clearance,waves.low.x-gaze.high.x)
            }
        }
        print("Heat · frontal clearance beyond eye",clearance)
        precondition(clearance > 0.02)
        let toys = models.keys.filter { $0.hasPrefix("city") }.sorted()
        for (kind,model,at,root) in [("Snow","snowDump",285,"bank"),("Rain","rainBurst",294,"vapor"),
                                      ("Heat","heatShimmer",276,"sun"),("Cold","coldSnap",285,"chip")] {
            let mesh = models[model]!
            let partner = Stage(mesh) { $0 == root }
            let joints = Set(Sample.read(mesh) { _ in true }.map(\.first))
            let first = Stage(mesh) { $0 == (kind == "Rain" ? "drop0" : root) }
            for hero in [true,false] {
                let suffix = hero ? "Hero" : "City"
                let a = all["big"+kind+suffix]!, b = all[model+suffix]!
                precondition(a.impacts == [at] && b.impacts.isEmpty && !a.loop && !b.loop)
                precondition(a.duration == b.duration && a.still == b.still && a.still > at)
                for tick in [0,b.duration] {
                    let pose = b.sample(Float(tick)/600)
                    let parts = pose.matrices(mesh.joints)
                    for j in joints {
                        for i in 0...2 { precondition(length(parts[j][i]) < 0.0002,"Flash at endpoint "+b.name) }
                    }
                }
                let still = partner.extent(b.sample(0,reduced:true))
                precondition(still.high.y-still.low.y > 0.27,"Weather missing in still "+b.name)
                let t = Float(at)/600
                let low = first.extent(b.sample(t)).low.y
                var least: Float = 100, most: Float = -100, whereAt = ""
                for who in hero ? ["mascot"] : toys {
                    let actor = Stage(models[who]!) { !hero || $0 == "body" || $0 == "band" }
                    let head = actor.extent(a.sample(t)).high.y
                    let gap = low-head
                    if gap > most { whereAt = who }
                    least = min(least,gap)
                    most = max(most,gap)
                    let rest = actor.extent(a.sample(0,reduced:true))
                    precondition(rest.high.y-rest.low.y > 0.6,"Empty actor "+who)
                }
                if kind == "Snow" || kind == "Rain" {
                    // Compare the leading edge and the actor's silhouette
                    // along gravity. A little burial in powder is intended.
                    precondition(most < -0.005 && least > -0.61, "Floating strike "+a.name)
                }
                print("Weather \(a.name) · low \(low) · edge separation \(least)…\(most) at \(whereAt)")
            }
        }
    }
}
