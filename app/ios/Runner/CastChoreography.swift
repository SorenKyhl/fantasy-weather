import Foundation
import simd

extension CastPose {
    /// A bust has a fixed shoulder seam and no arms. Its gaze leads the
    /// head as the same little ruler fills beside it. The nod lands on
    /// the cap's response, then the eyes find the viewer again.
    mutating func look(at rig: GaugeSockets, time t: Float, fill: Float, still: Bool) {
        let look = still ? Float(0) : CastBeat.hold(0.21,0.874,1.869,2.706,t)
        let nod = still ? Float(0) : CastBeat.hold(1.043,1.327,1.385,1.807,t)
        let swing = still ? Float(0) : CastBeat.ring(t-1.323,0.84)
        let gaze = still ? Float(0) : CastBeat.hold(0.054,0.315,1.71,2.16,t)
        self["base"].shift.x -= 0.369
        self["portrait"].turn += V3(0.148*look+0.162*nod,0.514*look,-0.091*look)
        self["crest"].turn.z += swing*0.131
        self["umbrella"].turn.z += swing*0.084
        for eye in ["blink0","blink1"] { self[eye].shift += V3(0.018,-0.009,0)*gaze }
        prop = CastProp.portrait(rig,at: t,fill: fill,still: still)
    }
}
