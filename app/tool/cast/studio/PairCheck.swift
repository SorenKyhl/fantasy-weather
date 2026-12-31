// Test the shipped, quantized takes against skinned vertices. Socket error
// is measured from the supporting vertex of each hand. For the head and
// feet, test conservative volumes enclosing the crown and stamp.
import Foundation
import simd

enum PairCheck {
    static func verify(_ cues: [String:CastTake], mesh: CastMesh) {
        let hands = CastHands(mesh)!
        let skin = Sample.read(mesh) { name in
            ["body","band","eye","brow","cheek","foot","thigh"].contains(where: name.hasPrefix)
        }
        let checks = [("stamp","stampStrike"),("win","crownLift")]
        var ok = true
        for (actor,item) in checks {
            let take = cues[actor]!, mate = cues[item]!
            var worst: Float = -10, peak: Float = 0, reach: Float = 0
            var whereAt = ""
            for tick in 0...take.duration {
                let t = Float(tick)/600
                let pose = take.sample(t)
                let prop = mate.sample(t)["base"]
                guard prop.size.x > 0.01 else { continue }
                let forward = prop.matrix(at: .zero)
                let inv = forward.inverse
                let torso = pose["base"].matrix(at: .zero) * pose["body"].matrix(at: hands.body)
                let parts = pose.matrices(mesh.joints).map { inv*$0 }
                for (d,n) in [(Float(-1),"L"),(1,"R")] {
                    let bind = V3(0.54*d,0.414,0.094)
                    let hand = pose["hand"+n]
                    let grip: CastGrip = actor == "stamp" ? .clasp : .flat
                    let socket = actor == "stamp" ? V3(d*0.902,0.225,0) : V3(0,0.01,0)
                    let v = hand.matrix(at: bind).point(bind+hands.contact(grip,d))
                    if actor == "stamp" || (d > 0 && (tick == 540 || tick >= 648)) {
                        peak = max(peak,distance(torso.point(v),forward.point(socket)))
                    }
                    reach = max(reach,length(hand.shift-V3(0,0.452,0)))
                }
                for v in skin {
                    let q = v.position(parts)
                    let r = length(V3(q.x,0,q.z))
                    let overlap: Float
                    if actor == "stamp" {
                        let foot = min(0.742-r, q.y+0.023,0.398-q.y)
                        let bar = min(0.379-r,q.y-0.399,0.949-q.y)
                        let knob = min(0.45-r,q.y-0.916,1.428-q.y)
                        overlap = max(foot,bar,knob)
                    } else {
                        overlap = min(1.049-r,q.y-0.01,1.428-q.y)
                    }
                    let depth = overlap*prop.size.x
                    if depth > worst {
                        worst = depth
                        whereAt = "\(mesh.joints[v.first].name) at \(t)s \(q)"
                    }
                }
            }
            let clear = worst <= 0 && peak < 0.004
            if !clear { ok = false }
            print("\(actor) \(take.duration+1) poses · contact error \(peak) · clearance \(-worst) · span \(reach) · \(whereAt)")
        }
        precondition(ok, "Paired contact check")
    }
}
