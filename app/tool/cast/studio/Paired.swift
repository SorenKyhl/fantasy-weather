// A paired performance is solved once in actor space. The two exports share
// timestamps, but each sidecar only contains the bones for its own CST1.
import Foundation
import simd

enum Paired {
    typealias B = CastBeat
    static func takes(_ hands: CastHands) -> [TakeSource] {
        [
            TakeSource("stamp","mascot",0.8,0.645,[0.42]) { strike($0,hands).0 },
            TakeSource("stampStrike","stamp",0.8,0.645,[]) { strike($0,hands).1 },
            TakeSource("win","mascot",1.4,1.24,[0.9]) { win($0,hands).0 },
            TakeSource("crownLift","crown",1.4,1.24,[]) { win($0,hands).1 },
            TakeSource("puffBurst","snowPuff",0.6,0.48,[],sample: powder),
        ]
    }

    static func torso(_ pose: CastPose) -> CastMatrix {
        pose["base"].matrix(at: .zero)*pose["body"].matrix(at: V3(0,1.08,0))
    }

    // Shape each cross-section in its own bind frame. The cuff tapers
    // into the mitt, with a fuller upper arm on an overhead reach.
    static func sleeve(_ p: inout CastPose, _ side: String, span: Float) {
        let stretch = B.ease(0.63,1.22,span)
        for i in 0...6 {
            let r = 1+stretch*(0.263-0.136*Float(i)/6)
            p["arm"+side+String(i)].size = V3(r,1,r)
        }
    }

    static func strike(_ t: Float, _ hands: CastHands) -> (CastPose,CastPose) {
        var c = Cloud(t), prop = CastPose()
        let brace = c.hold(0,0.051,0.064,0.152)
        let heave = c.hold(0.054,0.243,0.312,0.414)
        let lift = c.ease(0.068,0.298)
        let v = clamp((t-0.301)/0.119)
        // Accelerate all the way to the block. The heavy shoe stops before
        // the headband, cheeks and sleeves have finished travelling.
        let carry = lift*(1-v*v)
        let lean = c.hold(0.325,0.42,0.463,0.637)
        let press = c.hold(0.357,0.42,0.444,0.552)
        let bounce = Toys.hop(t,0.454,0.524,0.613)
        let rock = c.ring(0.459,0.341,1.53)
        let lag = -c.ring(0.082,0.32,1.28)+c.ring(0.409,0.391,1.71)
        let finish = c.ease(0.453,0.619)
        let set = c.hold(0.59,0.62,0.624,0.685)
        let flare = c.hold(0.396,0.424,0.444,0.583)
        c.load(1-0.116*brace+0.104*heave-0.198*press+0.079*rock-0.051*set)
        c.p["body"].turn = V3(0.094+0.128*brace-0.409*heave+0.364*c.hold(0.377,0.427,0.458,0.637)-0.138*finish,
                               0.068*(1-heave)-0.054*lean,0.052-0.116*heave+0.076*rock)
        c.p["body"].shift = V3(0,-0.112*press+0.086*heave,-0.118+0.16*carry-0.037*lean)
        c.p.expression = V4(max(brace,c.hold(0.372,0.414,0.488,0.578)),0,1,0.31+0.63*heave+0.637*finish)
        c.p.accent = V4(0,0.97*carry-0.76*(1-carry)*(1-finish),0,0)
        c.p.detail.z = 0.78*heave+finish
        c.p.shadowWidth = 1+0.225*press+0.094*brace
        c.p.studio = 1.16*carry-0.79*rock
        c.p.light = 0.387*flare
        c.follow(-lag,lag,press+0.41*brace)
        prop.shadow = 0
        prop.light = 0.93*flare
        prop.studio = c.p.studio
        let reach = 4*carry*(1-carry)
        let h = 0.013+2.276*carry+0.096*bounce+0.117*(1-lift)*(1-brace)
        let z = 0.839+0.148*reach+0.094*c.hold(0.35,0.389,0.396,0.419)+0.07*lean-0.228*B.ease(0.873,1,carry)
        prop["base"].shift = V3(-0.039*carry,h,z)
        prop["base"].size = 0.562*B.volume(1-0.124*press+0.064*rock-0.031*set)
        prop["base"].turn = V3(0.077*carry+0.057*bounce,0.125*carry,-0.074*carry+0.057*bounce)
        let map = prop["base"].matrix(at: .zero)
        for (d,n) in Cloud.sides {
            // Solve against the outermost vertex of each rounded grip,
            // then keep the palm orientation while shaping the sleeve.
            let point = map.point(V3(d*0.902,0.225,0))
            c.p.reach(d,hands: hands,grip: .clasp,point: point,
                      normal: normalize(map.vector(V3(d,0,0))),
                      tangent: normalize(map.vector(V3(0,1,0.45-0.72*carry))),
                      weight: 1,scale: 1.09)
            let solved = c.p["hand"+n]
            let wrist = V3(d*0.54,0.414,0.094)+solved.shift
            c.mitt(d,hand: wrist,grip: CastGrip.clasp.bend,size: 1.09,
                   arc: V3(0.146-0.069*carry,-0.067+0.057*carry,-0.031))
            c.p["hand"+n] = solved
            sleeve(&c.p,n,span: length(solved.shift - V3(0,0.452,0)))
        }
        return (c.p,prop)
    }

