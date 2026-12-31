// Reaction strength is a choice of gesture and silhouette. It never
// replays the same motion three times with a different playback speed.
import Foundation
import simd

extension Cloud {
    static func picks(_ hands: CastHands) -> [TakeSource] {
        [
            TakeSource("pickSmall","mascot",0.55,0.215,[0.215]) { littleClap($0,hands) },
            TakeSource("pickGood","mascot",0.8,0.31,[0.305],sample: fistPump),
            TakeSource("pickGreat","mascot",1.25,0.44,[0.44],sample: starKick),
            TakeSource("loss","mascot",1.75,0.66,[0.435],sample: loss),
        ]
    }

    static func littleClap(_ t: Float, _ hands: CastHands) -> CastPose {
        var c = Self(t)
        let wind = c.hold(0,0.052,0.069,0.182)
        let tap = c.hold(0.077,0.215,0.228,0.414)
        let bob = c.hold(0.138,0.215,0.236,0.349)
        let lag = c.ring(0.219,0.331,1.26)
        let grin = c.hold(0.053,0.164,0.303,0.494)
        c.load(1+0.058*wind-0.118*bob+0.071*lag)
        c.p["body"].turn += V3(0.121*bob-0.059*wind,-0.085*tap,-0.101*tap+0.073*lag)
        c.p["body"].shift.y = -0.047*bob
        c.p.expression = V4(bob,0,1,0.66+0.301*grin)
        c.p.accent.y = -0.317*tap
        c.p.shadowWidth = 1+0.112*bob
        for (d,n) in sides {
            let palm = V3(d*(0.763+0.158*wind),0.581+0.076*wind+0.065*lag,0.356)
            c.mitt(d,hand: palm)
            let target = V3(0,0.534+0.029*lag,0.816)
            c.p.reach(d,hands: hands,grip: .clasp,point: target,normal: V3(d,0,0),
                      tangent: V3(0,1,0.19),weight: tap,scale: 1.194)
            // Keep the sleeves on the forward side of the cloud when
            // the knuckles meet, with the elbows tucked down.
            let wrist = c.p["hand"+n]
            let bent = V3(0.143+0.116*tap,-0.097-0.061*tap,-0.069+0.146*tap)
            c.mitt(d,hand: V3(0.54*d,0.414,0.094)+wrist.shift,
                   grip: 0.76+0.06*tap,arc: bent)
            c.p["hand"+n] = wrist
        }
        c.p.light = 0.184*bob
        c.p.studio = -0.739*tap
        c.follow(-lag,0.42*lag,bob)
        return c.p
    }

    static func fistPump(_ t: Float) -> CastPose {
        var c = Self(t)
        let coil = c.hold(0,0.066,0.08,0.197)
        let hop = Toys.hop(t,0.087,0.266,0.469)
        let pump = c.hold(0.093,0.305,0.357,0.604)
        let lift = c.hold(0.097,0.172,0.19,0.317)
        let set = c.hold(0.398,0.469,0.484,0.579)
        let follow = c.ring(0.3,0.292,1.081)+0.78*c.ring(0.462,0.338,1.47)
        let spring = c.ring(0.483,0.317,1.42)
        let grin = c.hold(0.109,0.235,0.422,0.755)
        c.load(1-0.154*coil+0.108*lift+0.035*hop-0.173*set+0.092*spring)
        c.p["base"].shift = V3(0.076*hop,0.321*hop,0)
        c.p["body"].turn += V3(0.113*coil-0.083*pump+0.135*set,
                                0.242*coil-0.323*pump,0.169*coil-0.221*pump+0.101*follow)
        c.p.expression = V4(max(coil,set),0,1,0.66+0.316*grin)
        c.p.expression.y = c.hold(0.207,0.288,0.328,0.394)
        c.legs(hop,spread: 0.328,kick: 0.514,lead: 0.689)
        let up = V3(0.763-0.114*coil+0.262*pump,0.581-0.072*coil+0.827*pump+0.124*follow,
                    0.356+0.196*coil+0.048*pump)
        c.mitt(1,hand: up,turn: V3(0.41+0.251*pump,-0.21-0.588*pump,-0.86+0.455*pump),
               grip: 0.76+0.24*grin,size: 1.1+0.247*pump,
               arc: V3(0.143-0.061*pump,-0.097-0.1*pump,-0.069))
        c.mitt(-1,hand: V3(-0.763+0.207*pump,0.581+0.094*pump,0.356+0.209*pump),
               arc: V3(0.143+0.082*pump,-0.097,-0.069))
        c.p.show("hello",1.083*c.hold(0.219,0.305,0.337,0.474))
        c.p["hello"].shift = V3(0.203,0.154,0.03)*pump
        c.p.shadow = 1-0.432*hop
        c.p.shadowWidth = 1+0.146*(coil+set)-0.118*hop
        c.p.light = 0.428*c.hold(0.202,0.305,0.333,0.467)
        c.p.studio = 1.177*pump
        c.follow(-follow,follow,set)
        return c.p
    }

