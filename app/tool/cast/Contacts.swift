// Mac check against the actual skin packed for Metal. Keep this off the
// display thread and out of the app. Run with tool/cast/contacts.sh.
import Foundation
import MetalKit
import simd

struct Sample {
    let p: V4
    let first, second: Int
    let weight: Float

    static func read(_ model: CastMesh, where include: (String) -> Bool) -> [Self] {
        let mask = model.joints.map { include($0.name) }
        return model.vertices.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            stride(from: 0,to: bytes.count,by: CastMesh.stride).compactMap { i -> Sample? in
                let joint = Int(bytes[i+32])
                guard mask[joint] else { return nil }
                precondition(bytes[i+38] == 0 && bytes[i+39] == 0, "Update the two-weight skin check")
                var p = bytes.loadUnaligned(fromByteOffset: i,as: V4.self)
                p.w = 1
                return Sample(p: p,first: joint,second: Int(bytes[i+33]),weight: Float(bytes[i+36])/255)
            }
        }
    }

    func position(_ transforms: [CastMatrix]) -> V3 {
        var point = transforms[first]*p
        if weight < 1 { point = point*weight+(transforms[second]*p)*(1-weight) }
        return V3(point.x,point.y,point.z)
    }
}

private struct Clearance {
    let rig: GaugeSockets
    let vertices: [Sample]
    let bones: [CastMesh.Joint]
    let low, high, center, extent: V3
    var penetration: Float = 0
    var count = 0
    var worst = ""

    init(_ gauge: CastMesh, _ actor: CastMesh, portrait: Bool = false) {
        let cap = Sample.read(gauge) { $0 == "cap" }
        let positions = cap.map { V3($0.p.x,$0.p.y,$0.p.z) }
        low = positions.reduce(positions[0],simd_min)
        high = positions.reduce(positions[0],simd_max)
        let sockets = GaugeSockets(gauge.joints)!
        rig = sockets
        precondition(abs(high.y-sockets.lean.y) < 1.0e-5)
        center = (sockets.left+sockets.right)/2
        extent = V3(sockets.right.x,sockets.top.y-center.y,-sockets.hub.z)
        bones = actor.joints
        vertices = Sample.read(actor) { name in
            portrait || ["body","hand","index","fingers","thumb","band","arm",
                         "foot","thigh","cheek"].contains(where: name.hasPrefix)
        }
    }

    mutating func check(_ pose: CastPose, at t: Float) {
        guard let prop = pose.prop else { return }
        count += 1
        let inverse = prop.matrix.inverse
        let skin = pose.matrices(bones).map { inverse*$0 }
        let cap = prop.pose["cap"].matrix(at: rig.cap).inverse
        // Convex envelope around the snow. Test in the cap's moving
        // frame, so the supporting plane follows its squash and roll.
        for v in vertices {
            let x = v.position(skin)
            let h = simd_abs(x-center)-extent+0.111
            let inset = min(0,max(h.x,h.y,h.z))
            let panel = 0.111-inset-simd_length(simd_max(h,.zero))
            let q = cap.point(x)
            let d = simd_min(q-low,high-q)
            let crossing = max(panel,min(d.x,d.y,d.z))*prop.model.size.x
            if crossing > penetration {
                penetration = crossing
                worst = "\(bones[v.first].name) at \(t)"
            }
        }
    }

    mutating func result(_ name: String) -> Bool {
        let pass = count > 0 && penetration < 0.0001
        print(name,count,"poses, max incursion",String(format: "%.7f",penetration),pass ? "OK" : worst)
        penetration = 0
        count = 0
        return pass
    }

