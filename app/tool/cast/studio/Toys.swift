// All city motions play on the shared base joint, over the existing
// city-specific detail rig. One asset per gesture, independent of roster size.
import Foundation
import simd

enum Toys {
    static var takes: [TakeSource] {
        [
            TakeSource("drop","city",0.6,0.48,[0.22],sample: drop),
            TakeSource("lineUp","city",0.3,0.14,[0.14],sample: lineUp),
            TakeSource("sitOut","city",0.5,0.5,[0.266],sample: sitOut),
            TakeSource("backIn","city",0.5,0.224,[0.32],sample: backIn),
            TakeSource("pickPop","city",0.45,0.178,[0.17],sample: pickPop),
            TakeSource("scored","city",0.55,0.135,[0.135],sample: scored),
            TakeSource("idleWobble","city",2,0,[],loop: true,sample: idle),
        ]
    }

    static func drop(_ t: Float) -> CastPose {
        var p = CastPose()
        let fall = clamp(t/0.22)
        let wind = CastBeat.hold(0,0.04,0.046,0.114,t)
        let air = 1-CastBeat.ease(0.154,0.22,t)
        let stretch = CastBeat.hold(0.039,0.141,0.16,0.218,t)
        let press = CastBeat.hold(0.163,0.22,0.238,0.319,t)
        let snap = CastBeat.hold(0.251,0.317,0.32,0.39,t)
        let u = clamp((t-0.279)/0.162)
        let hop = 4*u*(1-u)
        let land = CastBeat.hold(0.397,0.443,0.455,0.531,t)
        let ring = CastBeat.ring(t-0.449,0.151,waves: 1.02)
        let y = 1-0.063*wind+0.124*stretch-0.28*press+0.111*snap-0.086*land+0.083*ring
        let x = 1/sqrt(y)+0.1214887*press
        p["base"].size = V3(x,y,1/(x*y))
        p["base"].shift.y = 3*(1-fall*fall)+0.209*hop
        p["base"].turn = V3(0.084*air-0.044*hop,0.411*air-0.093*hop,-0.183*air+0.061*hop)
        p.shadow = 1-0.927*(1-fall*fall)-0.36*hop
        p.shadowWidth = 1-0.52*air+0.297*press-0.124*hop+0.108*land
        p.light = 0.44*CastBeat.hold(0.176,0.231,0.239,0.377,t)
        p.studio = -0.89*air+0.751*hop
        return p
    }
    typealias B = CastBeat

    static func hop(_ t: Float, _ start: Float, _ top: Float, _ end: Float) -> Float {
        let climb = clamp((t-start)/(top-start))
        let descent = clamp((t-top)/(end-top))
        return 1-(1-climb)*(1-climb)-descent*descent
    }

    static func lineUp(_ t: Float) -> CastPose {
        var p = CastPose()
        let air = hop(t,0.047,0.14,0.237)
        let crouch = B.hold(0,0.041,0.046,0.093,t)
        let land = B.hold(0.197,0.237,0.243,0.299,t)
        let spring = B.ring(t-0.241,0.059,waves: 0.8)
        p["base"].size = B.volume(1-0.094*crouch+0.121*air-0.117*land+0.054*spring)
        p["base"].shift.y = 0.354*air
        p["base"].turn = V3(-0.041*air,0.126*air,-0.083*air)
        p.shadowWidth = 1+0.12*land-0.13*air
        p.shadow = 1-0.43*air
        p.studio = -0.79*air
        p.light = 0.286*air
        return p
    }

    static func sitOut(_ t: Float) -> CastPose {
        var p = CastPose()
        let inhale = B.hold(0,0.071,0.081,0.228,t)
        let exhale = B.ease(0.087,0.266,t)
        let sigh = B.hold(0.142,0.266,0.274,0.42,t)
        let nod = B.ring(t-0.263,0.237,waves: 1.18)
        p["base"].size = B.volume(1+0.051*inhale-0.15*exhale-0.069*sigh+0.053*nod)
        p["base"].turn = V3(0.161*exhale-0.063*inhale+0.062*sigh,0.181*exhale,0.13*exhale+0.045*nod)
        p["base"].shift = V3(0.116*exhale,0.043*exhale,0)
        p.shadowWidth = 1+0.117*exhale+0.047*sigh
        p.studio = -0.58*exhale
        return p
    }