    static func win(_ t: Float, _ hands: CastHands) -> (CastPose,CastPose) {
        var c = Cloud(t), prop = CastPose()
        let coil = c.hold(0,0.089,0.114,0.221)
        let fire = c.hold(0.105,0.194,0.218,0.316)
        let air = Toys.hop(t,0.141,0.5,0.9)
        let turn = c.ease(0.105,0.854)
        let plant = c.hold(0.823,0.9,0.925,1.043)
        let lift = c.ease(0.524,0.856)
        let hero = c.ease(0.617,1.058)
        let feint = c.hold(0.147,0.436,0.51,0.823)
        let spring = c.ring(0.923,0.477,1.57)
        let lag = -c.ring(0.128,0.624,1.2)+c.ring(0.849,0.551,1.58)
        let light = c.hold(0.846,0.925,0.989,1.282)
        let smile = c.hold(0.139,0.276,0.75,0.882)
        c.load(1-0.174*coil+0.129*fire+0.052*air-0.229*plant+0.134*spring)
        c.p["base"].shift.y = 0.539*air
        c.p["base"].turn.y = B.tau*turn-0.477*coil+0.177*spring
        c.p["body"].turn += V3(0.161*coil-0.152*air+0.216*plant-0.137*hero,
                                0.369*air-0.288*hero,0.146*coil-0.229*air+0.057*hero-0.087*spring)
        c.p["body"].shift = V3(-0.089*hero,0.042*hero-0.048*plant,0.038*hero)
        c.p.expression = V4(max(coil,plant),c.hold(1.041,1.12,1.151,1.259),1,0.66+0.321*smile+0.308*hero)
        c.p.detail.z = smile
        c.p.accent.x = 0.963*c.hold(0.636,0.832,1.012,1.173)
        c.p.studio = -1.49*air+1.243*hero+0.312*spring
        c.p.light = 0.371*light
        c.p.shadow = 1-0.648*air
        c.p.shadowWidth = 1+0.146*coil-0.21*air+0.233*plant
        c.legs(air,spread: 0.466,kick: 0.476,lead: -0.52)
        c.p["footR"].turn.y += 0.344*hero
        c.follow(-lag,lag,plant)
        let off = V3(-0.763-0.234*feint+0.118*hero,0.581+0.39*feint+0.116*hero,0.356+0.127*hero)
        c.mitt(-1,hand: off,turn: V3(0.41,0.21,0.86+0.17*feint-0.89*hero),
               grip: 0.76+0.23*hero,arc: V3(0.143+0.119*hero,-0.097,-0.069))
        let palm = V3(0.763+0.068*feint+0.398*lift,0.581+0.326*feint+0.626*lift+0.073*spring,
                      0.356+0.124*coil+0.115*hero)
        c.mitt(1,hand: palm,turn: V3(0.41+1.132*lift,-0.21+0.327*lift,-0.86+0.739*lift),
               grip: 0.76-0.565*lift,thumb: 0.76-0.367*lift,size: 1.1+0.061*lift,
               arc: V3(0.143-0.065*lift,-0.097-0.088*lift,-0.069))
        // The crown opens beyond the far shoulder, floats, then seats on
        // the palm. Hold the underside against the hand during recovery.
        let show = c.ease(0.546,0.714)
        let toss = Toys.hop(t,0.568,0.714,0.9)
        let bob = Toys.hop(t,0.914,0.982,1.079)
        prop["base"].size = V3(repeating: 0.415*show*(1+0.131*toss))
        prop["base"].turn = V3(0.073+0.231*toss,-1.18*(1-show)-0.147*toss-0.039*hero,
                               -0.046+0.218*toss-0.143*spring)
        let base = prop["base"]
        let point = torso(c.p).point(palm) + V3(0,0.174*c.p["base"].size.y,0.073)
        let normal = base.rotation.act(V3(0,-1,0))
        let original = c.p["handR"]
        c.p.reach(1,hands: hands,grip: .flat,point: point,normal: normal,
                  tangent: normalize(V3(0.841,0,0.437)),weight: 1,scale: 1.17)
        let solved = original.blended(to: c.p["handR"],lift)
        let wrist = V3(0.54,0.414,0.094)+solved.shift
        c.mitt(1,hand: wrist,grip: 0.76-(0.76-CastGrip.flat.bend)*lift,
               arc: V3(0.143-0.044*lift,-0.097-0.087*lift,-0.069+0.017*lift))
        c.p["handR"] = solved
        sleeve(&c.p,"R",span: length(solved.shift - V3(0,0.452,0)))
        let fly = V3(0.148*toss+0.834*(1-show),0.291*toss+0.058*bob,0.11*toss)
        prop["base"].shift = point + fly + 0.01*base.size.x*normal
        prop.shadow = 0
        prop.studio = c.p.studio
        prop.light = 0.724*light
        return (c.p,prop)
    }

    static func powder(_ t: Float) -> CastPose {
        var prop = CastPose()
        prop.shadow = 0
        for i in 0..<6 {
            let a = Float(i)*Float.pi/3+0.273
            let age = t-0.22-Float((i*5)%4)*0.006
            let travel = clamp(age/(0.202+0.018*Float(i%3)))
            let drift = 1-(1-travel)*(1-travel)
            let grow = B.ease(0,0.21,travel)*(1-B.ease(0.25,1,travel))
            let height = 4*travel*(1-travel)*(0.185+0.053*Float(i%2))
            let bone = "puff"+String(i)
            prop[bone].size = V3(1.26,1.09,1.16)*grow
            prop[bone].shift = V3(0.541*sin(a)*drift,height,0.426*cos(a)*drift)
            prop[bone].turn = V3(-0.718*cos(a)*drift,a,1.16*sin(a)*drift)
        }
        return prop
    }
}