    // A correct grip alone is insufficient. During a blend an outgoing
    // wave can cross a ruler as it appears, or a new fist can cross it
    // while it disappears. Sample both directions on the display clock.
    mutating func checkTransitions(_ move: CastInteraction, hands: CastHands) -> Bool {
        func player(_ clip: CastClip) -> CastAnimator {
            var p = CastAnimator(clip,at: 0)
            p.sockets = rig
            p.hands = hands
            p.value = 0.73
            return p
        }
        var active = player(.wave)
        active.interact(move,at: 0,reduced: false)
        active.beginPlayback(at: 0)
        for clip in CastClip.allCases {
            for t in [0.31,0.91,1.52] {
                var p = player(clip)
                p.interact(move,at: t,reduced: false)
                for i in 1...30 {
                    let instant = p.started+Double(i)/120
                    check(p.pose(at: instant,reduced: false),at: Float(instant))
                }
            }
            for t in [0.168,Double(move.keyTime),Double(move.duration)-0.056] {
                var p = active
                p.play(clip,at: t,reduced: false)
                for i in 1...29 {
                    let instant = p.started+Double(i)/120
                    check(p.pose(at: instant,reduced: false),at: Float(instant))
                }
            }
        }
        var ok = result(move.rawValue+" entry/exit")
        // Interrupt on every 120 Hz frame. Probe the return path at seven
        // phases and the new gesture at four points in the crossfade.
        for i in 0...Int(120*move.duration) {
            var p = active
            let t = Double(i)/120
            p.interact(move == .spin ? .lean : .spin,at: t,reduced: false)
            for u in [0,0.137,0.273,0.497,0.711,0.859,0.987] {
                check(p.pose(at: t+(p.started-t)*u,reduced: false),at: Float(t))
            }
            for dt in [0.05,0.115,0.180,0.241] {
                check(p.pose(at: p.started+dt,reduced: false),at: Float(t))
            }
        }
        if !result(move.rawValue+" interrupt") { ok = false }
        return ok
    }
}

#if !CAST_TAKES
@main enum Contacts {
    static func main() throws {
        let gpu = MTLCreateSystemDefaultDevice()!
        func mesh(_ name: String) throws -> CastMesh {
            let file = URL(fileURLWithPath: "assets/cast/"+name+".cast")
            return try CastAsset(device: gpu,package: Data(contentsOf: file)).mesh
        }
        let gauge = try mesh("snowGauge")
        let mascot = try mesh("mascot")
        var test = Clearance(gauge,mascot)
        let hands = CastHands(mascot)!
        var ok = true
        for move in CastInteraction.allCases where move != .nudge {
            let fills: [Float] = move == .measure ? [0,0.25,0.62,1] : [move == .hug ? 1 : 0.73]
            for reading in fills {
                for i in 0...Int(120*move.duration) {
                    let t = Float(i)/120
                    test.check(CastPose.interaction(move,at: t,fill: reading,sockets: test.rig,hands: hands),at: t)
                }
            }
            // Sample the return as well as a new reach into a different grip.
            var player = CastAnimator(.wave,at: 0)
            player.hands = hands
            player.sockets = test.rig
            player.interact(move,at: 0,reduced: false)
            player.beginPlayback(at: 0)
            let when = Double(move.keyTime)
            player.interact(move == .spin ? .lean : .spin,at: when,reduced: false)
            for i in 0...180 {
                let dt = Double(i)/120
                test.check(player.pose(at: when+dt,reduced: false),at: move.keyTime+Float(dt))
            }
            if !test.result(move.rawValue) { ok = false }
            if !test.checkTransitions(move,hands: hands) { ok = false }
        }
        for name in ["bear","bolt","cactus","drop","penguin","snowman","sun","yeti"] {
            let actor = try mesh(name+"Avatar")
            var bust = Clearance(gauge,actor,portrait: true)
            for i in 0...360 {
                let t = Float(i)/120
                var pose = CastPose.object(actor.joints,fill: 0.73,at: t,still: false,model: name+"Avatar")
                pose.look(at: bust.rig,time: t,fill: 0.73,still: false)
                bust.check(pose,at: t)
            }
            if !bust.result(name) { ok = false }
        }
        if !ok { exit(1) }
    }
}
#endif
