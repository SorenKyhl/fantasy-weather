// Exercise the signed-off animation format on the actual packed skins.
// No app install, network, simulator, channel or device is involved.
import Foundation
import MetalKit
import simd

@main enum Audit {
    struct Catalog: Decodable {
        struct Entry: Decodable {
            let rig: String
            let duration, still: Int
            let impacts: [Int]
            let hit, seconds: Double
            let loop: Bool
            let prop, propCue: String?
            let optionalProp: Bool?
        }
        struct Camera: Decodable {
            let center, foot, scale, pitch: Float
        }
        let version, ticksPerSecond: Int
        let cues: [String:Entry]
        let pieces: [String:Camera]
    }

    static func main() throws {
        setbuf(stdout,nil)
        let args = CommandLine.arguments
        let folder = URL(fileURLWithPath: args.count > 1 ? args[1] : "assets/cast")
        let dir = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        func data(_ file: String) throws -> Data {
            try Data(contentsOf: folder.appendingPathComponent(file))
        }
        let catalog = try JSONDecoder().decode(Catalog.self,from: data("motion-catalog.json"))
        precondition(catalog.version == 1 && catalog.ticksPerSecond == 600)
        let cities = dir.filter { $0.hasPrefix("city") && $0.hasSuffix(".cast") }.sorted()
        precondition(cities.count == 72)
        let inventory = Set(catalog.cues.keys.map { "motion-"+$0+".cue" })
        precondition(inventory == Set(dir.filter { $0.hasSuffix(".cue") }),"Stale or missing take")
        let device = MTLCreateSystemDefaultDevice()!
        var rigs = [String:[CastMesh.Joint]]()
        var triangles = [String:Int]()
        var sources = [String:CastTake]()
        var total = 0
        let files = dir.filter { $0.hasSuffix(".cast") }.sorted()
        for file in files {
            try autoreleasepool {
                let name = String(file.dropLast(5))
                let mesh = try CastAsset(device: device,package: data(file)).mesh
                rigs[name] = mesh.joints
                triangles[name] = mesh.indices.count/6
                precondition(mesh.joints.count <= 60 && mesh.indices.count/6 < 29858,name)
                precondition(dir.contains(name+".webp"),"Missing fallback for "+name)
            }
        }
        let prizes = Set(["weekTrophy","seasonTrophy","snowBadge","upsetBadge","lineupBadge","inviteTicket"])
        let weather = Set(["snowDump","rainBurst","heatShimmer","coldSnap"])
        precondition(Set(catalog.pieces.keys) == prizes.union(["stamp","crown","snowPuff","titleGauge"]).union(weather))
        for (name,camera) in catalog.pieces {
            precondition(rigs[name]?.first?.pivot == .zero && rigs[name]?.first?.name == "base")
            precondition(camera.center == 0.5 && (0.5...1).contains(camera.foot) &&
                         (0.3...0.5).contains(camera.scale) && abs(camera.pitch) <= 10)
        }
        if ProcessInfo.processInfo.environment["CAST_INVENTORY"] != nil {
            for key in triangles.keys.sorted() {
                print(["CST1",key,String(triangles[key]!),String(rigs[key]!.count)].joined(separator:"\t"))
            }
        }
        for (name,e) in catalog.cues.sorted(by: { $0.key < $1.key }) {
            let raw = try data("motion-"+name+".cue")
            let cue = try CastTake(data: raw)
            sources[name] = cue
            precondition(name == cue.name && cue.rig == e.rig && cue.duration == e.duration)
            precondition(cue.still == e.still && cue.impacts == e.impacts && cue.loop == e.loop)
            precondition(cue.hit == e.hit && Double(cue.duration)/600 == e.seconds)
            precondition((e.optionalProp == true) == (name == "drop"))
            if prizes.contains(cue.rig) {
                precondition(cue.still == cue.duration && cue.impacts.count == 1 && !cue.loop)
                let joints = rigs[cue.rig]!
                precondition(cue.sample(0,reduced: true).matrices(joints) == CastPose().matrices(joints),
                             "Collectible did not settle to neutral: "+name)
            }
            if cue.loop {
                // Inspect the actual final keys. Sampling at duration would
                // already have wrapped and could hide a discontinuity.
                for curve in cue.curves {
                    let a = curve.read(0), b = curve.read(Float(cue.duration))
                    let error = curve.kind == "q" ? min(length(a+b),length(a-b)) : length(a-b)
                    precondition(error < 0.0002,"Loop seam \(name) \(curve.name).\(curve.kind)")
                }
            }
            if let prop = e.prop, let propCue = e.propCue {
                guard let item = catalog.cues[propCue], item.rig == prop,
                      item.duration == e.duration, item.loop == e.loop,
                      item.impacts.isEmpty, item.still == e.still else { fatalError("Bad pair "+name) }
            } else {
                precondition(e.prop == nil && e.propCue == nil, "Partial pair")
            }
            let actors = cue.rig == "city" ? cities.map { String($0.dropLast(5)) } : [cue.rig]
            var count = 0
            var volume: Float = 0
            for model in actors {
                guard let bones = rigs[model] else { fatalError("Missing CST1 "+model) }
                try cue.check(model: model,bones: bones)
                let quiet = cue.sample(0,reduced: true)
                let later = cue.sample(14.27,reduced: true)
                precondition(quiet.light == 0 && quiet.expression == later.expression)
                precondition(quiet.matrices(bones) == later.matrices(bones))
                for i in stride(from: 0,through: cue.duration,by: 5) {
                    let pose = cue.sample(Float(i)/600)
                    let values = pose.matrices(bones)
                    for m in values {
                        for k in 0...3 { precondition(length_squared(m[k]).isFinite,"Invalid pose "+name) }
                    }
                    if model == "mascot" || model.hasPrefix("city") || model.hasSuffix("Avatar") ||
                       prizes.contains(model) || name.hasPrefix("fillPulse") {
                        let s = pose["base"].size
                        volume = max(volume,abs(s.x*s.y*s.z-1))
                    }
                    precondition(pose.expression.x+pose.expression.y <= 1.0001)
                    precondition(pose.shadow >= 0 && pose.shadowWidth >= 0)
                    count += 1
                }
            }
            precondition(volume < 0.005,"Root volume drift "+name)
            total += raw.count
            let lo = actors.compactMap { triangles[$0] }.min()!
            let hi = actors.compactMap { triangles[$0] }.max()!
            print([name,cue.rig,String(raw.count),String(lo),String(hi),String(count),String(volume)].joined(separator:"\t"))
        }
        let soloCities = Set(sources.values.map(\.rig).filter { $0.hasPrefix("city") && $0 != "city" })
        precondition(soloCities.count == 19)
        for city in soloCities.sorted() {
            let mesh = try CastAsset(device:device,package:data(city+".cast")).mesh
            SignatureCheck.verify(sources,on:mesh,city:city)
        }
        func sample(_ name: String, _ t: Float) -> CastPose { sources[name]!.sample(t) }
        for (name,x,y) in [("enter",Float(1.25),Float(0.7)),("drop",1.3,0.72)] {
            let hit = sample(name,Float(sources[name]!.hit))
            precondition(abs(hit["base"].size.x-x) < 0.0002 && abs(hit["base"].size.y-y) < 0.0002)
            precondition(hit["base"].shift.y == 0)
        }
        precondition(sample("enter",0.35).expression.x == 1)
        precondition(sample("drop",0)["base"].shift.y == 3)
        // The launch stretch can put the brim higher than at the apex.
        // Time the jump from the planted root, independently of the brim.
        let apex = sample("cheerBig",0.35)["base"].shift.y
        precondition(apex > 0.66)
        for k in 0...600 {
            precondition(sample("cheerBig",Float(k)/600)["base"].shift.y <= apex+0.0001)
        }
        precondition(sample("cheerBig",0.7)["base"].shift.y == 0)
        precondition(sample("thumbsUp",0.25).expression.y == 1)
        precondition(sample("backIn",0).matrices(rigs["cityBuffalo"]!) ==
                     sample("sitOut",0.5).matrices(rigs["cityBuffalo"]!))
        for key in ["Heat","Cold","Rain","Snow"] {
            let hit = sample("fillPulse"+key,0.1)
            precondition(hit["base"].size.x == 1.08 && hit.detail.x == 0.1)
        }
        let portraits = rigs.keys.filter { $0.hasSuffix("Avatar") }
        precondition(portraits.count == 8)
        for actor in portraits {
            let name = String(actor.dropLast(6)).capitalized
            let set = sources.values.filter { $0.rig == actor }
            let rivals = set.filter { $0.name.hasPrefix("duel") || $0.name.hasPrefix("rival") }
            precondition(set.count == 17 && rivals.count == 8 && set.allSatisfy { $0.name.hasSuffix(name) })
            let rig = rigs[actor]!
            let lids = rig.filter { $0.name.hasPrefix("blink") }
            precondition(lids.count == (["Sun","Snowman"].contains(name) ? 0 : 2))
            let pick = "picked"+name, join = "arrive"+name
            precondition(sources[pick]!.impacts == [192] && sources[join]!.impacts == [120])
            let top = sample(pick,0.18), land = sample(pick,0.32)
            precondition(abs(top["base"].size.y-1.15) < 0.00005 && top["base"].shift.y > 0.41)
            precondition(land["base"].shift.y == 0 && land["base"].size.y < 0.8)
            precondition(abs(land["base"].rotation.real) > 0.9999)
            let arrived = sample(join,0.2)
            precondition(arrived["base"].shift.y > 0.3 && sample(join,0)["base"].shift.y < -1.4)
            let arms = rig.filter { $0.name.hasPrefix("mitt") }
            precondition(arms.count == (name == "Drop" ? 1 : 2))
            precondition(arms.allSatisfy { abs(top[$0.name].shift.x) > 1.2 })
            precondition(arms.filter { arrived[$0.name].shift.y > 0.85 }.count == 1)
            for mood in ["happy","smug","worried","shocked","sad"] {
                precondition(sources[mood+name]!.impacts.isEmpty)
            }
        }
        let cloud = try CastAsset(device: device,package: data("mascot.cast")).mesh
        verifySettle(sources,cloud)
        let participants = weather.union(cities.map { String($0.dropLast(5)) }).union(["mascot"])
        let pool = try participants.map { name in
            (name,try CastAsset(device:device,package:data(name+".cast")).mesh)
        }
        WeatherCheck.verify(sources,models:Dictionary(uniqueKeysWithValues:pool))
        let players = try portraits.map { name in
            (name,try CastAsset(device:device,package:data(name+".cast")).mesh)
        }
        RivalCheck.verify(sources,players:Dictionary(uniqueKeysWithValues:players))
        PairCheck.verify(sources,mesh: cloud)
        let snow = try CastAsset(device: device,package: data("snowGauge.cast")).mesh
        GaugeCheck.verify(sources,cloud: cloud,gauge: snow)
        let sign = try CastAsset(device:device,package:data("titleGauge.cast")).mesh
        TitleCheck.verify(sources,meter:snow,sign:sign)
        print("PASS · \(files.count) CST1 · \(sources.count) motion files · \(total) motion bytes")
    }

