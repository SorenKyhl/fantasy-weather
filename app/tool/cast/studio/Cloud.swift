// Cloud choreography in +Y-up bind space. One-shot takes share a planted
// pose so the screen can switch to any idle without playing the hit again.
import Foundation
import simd

struct Cloud {
    static var takes: [TakeSource] {
        [
            TakeSource("enter","mascot",1.2,0.675,[0.35],sample: enter),
            TakeSource("cheerBig","mascot",1,0.35,[0.7],sample: cheerBig),
            TakeSource("idleBreath","mascot",1.5,0,[],loop: true,sample: breathe),
        ]
    }
    var p = CastPose()
    let t: Float
    typealias B = CastBeat
    static let sides: [(Float,String)] = [(-1,"L"),(1,"R")]
    init(_ time: Float) {
        t = time
        for key in CastPose.attachments { p.show(key,0) }
        p.expression = V4(0,0,1,0.66)
        p.studio = 0
        p["body"].turn = V3(-0.032,0.085,0.052)
        for (d,n) in Self.sides {
            p["foot"+n].turn.y = d*0.18
            mitt(d)
        }
    }
    func ease(_ a: Float, _ b: Float) -> Float { B.ease(a,b,t) }
    func hold(_ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float { B.hold(a,b,c,d,t) }
    func ring(_ start: Float, _ length: Float, _ waves: Float = 1.46) -> Float {
        B.ring(t-start,length,waves: waves)
    }

    // A cutout should still read as an elbow, wrist, palm and free thumb.
    // Let the pole descend as the wrist rises. The bends turn out past
    // the shoulder first, keeping the soft upper arm away from the eyes.
    mutating func mitt(_ d: Float, hand: V3? = nil, turn: V3? = nil, grip: Float = 0.76,
                       index: Float? = nil, thumb: Float? = nil, size: Float = 1.1,
                       arc: V3 = V3(0.143,-0.097,-0.069)) {
        let palm = hand ?? V3(d*0.763,0.581,0.356)
        let bend = (V3(d*0.54,0.866,0.094)+palm)*0.5 + V3(d*arc.x,arc.y,arc.z)
        p.arm(d,middle: bend,hand: palm,turn: turn ?? V3(0.41,-0.21*d,-0.86*d),
              grip: grip,index: index,thumb: thumb)
        p[d < 0 ? "handL" : "handR"].size = V3(repeating: size)
    }

    // Widen across the screen first. The reciprocal depth preserves
    // volume even for a directed 125% x 70% impact pose.
    mutating func load(_ y: Float, width: Float? = nil) {
        let x = width ?? 1/sqrt(y)
        p["base"].size = V3(x,y,1/(x*y))
    }

    mutating func follow(_ y: Float, _ roll: Float, _ down: Float = 0) {
        p["band"].shift.y = 0.061*y-0.071*down
        p["band"].turn.z = 0.089*roll
        for (d,name) in Self.sides {
            p["cheek"+name].shift.y = 0.013*y+0.004*d*roll
            p["cheek"+name].size = B.volume(1+0.061*y+0.032*d*roll)
        }
    }

    mutating func legs(_ air: Float, spread: Float, kick: Float, lead: Float = 0) {
        for (d,n) in Self.sides {
            let w = air*(1+lead*d)
            p["thigh"+n].turn = V3(-kick*w,0,d*spread*w)
            p["foot"+n].turn += V3(-0.24*w,0,d*0.145*w)
        }
    }

    static func enter(_ t: Float) -> CastPose {
        var c = Self(t)
        let wind = c.hold(0,0.055,0.067,0.19)
        let dive = c.hold(0.048,0.242,0.263,0.347)
        let u = clamp((t-0.048)/0.302)
        let air = 1-c.ease(0.27,0.35)
        let press = c.hold(0.285,0.35,0.364,0.477)
        let spring = c.hold(0.373,0.486,0.493,0.609)
        let up = clamp((t-0.414)/0.328)
        let hop = 4*up*(1-up)
        let land = c.hold(0.691,0.75,0.76,0.846)
        let settle = c.ring(0.759,0.421)
        let open = c.hold(0.376,0.562,0.913,1.194)
        let smile = c.hold(0.377,0.511,0.949,1.197)
        let tuck = 1-c.ease(0.064,0.247)
        let wave = sin(16.75*(t-0.532))*c.hold(0.455,0.591,0.862,1.093)
        let roll = sin(16.75*(t-0.563))*c.hold(0.478,0.614,0.887,1.12)
        let lag = c.ring(0.362,0.555)+0.63*c.ring(0.737,0.449)
        let reach = c.hold(0.112,0.255,0.29,0.357)
        let y = 1-0.09*wind+0.126*dive-0.3*press+0.111*spring-0.119*land+0.047*settle
        c.load(y,width: 1/sqrt(y)+0.0547714*press)
        c.p["base"].shift = V3(-0.237*air*(1-u*u),0.913*(1-u*u)+0.06*wind+0.31*hop,0)
        c.p["base"].turn.y = -0.89*tuck
        c.p["body"].turn += V3(0.298*tuck+0.122*press-0.092*open,
                                -0.182*dive+0.119*open,0.219*air-0.14*press+0.104*open+0.043*wave)
        c.p["body"].shift = V3(0.064*open,-0.038*press+0.023*lag,0)
        c.p.expression = V4(max(tuck,c.hold(0.272,0.34,0.411,0.493)),0,1,0.66-0.441*press+0.34*smile)
        c.p.expression.y = c.hold(0.724,0.794,0.831,0.955)
        c.p.accent.y = -0.71*dive
        c.legs(air+hop,spread: 0.34,kick: 0.42,lead: 0.31)
        for (d,_) in sides {
            let high = d > 0 ? open : c.hold(0.405,0.579,0.625,0.852)
            let swing = d > 0 ? wave : 0
            let x = 0.763+0.213*high+0.172*reach-0.099*swing-0.094*tuck
            let h = 0.581+0.633*high+0.374*reach-0.099*press+0.132*tuck+0.042*lag
            let palm = V3(d*x,h,0.356+0.166*tuck-0.077*reach)
            let r = -0.86+0.547*high+0.291*reach+(d > 0 ? 0.548*roll : 0)
            let unfurl = d > 0 ? c.hold(0.424,0.545,1.009,1.192) : high
            c.mitt(d,hand: palm,turn: V3(0.41-0.44*high,-0.21*d,d*r),
                   grip: 0.76*(1-unfurl)+0.172*press,thumb: 0.76*(1-high),
                   size: 1.1+0.117*high+0.044*lag)
        }
        c.follow(-lag+0.51*dive,roll*0.448+lag,press+0.42*land)
        let spark = c.hold(0.517,0.627,0.73,0.9)
        c.p.show("hello",spark*1.11)
        c.p["hello"].shift = V3(0.108-0.094*wave,0.136,0)*spark
        c.p["hello"].turn.z = 0.291*roll
        c.p.light = 0.351*c.hold(0.386,0.511,0.531,0.751)
        c.p.shadow = 1-0.838*air-0.493*hop
        c.p.shadowWidth = 1-0.38*air+0.245*press-0.191*hop+0.105*land
        c.p.studio = -0.86*tuck+1.4*smile-0.69*wave
        return c.p
    }

    static func cheerBig(_ t: Float) -> CastPose {
        var c = Self(t)
        let wind = c.hold(0,0.069,0.082,0.178)
        let launch = c.hold(0.085,0.162,0.175,0.273)
        // The launch is shorter than the fall. Keep apex velocity zero
        // on both sides of the held X silhouette.
        let climb = clamp((t-0.095)/0.255)
        let fall = clamp((t-0.35)/0.35)
        let air = 1-powf(1-climb,2.36)-powf(fall,2.48)
        let up = c.hold(0.077,0.293,0.514,0.758)
        let grin = c.hold(0.099,0.213,0.594,0.951)
        let press = c.hold(0.637,0.7,0.718,0.819)
        let spring = c.ring(0.728,0.272,1.17)
        let lag = -c.ring(0.1,0.451)+c.ring(0.659,0.337)
        c.load(1-0.182*wind+0.138*launch+0.034*air-0.247*press+0.142*spring)
        c.p["base"].shift.y = 0.668*air
        c.p["body"].turn += V3(0.185*wind-0.107*air+0.114*press,-0.139*up,-0.123*air+0.057*spring)
        c.p.expression = V4(max(wind,press),0,1,0.66-0.32*wind+0.34*grin)
        c.p.detail.z = grin
        c.p.accent.y = 0.43*air
        c.legs(air,spread: 0.72,kick: 0.348,lead: 0.13)
        for (d,_) in sides {
            let y = 0.581+0.817*up-0.108*wind-0.085*press+0.106*lag
            let palm = V3(d*(0.763+0.256*up+0.11*4*up*(1-up)),y,0.356+0.081*wind)
            c.mitt(d,hand: palm,turn: V3(0.41+0.245*up,-0.21*d,d*(-0.86+0.28*up+0.187*lag)),
                   grip: 0.76+0.24*grin,thumb: 0.76+0.239*up,size: 1.1+0.152*up,
                   arc: V3(0.143-0.097*up,-0.097+0.043*up,-0.069))
        }
        c.follow(-lag,0.43*lag,press)
        c.p.shadow = 1-0.72*air
        c.p.shadowWidth = 1+0.177*wind-0.27*air+0.246*press
        c.p.light = 0.38*c.hold(0.111,0.239,0.337,0.521)
        c.p.studio = 1.12*air+0.38*spring
        return c.p
    }

    static func breathe(_ t: Float) -> CastPose {
        var c = Self(t)
        let a = B.tau*t/1.5
        let breath = sin(a)
        let late = 0.5-0.5*cos(a)
        c.p["body"].size = B.volume(1+0.023*breath)
        c.p["body"].shift.y = 0.032*breath
        c.p["body"].turn.z += 0.019*late
        for (d,n) in sides { c.p["hand"+n].turn.z -= d*0.068*late }
        c.follow(0.28*late,0.14*breath)
        c.p.expression.w += 0.086*breath
        c.p.studio = 0.58*breath
        return c.p
    }
}
