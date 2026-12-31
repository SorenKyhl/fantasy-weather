// Measure packed takes against the same moving clearance envelopes used
// for the app's procedural gestures. A front grip must also clear the
// relief and sit ahead of the ruler for the entire time it is spinning.
import Foundation
import simd

enum GaugeCheck {
    static func verify(_ sources: [String:CastTake], cloud: CastMesh, gauge: CastMesh) {
        let hands = CastHands(cloud)!
        var check = Clearance(gauge,cloud)
        let rig = check.rig
        let ruler = Sample.read(gauge) { ["base","fill","level"].contains($0) }
        let z = ruler.map { $0.p.z }.max()!
        let v = V3(Float(0.54),0.414,0.094)
        var ok = true
        for (key,partner,old) in [("leanClose","gaugeLean",CastInteraction.lean),("spinFront","gaugeSpin",.spin)] {
            let hero = sources[key]!, mate = sources[partner]!
            let spin = old == .spin
            var span: Float = 0, before: Float = 0, drift: Float = 0, arc: Float = 0
            var nearest: Float = 2, miss: Float = 0, speed: Float = 0
            var last = simd_quatf(real: 1,imag: .zero)
            var at = "", when = ""
            var bank: V3?
            for i in 0...hero.duration {
                let t = Float(i)/600
                var pose = hero.sample(t)
                let ruler = mate.sample(t)
                var bones = ruler.joints
                let root = bones.removeValue(forKey:"base")!
                let matrix = root.matrix(at: .zero)
                let floor = matrix.point(ruler["bank"].shift)
                if let bank { drift = max(drift,distance(bank,floor)) } else { bank = floor }
                pose.prop = CastProp(model: root,joints: bones,value: ruler.detail.x,glint: ruler.light,
                                     reflection: ruler.accent.z,shadow: 1,floor: floor,size: root.size.x)
                check.check(pose,at: t)
                let legacy = CastPose.interaction(old,at: t,fill: 0.73,sockets: rig,hands: hands)
                before = max(before,length(legacy["handR"].shift - V3(0,0.452,0)))
                let arm = pose["handR"]
                let reach = length(arm.shift - V3(0,0.452,0))
                if reach > span { span = reach; at = String(t) }
                let points = (0...6).map { pose["armR"+String($0)].shift - V3(0,0.452*Float($0)/6,0) }
                arc = max(arc,zip(points,points.dropFirst()).map { distance($0,$1) }.reduce(0,+))
                if i > 0 {
                    let delta = 2*acos(min(1,abs(dot(last.vector,arm.rotation.vector))))
                    if delta > speed { speed = delta; when = String(t) }
                }
                last = arm.rotation
                let held = spin ? (0.434...2.679).contains(t) : (0.71...1.989).contains(t)
                if !held { continue }
                let parent = pose["base"].matrix(at:.zero)*pose["body"].matrix(at:hands.body)
                let palm = parent*arm.matrix(at:v)
                let pin = palm.point(v+hands.contact(spin ? .clasp : .flat,1))
                let tip = spin ? V3(0,rig.hub.y,z) : ruler["cap"].matrix(at:rig.cap).point(rig.lean)
                let center = matrix.point(tip)
                miss = max(miss,distance(center,pin))
                if spin { nearest = min(nearest,palm.point(v).z-center.z) }
            }
            let clear = check.result(key)
            print(key,"span",before,"→",span,"at",at,"arc",arc,"bank",drift,"contact",miss,
                  "wrist lead",spin ? nearest : 0,"angular step",speed,when)
            if !clear || drift > 0.002 || miss > 0.005 || nearest < 0.15 ||
                span > before*0.79 || speed > 0.1 { ok = false }
        }
        precondition(ok,"Gauge clearance, reach or wrist problem")
    }
}
