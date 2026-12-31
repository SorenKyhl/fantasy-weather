import Foundation
import simd

enum TitleCheck {
    static func verify(_ cues: [String:CastTake], meter: CastMesh, sign: CastMesh) {
        let post = cues["titleBeat"]!, label = cues["titleSet"]!
        precondition(post.rig == "snowGauge" && label.rig == "titleGauge")
        precondition(post.impacts == [228] && label.impacts.isEmpty)
        let bank = meter.joints.firstIndex { $0.name=="bank" }!
        let top = Sample.read(sign) { $0.hasPrefix("letterF") }
        let bottom = Sample.read(sign) { $0 == "lower" }
        let names = sign.joints.map(\.name)
        precondition(names.filter { $0.hasPrefix("letter") }.count == 15)
        for (track,model) in [(post,meter),(label,sign)] {
            precondition(track.duration == 900 && track.still == 900 && !track.loop)
            let rest = track.sample(1.5), quiet = track.sample(0,reduced:true)
            precondition(quiet.light == 0 && rest.light == 0)
            precondition(quiet.matrices(model.joints) == rest.matrices(model.joints))
        }
        let hit = post.sample(0.38)
        precondition(abs(hit["base"].shift.y-0.115)<0.0002 && hit["base"].size.y<0.76)
        precondition(hit["cap"].size == .zero && post.sample(0.64)["cap"].size.y < 0.71)
        var error: Float = 0, margin: Float = 10, tightest = 0, volume: Float = 0
        for i in 0...900 {
            let t = Float(i)/600
            let a = post.sample(t), b = label.sample(t)
            let scale = a["base"].size
            volume = max(volume,abs(scale.x*scale.y*scale.z-1))
            error = max(error,distance(a.matrices(meter.joints)[bank].point(.zero),V3(0,0.03,0)))
            for (name,tick) in [("upper",388),("lower",454),("spark0",546),
                                ("spark1",574),("icing0",583),("icing1",612)] where i<=tick {
                precondition(b[name].size == .zero,"Premature title appearance "+name)
            }
            guard i>=522 else { continue }
            let m = b.matrices(sign.joints)
            func y(_ vertex: Sample) -> Float {
                let p = vertex.position(m)
                return p.y-0.042786*p.z
            }
            let space = top.map(y).min()!-bottom.map(y).max()!
            if space < margin { margin = space; tightest = i }
        }
        print("Title · bank drift \(error) · volume \(volume) · letter clearance \(margin) at \(tightest)")
        precondition(error < 0.004 && volume < 0.005 && margin > 0.012)
    }
}