    static func starKick(_ t: Float) -> CastPose {
        var c = Self(t)
        let wind = c.hold(0,0.068,0.106,0.224)
        let launch = c.hold(0.119,0.216,0.228,0.331)
        let reach = c.hold(0.132,0.396,0.595,0.877)
        let kick = c.hold(0.271,0.44,0.528,0.76)
        let left = clamp((t-0.135)/0.305)
        let right = clamp((t-0.44)/0.373)
        let air = 1-powf(1-left,2.56)-powf(right,2.44)
        let press = c.hold(0.742,0.813,0.829,0.955)
        let lag = -c.ring(0.151,0.472)+0.77*c.ring(0.439,0.373)+c.ring(0.806,0.444)
        let bounce = c.ring(0.824,0.426,1.53)
        let grin = c.hold(0.145,0.279,0.817,1.132)
        c.load(1-0.198*wind+0.134*launch+0.042*air-0.248*press+0.141*bounce)
        c.p["base"].shift = V3(-0.047*air,0.682*air,0)
        c.p["base"].turn.y = 0.667*wind-0.35*air+0.257*kick
        c.p["body"].turn += V3(0.224*wind-0.113*air+0.148*press,-0.294*wind+0.244*reach,
                                0.176*wind-0.231*kick+0.077*bounce)
        c.p.expression = V4(max(wind,press),0,1,0.66+0.34*grin)
        c.p.detail.z = c.hold(0.206,0.384,0.623,0.938)
        c.p.accent.y = -0.271*kick
        c.legs(air,spread: 0.383,kick: 0.312)
        c.p["thighL"].turn += V3(-0.882,0.147,-0.711)*kick
        c.p["thighR"].turn += V3(0.912,0,0.282)*kick
        c.p["footL"].turn.z += 0.478*kick
        for (d,_) in sides {
            let high: Float = d > 0 ? 1 : 0
            let y = 0.581-0.076*wind+(0.217+0.597*high)*reach+0.063*lag
            let palm = V3(d*(0.763+(0.403-0.18*high)*reach),y,0.356-0.137*reach+0.196*wind)
            let open = high*reach
            let roll = -0.86-0.667*reach+1.173*open+0.153*lag
            c.mitt(d,hand: palm,turn: V3(0.41-0.392*open,-0.21*d,d*roll),
                   grip: 0.76*(1-reach)+0.981*(reach-open),size: 1.1+0.164*reach,
                   arc: V3(0.143-0.071*reach,-0.097+0.045*reach,-0.069))
        }
        for i in 0...5 {
            let k = Float(i), key = "paper"+String(i)
            let a = k*Float.pi/3+0.264
            let u = clamp((t-0.341-0.033*sin(k*4.36))/0.799)
            let fade = B.hold(0,0.17,0.667,1,u)
            let radius = 0.438*(1-(1-u)*(1-u))
            c.p.show(key,fade*1.079)
            c.p[key].turn = V3(1.16*sin(7*u+a),0.571*sin(8*u+a),5.407*u+a)
            c.p[key].shift = V3(cos(a)*(radius-0.097),1.341*u-1.682*u*u,0.193*sin(a))
        }
        c.p.shadow = 1-0.752*air
        c.p.shadowWidth = 1+0.178*wind+0.238*press-0.252*air
        c.p.light = 0.717*c.hold(0.298,0.44,0.47,0.671)
        c.p.studio = 1.538*air+0.536*bounce
        c.follow(-lag,0.728*lag,press)
        return c.p
    }

