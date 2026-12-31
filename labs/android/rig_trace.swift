// Compile against the production Swift sampler. Every row contains all the
// deformation matrices and material values, including the paired gauge.
import Foundation
import simd

@main struct RigTrace {
    static func main() throws {
        let base = URL(fileURLWithPath: CommandLine.arguments[1])
        func mesh(_ name: String) throws -> CastMesh {
            let packet = try Data(contentsOf: base.appendingPathComponent(name+".cast")) as NSData
            let data = try packet.decompressed(using: .lzfse) as Data
            let bytes = data.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset: 8, as: UInt32.self)) }
            return try CastMesh(glb: data.subdata(in: 20..<(20+bytes)))
        }
        let hero = try mesh("mascot")
        let hands = CastHands(hero)!
        let snow = try mesh("snowGauge")
        let sockets = GaugeSockets(snow.joints)!
        let yeti = try mesh("yetiAvatar")
        var data = Data()
        func emit(_ pose: CastPose, _ rig: [CastMesh.Joint]) {
            func matrix(_ m: CastMatrix) { withUnsafeBytes(of: m) { data.append(contentsOf: $0) } }
            func channel(_ v: V4) { withUnsafeBytes(of: v) { data.append(contentsOf: $0) } }
            channel(V4(Float(rig.count),pose.rise,pose.shadow,pose.shadowWidth))
            channel(V4(pose.light,pose.studio ?? 0,pose.prop == nil ? 0 : 1,0))
            channel(pose.expression)
            channel(pose.detail)
            channel(pose.accent)
            for m in pose.matrices(rig) { matrix(m) }
            if let prop = pose.prop {
                matrix(prop.matrix)
                channel(V4(prop.floor,prop.size))
                channel(V4(prop.value,prop.glint,prop.reflection,prop.shadow))
                for m in prop.pose.matrices(snow.joints) { matrix(m) }
            }
        }
        if CommandLine.arguments[2] == "--cues" {
            struct Case: Decodable {
                let model, cue: String
                let times, impacts: [Int]
                let duration, still: Int
                let loop: Bool
            }
            let plan = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[3]))
            var models = [String: CastMesh]()
            for row in try JSONDecoder().decode([Case].self, from: plan) {
                if models[row.model] == nil { models[row.model] = try mesh(row.model) }
                let bones = models[row.model]!.joints
                let bytes = try Data(contentsOf: base.appendingPathComponent("motion-"+row.cue+".cue"))
                let take = try CastTake(data: bytes)
                try take.check(model: row.model, bones: bones)
                precondition(take.name == row.cue && take.loop == row.loop && take.duration == row.duration &&
                             take.still == row.still && take.impacts == row.impacts)
                func sample(_ t: Float, _ reduced: Bool) {
                    let under = !reduced && row.model.hasPrefix("city")
                        ? CastPose.object(bones, fill: 0.73, at: t, still: reduced, model: row.model,
                                          response: CastLevel(0,model: row.model).response(2,reduced: reduced))
                        : CastPose()
                    emit(take.sample(t, reduced: reduced, over: under), bones)
                }
                for tick in row.times { sample(Float(tick)/1200,false) }
                sample(0,true)
                sample(100,true)
                FileHandle.standardOutput.write(data)
                data.removeAll(keepingCapacity: true)
            }
            return
        }

        for name in CommandLine.arguments.dropFirst(2) {
            let asset = try mesh(name)
            var level = CastLevel(0,model: name)
            level.set(0.73,at: 0,reduced: false)
            for i in 0...(name.hasPrefix("city") ? 181 : 120) {
                let t = Double(i)/30
                if i == 18 { level.set(0.46,at: t,reduced: false) }
                let value = level.read(t,reduced: false)
                emit(CastPose.object(asset.joints,fill: value,at: Float(t),still: false,
                                     model: name,response: level.response(t,reduced: false)),asset.joints)
            }
        }
        for clip in CastClip.allCases {
            var animator = CastAnimator(clip,at: 0)
            animator.hands = hands
            animator.sockets = sockets
            for i in 0...240 { emit(animator.pose(at: Double(i)/60,reduced: false),hero.joints) }
            emit(animator.pose(at: 1,reduced: true),hero.joints)
        }
        for move in CastInteraction.allCases {
            let rig = move == .nudge ? yeti.joints : hero.joints
            var animator = CastAnimator(.wave,at: 0)
            animator.value = 0.73
            if move == .nudge {
                animator.model = "yetiAvatar"
                animator.portrait = rig
            } else { animator.hands = hands }
            animator.sockets = sockets
            animator.interact(move,at: 0,reduced: false)
            for i in 0...240 { emit(animator.pose(at: Double(i)/60,reduced: false),rig) }
            emit(animator.pose(at: 1,reduced: true),rig)
            if move != .nudge {
                animator.play(.dance,at: 1.27,reduced: false)
                for i in 0...120 { emit(animator.pose(at: 1.27+Double(i)/60,reduced: false),rig) }
            }
        }
        FileHandle.standardOutput.write(data)
    }
}
