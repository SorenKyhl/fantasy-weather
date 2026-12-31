import Foundation
import simd

enum SignatureCheck {
    /// Exercise actual reduced curves, including the end of the final hold.
    /// Sampling at a loop boundary alone would mask a bad last key.
    static func verify(_ all: [String:CastTake], on mesh: CastMesh, city: String) {
        let suffix = String(city.dropFirst(4))
        let idle = all["idle"+suffix]!, score = all["scored"+suffix]!
        precondition(idle.rig == city && score.rig == city)
        precondition(idle.loop && !score.loop && idle.impacts.isEmpty)
        precondition(score.impacts == [score.still] && score.still > 0)
        let floor = ToyFloor(mesh)
        var maxSink: Float = 0, maxGap: Float = 0, step: Float = 0
        for take in [idle,score] {
            var was = CastPose()
            var active = false
            for i in 0...take.duration {
                let pose = take.sample(Float(i)/600)
                let gap = floor.bottom(pose)-floor.rest
                maxGap = max(maxGap,gap)
                maxSink = max(maxSink,-gap)
                for j in mesh.joints {
                    let a = pose[j.name], b = was[j.name]
                    step = max(step,distance(a.shift,b.shift))
                    let turn = abs(dot(a.rotation.vector,b.rotation.vector))
                    precondition(turn > 0.997, "Single-tick jump in \(take.name) \(j.name)")
                    if abs(a.rotation.real) < 0.994 || abs(a.size.y-1) > 0.025 { active = true }
                }
                if i == 0 || i == take.duration {
                    for m in pose.matrices(mesh.joints) {
                        for k in 0...3 {
                            precondition(distance(m[k],matrix_identity_float4x4[k]) < 0.001,
                                         "Bad splice \(take.name) at \(i)")
                        }
                    }
                }
                was = pose
            }
            precondition(active, "Static signature \(take.name)")
        }
        if city == "cityBoston" {
            let m = score.sample(Float(score.still)/600).matrices(mesh.joints)
            let i = mesh.joints.firstIndex { $0.name == "claw1" }!
            let j = mesh.joints.firstIndex { $0.name == "claw0" }!
            let left = floor.solids[j].map { m[j]*$0 }.map(\.x).max()!
            let right = floor.solids[i].map { m[i]*$0 }.map(\.x).min()!
            print("Boston claw separation",right-left)
            precondition((-0.003...0.005).contains(right-left))
        }
        print("Footing \(city) · sink \(maxSink) · flight \(maxGap) · step \(step)")
        precondition(maxSink < 0.0035 && step < 0.061,city)
    }
}