    static func loss(_ t: Float) -> CastPose {
        var c = Self(t)
        let wait = c.hold(0,0.081,0.175,0.361)
        let slump = c.hold(0.152,0.435,0.728,1.137)
        let land = c.hold(0.351,0.435,0.455,0.587)
        let longFace = c.hold(0.12,0.363,0.768,1.201)
        let chin = c.hold(0.739,1.081,1.297,1.692)
        let tap = c.hold(0.937,1.097,1.121,1.271)+0.639*c.hold(1.231,1.348,1.379,1.574)
        let lift = c.hold(0.812,1.068,1.413,1.72)
        let lag = c.ring(0.414,0.659)+0.587*c.ring(1.078,0.638)
        let peek = c.hold(0.052,0.143,0.293,0.42)
        c.load(1+0.071*wait-0.155*slump-0.092*land+0.093*lag+0.041*chin)
        c.p["body"].shift = V3(-0.061*slump,-0.126*slump+0.037*chin,0.021*tap)
        c.p["body"].turn += V3(-0.082*wait+0.209*slump-0.044*chin,-0.112*slump-0.197*chin,
                                0.136*slump-0.121*chin+0.074*tap)
        c.p.expression = V4(c.hold(0.296,0.418,0.567,0.697),c.hold(1.02,1.189,1.31,1.459),
                            1-0.949*longFace,0.66-0.49*longFace+0.197*chin)
        c.p.worry(0.599*longFace,weight: longFace)
        c.p.accent = V4(-0.735*peek,-0.713*longFace+0.627*peek,0,0)
        c.p.show("oops",1.783*c.hold(0.237,0.389,0.726,0.938))
        // Follow the measured cheek contour under the right eye, then
        // release the bead just as the chin starts to rise again.
        let roll = c.ease(0.263,0.955)
        let z = 0.502+0.073*B.ease(0,0.374,roll)-0.032*B.ease(0.69,1,roll)
        c.p["oops"].shift = V3(-0.129+0.061*roll,-0.269-0.283*roll,z-0.466)
        c.p["oops"].turn.z = -0.283*slump
        for (d,_) in sides {
            let handUp: Float = d > 0 ? lift : 0
            let pat: Float = d > 0 ? tap : 0
            let palm = V3(d*(0.763-0.084*slump-0.263*handUp-0.169*pat),
                          0.581-0.064*slump+0.198*handUp-0.089*pat,
                          0.356-0.127*slump+0.359*handUp-0.091*pat)
            c.mitt(d,hand: palm,turn: V3(0.41-0.319*slump,-0.21*d-0.993*handUp,
                                         d*(-0.86-1.003*slump+1.368*handUp)),
                   grip: 0.76-0.521*slump+0.147*handUp,
                   arc: V3(0.143+0.131*handUp,-0.097,-0.069))
        }
        c.p["thighL"].turn.z -= 0.167*slump
        c.p["footR"].turn.y += 0.312*slump
        c.p.shadowWidth = 1+0.149*slump
        c.p.studio = -0.951*slump+0.854*lift
        c.follow(-lag,lag,0.589*slump)
        return c.p
    }
}