    static func verifySettle(_ takes: [String:CastTake], _ mesh: CastMesh) {
        let rest = takes["idleBreath"]!.sample(0)
        let list = takes.values.filter { $0.rig == "mascot" && $0.loop }
        precondition(list.count >= 4)
        let oneShots = ["enter","cheerBig","thumbsUp","yourTurn","pointAtYou","beckon","lineupNudge",
                        "pickSmall","pickGood","pickGreat","loss","weatherRain","weatherHeat","weatherCold","weatherSnow",
                        "bigSnowHero","bigRainHero","bigHeatHero","bigColdHero"]
        var worst: Float = 0
        for key in list.map(\.name) + oneShots {
            let take = takes[key]!
            let p = take.sample(take.loop ? 0 : Float(take.duration)/600)
            let a = p.matrices(mesh.joints), b = rest.matrices(mesh.joints)
            for (i,joint) in mesh.joints.enumerated() {
                if CastPose.attachments.contains(joint.name) {
                    precondition(p[joint.name].size == .zero, "Visible \(key) \(joint.name)")
                    continue
                }
                let delta = (0...3).map { distance(a[i][$0],b[i][$0]) }.max()!
                if delta > 0.001 { print("End pose offset",key,joint.name,delta) }
                worst = max(worst,delta)
            }
            worst = max(worst,distance(p.expression,rest.expression),distance(p.detail,rest.detail),
                        distance(p.accent,rest.accent),abs(p.light),abs(p.shadow-1),abs(p.shadowWidth-1))
        }
        let hands = CastHands(mesh)!
        let clap = takes["pickSmall"]!
        let pose = clap.sample(Float(clap.hit))
        func palm(_ side: Float) -> V3 {
            let arm = pose[side < 0 ? "handL" : "handR"]
            let bind = V3(0.54*side,0.414,0.094)
            return arm.matrix(at: bind).point(bind+hands.contact(.clasp,side))
        }
        let gap = distance(palm(-1),palm(1))
        print("Common rest · \(list.count) loops, \(oneShots.count) one-shots · delta \(worst) · clap error \(gap)")
        precondition(worst < 0.001 && gap < 0.001,"Cloud settle or contact")
    }
}
