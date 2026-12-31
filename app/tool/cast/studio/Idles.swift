// Different lengths keep neighbouring cards from moving in unison. All
// four idle choices can be exchanged at their shared neutral boundary.
import Foundation
import simd

extension Cloud {
    static var idles: [TakeSource] {
        [TakeSource("idleLook","mascot",2.85,0.78,[],loop: true,sample: lookAround),
         TakeSource("idleStretch","mascot",3.6,1.34,[],loop: true,sample: stretch),
         TakeSource("idleTap","mascot",2.25,0.635,[],loop: true,sample: heelTap)]
    }

    static func lookAround(_ t: Float) -> CastPose {
        var c = Self(t)
        let breath = 1-cos(B.tau*t/2.85)
        let quick = c.hold(0.078,0.208,0.934,1.126)
        let back = c.hold(1.183,1.331,1.969,2.192)
        let look = c.hold(0.193,0.598,0.993,1.511)
        let second = c.hold(1.242,1.711,1.978,2.671)
        let sway = second-0.934*look
        let lift = c.hold(0.353,0.753,0.99,1.397)
        let nod = c.hold(1.468,1.729,1.802,2.184)
        let lag = c.ring(0.581,0.812)+0.67*c.ring(1.703,0.935)
        c.load(1+0.012*breath+0.026*lift-0.052*nod+0.023*lag)
        c.p["body"].turn += V3(-0.14*lift+0.086*nod,0.369*sway,-0.149*sway-0.049*lag)
        c.p["body"].shift = V3(0.113*sway,0.008*breath,0.029*nod)
        c.p.accent = V4(0.896*(back-quick),0.671*quick-0.33*back,0,0)
        c.p.expression = V4(max(B.blink(t,at: 1.171),B.blink(t,at: 2.386,width: 0.141)),0,
                            1-0.391*lift,0.66-0.167*lift+0.173*second)
        c.p["browL"].shift.y = 0.048*lift
        c.p["browR"].shift.y = 0.041*second
        for (d,_) in sides {
            let x = d*0.763-0.048*sway
            let hand = V3(x,0.581+0.041*d*sway+0.025*lag,0.356-0.081*d*sway)
            c.mitt(d,hand: hand,turn: V3(0.41,-0.21*d,-0.86*d+0.119*sway))
        }
        c.follow(-0.588*lag+0.134*breath,-0.49*sway+0.319*lag)
        c.p.studio = 0.72*sway
        return c.p
    }

    static func stretch(_ t: Float) -> CastPose {
        var c = Self(t)
        let dip = c.hold(0.074,0.316,0.383,0.811)
        let long = c.hold(0.336,0.962,1.593,2.337)
        let yawn = c.hold(0.584,1.084,1.731,2.392)
        let lean = c.hold(0.831,1.323,1.551,1.96)
        let down = c.hold(1.933,2.273,2.327,2.743)
        let sigh = c.hold(1.728,2.238,2.406,3.203)
        let rebound = c.ring(2.312,1.269,1.39)
        let lag = c.ring(0.934,1.374,1.17)-0.906*c.ring(2.196,1.23)
        c.load(1-0.068*dip+0.084*long-0.087*down+0.043*rebound)
        c.p["body"].shift = V3(0.112*lean,0.069*long-0.053*down,0.025*dip)
        c.p["body"].turn += V3(0.097*dip-0.166*yawn+0.104*sigh,0.136*lean,-0.217*lean+0.074*rebound)
        c.p.expression = V4(c.hold(0.43,0.81,1.819,2.182),0,1-0.769*yawn,0.66+0.329*yawn-0.264*sigh)
        for (d,_) in sides {
            let arm = d < 0 ? c.hold(0.277,0.901,1.702,2.481) : c.hold(0.402,1.072,1.868,2.614)
            let swing = 4*arm*(1-arm)
            let palm = V3(d*(0.763+0.123*arm+0.15*swing),
                          0.581+0.841*arm+0.042*lag-0.038*d*lean,0.356-0.412*arm)
            c.mitt(d,hand: palm,turn: V3(0.41-0.661*arm,-0.21*d,d*(-0.86+0.693*arm+0.257*lag)),
                   grip: 0.76-0.707*arm,thumb: 0.76-0.382*arm,
                   arc: V3(0.143-0.064*arm,-0.097+0.118*arm,-0.069-0.04*arm))
        }
        c.p["footL"].turn.x += 0.083*lean
        c.p.shadowWidth = 1+0.066*down-0.057*long
        c.follow(-lag,0.815*lag-0.431*lean,down)
        c.p.studio = -0.734*long+0.533*sigh
        return c.p
    }

    static func heelTap(_ t: Float) -> CastPose {
        var c = Self(t)
        let shift = c.hold(0.068,0.391,1.647,2.199)
        let one = c.hold(0.223,0.399,0.431,0.545)
        let two = c.hold(0.538,0.685,0.702,0.825)
        let three = c.hold(1.153,1.369,1.397,1.541)
        let tap = one+0.801*two+three
        let land = c.hold(0.483,0.545,0.558,0.657)+c.hold(0.751,0.825,0.838,0.959)
                 + c.hold(1.467,1.541,1.559,1.713)
        let lag = c.ring(0.533,0.418)+0.77*c.ring(0.814,0.632)+c.ring(1.534,0.686)
        let bob = 0.5-0.5*cos(B.tau*t/2.25)
        c.load(1+0.025*tap-0.054*land+0.021*lag)
        c.p["body"].shift = V3(-0.144*shift,0.024*bob-0.046*land,0.049*tap)
        c.p["body"].turn += V3(0.051*land,0.119*shift,0.153*shift-0.101*tap+0.046*lag)
        c.p["thighR"].turn.x = -0.574*tap
        c.p["thighR"].turn.z = 0.166*tap
        c.p["footR"].turn += V3(-0.313*tap,0.177*shift,-0.152*tap)
        c.p["footR"].shift.y = 0.032*tap
        c.p.expression = V4(B.blink(t,at: 1.042),0,1,0.66+0.156*tap-0.079*land)
        c.p.accent.x = 0.529*c.hold(0.188,0.361,1.396,1.851)
        for (d,_) in sides {
            let palm = V3(d*(0.763+0.022*shift),0.581+0.098*shift+0.091*tap*d,0.356-0.094*tap*d)
            c.mitt(d,hand: palm,turn: V3(0.41+0.201*lag,-0.21*d,d*(-0.86-0.391*shift)+0.178*tap))
        }
        c.follow(-0.619*lag,lag,0.294*land)
        c.p.studio = 0.41*tap-0.29*bob
        return c.p
    }
}