    static func backIn(_ t: Float) -> CastPose {
        var p = sitOut(0.5)
        let curl = B.hold(0,0.065,0.072,0.132,t)
        let spring = B.ease(0.064,0.182,t)
        let air = hop(t,0.087,0.201,0.32)
        let land = B.hold(0.267,0.32,0.336,0.434,t)
        let rebound = B.ring(t-0.337,0.163,waves: 1.12)
        p["base"].turn = p["base"].turn*(1-spring)+V3(-0.088*air,-0.236*air,-0.091*air)
        p["base"].shift *= 1-spring
        p["base"].shift.y += 0.435*air
        let y = 0.85+0.15*spring-0.099*curl+0.139*air-0.184*land+0.084*rebound
        p["base"].size = B.volume(y)
        p.shadowWidth = 1+0.117*(1-spring)-0.19*air+0.144*land
        p.shadow = 1-0.551*air
        p.studio = -0.58*(1-spring)+0.98*air
        p.light = 0.464*B.hold(0.097,0.201,0.245,0.43,t)
        return p
    }

    static func pickPop(_ t: Float) -> CastPose {
        var p = CastPose()
        let load = B.hold(0,0.052,0.062,0.132,t)
        let air = hop(t,0.064,0.17,0.305)
        let pop = B.hold(0.074,0.167,0.184,0.349,t)
        let land = B.hold(0.251,0.305,0.313,0.394,t)
        let flutter = B.ring(t-0.319,0.131,waves: 1.21)
        p["base"].size = B.volume(1-0.151*load+0.133*air-0.135*land+0.054*flutter)
        p["base"].turn = V3(-0.11*pop,0.417*pop-0.161*load,0.187*air-0.082*flutter)
        p["base"].shift = V3(0.074*air,0.287*air,0.159*pop)
        p.shadow = 1-0.496*air
        p.shadowWidth = 1+0.137*(load+land)-0.142*air
        p.light = 0.66*pop
        p.studio = -1.18*pop
        return p
    }

    static func scored(_ t: Float) -> CastPose {
        var p = CastPose()
        let hold = B.hold(0,0.051,0.055,0.102,t)
        let pulse = B.hold(0.047,0.135,0.161,0.32,t)
        let echo = B.ring(t-0.201,0.349,waves: 1.47)
        let glint = B.hold(0.037,0.135,0.172,0.46,t)
        // The contact stays put. The chest inflates and the head
        // bobs back a beat later, without starting another jump.
        p["base"].size = B.volume(1-0.082*hold+0.151*pulse-0.154*echo)
        p["base"].turn = V3(-0.159*pulse+0.069*echo,0.083*echo,-0.126*pulse+0.113*echo)
        p["base"].shift.y = 0.063*pulse
        p.shadowWidth = 1+0.059*hold-0.089*pulse+0.071*echo
        p.light = 0.929*glint
        p.studio = 1.29*glint-1.05*echo
        p.accent.z = B.ease(0.039,0.421,t)
        return p
    }

    static func idle(_ t: Float) -> CastPose {
        var p = CastPose()
        let angle = B.tau*t/2
        let rise = 0.5-0.5*cos(angle)
        let sway = sin(angle)
        p["base"].size = B.volume(1+0.017*sway)
        p["base"].turn = V3(0.021*sin(2*angle),0.139*sway,-0.077*sway)
        p["base"].shift.y = 0.088*rise
        p.shadowWidth = 1-0.061*rise
        p.shadow = 1-0.13*rise
        p.studio = 0.76*sway
        return p
    }

    // First point on a ten-step scale. Bake the level and independent cap
    // against the real bind pivots. Both platforms consume plain v1 curves.
    static func fillPulse(_ t: Float, model: String, rig: [CastMesh.Joint]) -> CastPose {
        let amount = 0.1*B.ease(0.022,0.1,t)
        let pulse = CastPulse(elapsed: t-0.1,amount: 0.81)
        var p = CastPose.object(rig,fill: amount,at: t,still: false,model: model,response: pulse)
        let names = Set(rig.map(\.name))
        p.joints = p.joints.filter { names.contains($0.key) }
        let load = B.hold(0,0.039,0.045,0.093,t)
        let hit = B.hold(0.041,0.1,0.108,0.218,t)
        let echo = B.ring(t-0.113,0.237,waves: 1.37)
        let x = 1-0.043*load+0.08*hit-0.049*echo
        let y = 1-0.051*load+0.048*hit+0.075*echo
        p["base"].size = V3(x,y,1/(x*y))
        p["base"].turn.z = -0.049*load+0.036*echo
        p.accent.z = B.ease(0.036,0.291,t)
        p.accent.w = 1
        p.light = 0.91*B.hold(0.047,0.1,0.135,0.334,t)
        p.studio = 1.15*hit-0.951*echo
        p.shadowWidth = x
        return p
    }
}
