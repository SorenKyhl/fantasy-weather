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
        self["portrait"].turn *= 1-0.735*look
        self["portrait"].turn += V3(0.148*look+0.162*nod,0.514*look,-0.091*look)
        self["crest"].turn.z += swing*0.131
        self["umbrella"].turn.z += swing*0.084
        for eye in ["blink0","blink1"] { self[eye].shift += V3(0.018,-0.009,0)*gaze }
        prop = CastProp.portrait(rig,at: t,fill: fill,still: still)
    }
}

extension CastClip {
    // A loop is a whole phrase, not the duration of an individual beat.
    // Each value also lands on a frame boundary in a 60 fps recording.
    var period: Float {
        switch self {
        case .welcome, .wave: return 2.65
        case .point: return 2.8
        case .wait: return 3.6
        case .oops: return 2.9
        case .rain: return 2.7
        case .snow: return 3.3
        case .heat: return 2.75
        case .dance: return 2
        case .shuffle: return 1.8
        case .landing, .cheer: return 3.4
        case .gauge: return CastInteraction.lean.duration
        }
    }

    var keyTime: Float {
        switch self {
        case .welcome, .wave: return 0.66
        case .point: return 0.82
        case .rain: return 0.83
        case .snow: return 0.71
        case .heat: return 0.95
        case .gauge: return CastInteraction.lean.keyTime
        case .wait: return 1.07
        case .oops: return 0.63
        case .cheer, .landing, .dance, .shuffle: return 0.34
        }
    }
}

extension CastPose {
    static func sample(_ id: CastClip, at seconds: Float, still: Bool = false) -> Self {
        let clip = still ? id.still : id
        let elapsed = still ? clip.keyTime : max(0,seconds)
        // Keep the waiting beat alive while the entrance delay elapses.
        let lead = min(1,elapsed/0.63)
        let clock = clip == .welcome ? elapsed-0.406*(1.39*lead+0.22*lead*lead-0.61*lead*lead*lead) : elapsed
        let t = clock.truncatingRemainder(dividingBy: clip.period)
        let a = CastBeat.tau*t/clip.period
        let breath = sin(a)
        var p = Self()
        for key in attachments { p.show(key,0) }
        p.studio = 0.97*sin(a)
        p["body"].turn = V3(-0.052,0.209+0.026*breath,0.128+0.018*sin(2*a))
        p["body"].shift = V3(0.019*breath,0.026+0.021*breath,0)
        p["body"].size = CastBeat.volume(1+0.014*breath)
        p["footL"].turn.y = -0.21
        p["footR"].turn = V3(0.04,0.17,0.071)
        p["thighL"].shift.x = -0.014
        p["thighR"].shift.x = 0.027
        p["handL"].size = V3(repeating: 1.13)
        p["handR"].size = V3(repeating: 1.15)
        p["band"].turn.z = 0.014*sin(2*a-0.62)
        p["band"].shift.y = 0.011*sin(2*a-0.43)
        p.expression = V4(0,0,1,0.88+0.057*breath)
        switch clip {
        case .wave,.welcome:
            p.waveHello(t,a)
            if clip == .welcome { p.arrive(elapsed) }
        case .point: p.point(t,a)
        case .wait,.gauge: p.waiting(t,a) // Unpaired fallback while the prop loads.
        case .oops: p.surprise(t,a)
        case .rain,.snow,.heat: p.weather(clip,t,a)
        case .cheer,.landing: p.celebrate(elapsed,a,landing: clip == .landing,still: still)
        case .dance,.shuffle: p.dance(t,a,shuffle: clip == .shuffle)
        }
        if still { p.light = 0 }
        return p
    }

    mutating func worry(_ angle: Float, weight: Float = 1) {
        for (d,name) in [(Float(-1),"browL"),(1,"browR")] {
            self[name].turn.z = -d*angle
            self[name].shift = V3(-d*0.034,0.009,0.047)*weight
            self[name].size = V3(repeating: 1)-V3(0.14,0.23,0.11)*weight
        }
    }

    // The soft parts travel a little farther and settle later. Keep the
    // blush tangent to the cheeks instead of stretching the whole face.
    private mutating func follow(_ a: Float, ripple: Float, roll: Float = 0) {
        self["band"].shift.y += 0.046*ripple
        self["band"].turn.z += 0.071*roll
        for (d,id) in [(Float(-1),"cheekL"),(1,"cheekR")] {
            self[id].shift.y = 0.004*sin(a-0.36*d)+0.014*ripple+0.004*d*roll
            self[id].size = CastBeat.volume(1+0.067*ripple+0.029*d*roll)
        }
    }

    private mutating func hip(_ a: Float, counter: Float = 0) {
        let y = 0.022*sin(a-0.51)
        arm(-1,middle: V3(-0.831-0.045*counter,0.666+y,0.193),
            hand: V3(-0.639-0.042*counter,0.59+y+0.021*counter,0.442+0.043*counter),
            turn: V3(0.07,-1.96,-0.71+0.133*counter),grip: 0.97)
    }

    private mutating func waveHello(_ t: Float, _ a: Float) {
        // Draw the elbow down, open on an arc and lead the two sweeps
        // with the wrist. The second wave is shorter and a little smaller.
        let gather = CastBeat.hold(0,0.19,0.203,0.43,t)
        let rise = CastBeat.spring(t-0.202,1.19,waves: 1.21,drag: 6.54)
        let lift = rise*(1-CastBeat.ease(1.55,2.38,t))
        let open = CastBeat.hold(0.14,0.44,1.81,2.34,t)
        let arc = 4*open*(1-open)
        let phase = (t-0.418)*11.8+0.62*CastBeat.ease(0.85,1.35,t)
        let sweep = CastBeat.hold(0.29,0.48,1.22,1.62,t)*(1-0.27*CastBeat.ease(0.75,1.25,t))
        let hand = sin(phase)*sweep, wrist = sin(phase-0.49)*sweep
        let lag = CastBeat.ring(t-0.28,0.94)+0.36*CastBeat.ring(t-2.02,0.59)
        self["body"].turn += V3(0.092*gather,0.062*lift-0.052*gather,0.063*lift-0.051*gather+0.021*hand)
        self["body"].shift += V3(0.033*lift,-0.077*gather+0.035*lift,0)
        self["body"].size *= CastBeat.volume(1-0.054*gather+0.014*lift)
        self["footR"].turn.z += 0.089*lift
        self["footR"].shift.y += 0.019*lift
        hip(a,counter: hand+0.36*lift)
        let elbow = V3(0.81+0.047*lift+0.087*arc,0.72+0.146*lift-0.09*gather,0.158)
        let palm = V3(0.819+0.054*lift-0.073*hand+0.119*arc,
                      0.753+0.264*lift-0.083*gather+0.033*wrist,0.399+0.076*arc)
        arm(1,middle: elbow,hand: palm,turn: V3(-0.055+0.125*wrist,-0.25-0.138*hand,
            -0.77+0.351*lift+0.459*wrist),grip: 0.49*(1-open))
        self["handR"].size = V3(repeating: 1.16+0.068*open+0.031*lag)
        show("hello",sweep*(0.95+0.151*hand))
        self["hello"].turn.z = 0.185*wrist
        self["hello"].shift = V3(-0.089*hand,0.029*wrist,0)
        expression.x = max(CastBeat.blink(t,at: 0.183,width: 0.154),CastBeat.blink(t,at: 1.853))
        expression.w = 0.66+0.31*open+0.027*sin(a)
        accent.x = 0.5*CastBeat.hold(0.016,0.139,0.23,0.448,t)
        light = 0.14*CastBeat.hold(0.42,0.57,0.58,0.79,t)
        follow(a,ripple: lag,roll: 0.31*wrist+0.34*lag)
    }

    private mutating func arrive(_ t: Float) {
        // Paper entrance. Fast last third, a short compression on contact
        // and one five-point return. First contact is still at 620 ms.
        let u = clamp((t-0.30)/0.32)
        let fall = u*u*u*(4-3*u)
        let bounce = CastBeat.hold(0.62,0.71,0.71,0.80,t)
        let press = CastBeat.hold(0.54,0.632,0.641,0.725,t)
        let settle = CastBeat.ring(t-0.78,0.684)
        let stretch = CastBeat.hold(0.301,0.508,0.537,0.612,t)
        self["base"].size = CastBeat.volume(1-0.115*press+0.045*stretch-0.039*settle)
        self["band"].shift.y += 0.029*stretch-0.047*press+0.04*settle
        self["band"].turn.z += 0.068*settle
        rise = 40*(1-fall)+5*bounce
        shadow = 1-0.66*rise/40
        shadowWidth = 1+0.119*press-0.21*rise/40+0.057*settle
    }

    private mutating func point(_ t: Float, _ a: Float) {
        let gather = CastBeat.hold(0.04,0.231,0.258,0.482,t)
        let reach = CastBeat.spring(t-0.22,1.07)*(1-CastBeat.ease(1.93,2.642,t))
        let open = CastBeat.hold(0.203,0.485,2,2.627,t)
        let check = CastBeat.hold(0.969,1.175,1.25,1.51,t)
        let arc = 4*open*(1-open)
        let lag = CastBeat.ring(t-0.459,0.88)
        self["body"].shift += V3(-0.043*reach+0.063*gather,0.021*reach-0.04*check,0)
        self["body"].turn = V3(0.033+0.094*check,0.016-0.273*reach,0.121+0.145*reach-0.083*gather)
        self["thighR"].turn.z = 0.063*reach
        self["footR"].turn.z -= 0.049*reach
        arm(-1,middle: V3(-0.802-0.05*arc,0.64+0.154*reach,0.16),
            hand: V3(-0.713-0.205*reach+0.07*gather,0.58+0.07*reach-0.045*check+0.118*arc,0.422+0.131*arc),
            turn: V3(0.131,-0.11,1.04+1.06*reach+0.141*lag),grip: 1,index: 1-open)
        self["indexL"].size.y += 0.45*open
        arm(1,middle: V3(0.807+0.031*reach,0.58,0.093),
            hand: V3(0.754+0.082*reach,0.528+0.054*gather+0.019*sin(a),0.333),
            turn: V3(0.69,0.16,-0.54-0.088*lag),grip: 0.924)
        accent.x = -CastBeat.hold(0.026,0.142,1.314,1.521,t)
        accent.y = -0.65*open*(1-check)
        expression.x = CastBeat.blink(t,at: 1.58)
        expression.w = 0.69+0.27*open-0.109*check
        follow(a,ripple: lag-0.43*check,roll: lag)
    }

    private mutating func waiting(_ t: Float, _ a: Float) {
        let glance = CastBeat.hold(0.22,0.837,1.95,2.59,t)
        let sit = CastBeat.hold(1.732,2.18,2.368,3.181,t)
        let tap = sin(3*a-0.23)*(1-0.8*sit)
        let sigh = CastBeat.ring(t-2.195,0.894)
        self["body"].shift = V3(-0.022-0.031*sit,-0.301+0.02*sin(a)-0.042*sit,0)
        self["body"].turn = V3(-0.092-0.071*glance+0.17*sit,0.154+0.138*glance,0.165+0.044*glance+0.051*sit)
        self["body"].size *= CastBeat.volume(1-0.043*sit)
        self["thighL"].turn.x = -0.84
        self["thighR"].turn.x = -0.918+0.157*tap
        self["thighL"].shift = V3(0.074,-0.163,0.151)
        self["thighR"].shift = V3(0.063,-0.182+0.015*tap,0.181)
        self["footL"].turn = V3(0.24,-0.21,0.14)
        self["footR"].turn = V3(-0.282+0.063*tap,0.52,0.124*sin(3*a-0.779))
        arm(-1,middle: V3(-0.403,0.534,0.486),hand: V3(-0.438,0.754+0.016*sigh,0.559),
            turn: V3(-0.1,-1.18,-0.66),grip: 0.96)
        arm(1,middle: V3(0.44,0.507,0.465),hand: V3(-0.024,0.45+0.019*tap,0.533),
            turn: V3(-0.48+0.068*tap,0.085,2.36),grip: 0.91)
        expression.x = max(CastBeat.blink(t,at: 0.196),CastBeat.blink(t,at: 2.092,width: 0.311))
        expression.z = 0.86-0.082*sit
        expression.w = 0.51-0.21*sit+0.042*sin(a)
        accent.x = 0.82*CastBeat.hold(0.07,0.263,1.496,1.72,t)
        accent.y = CastBeat.hold(0.109,0.313,1.826,2.01,t)
        shadowWidth = 1.046+0.051*sit
        follow(a,ripple: -sigh,roll: 0.36*sigh)
    }

    private mutating func surprise(_ t: Float, _ a: Float) {
        let duck = CastBeat.hold(0.025,0.174,0.193,0.423,t)
        let startled = CastBeat.spring(t-0.17,0.85,drag: 6)*(1-CastBeat.ease(1.513,2.574,t))
        let cover = CastBeat.hold(0.185,0.589,1.802,2.589,t)
        let drop = CastBeat.hold(0.248,0.442,1.091,1.53,t)
        let lag = CastBeat.ring(t-0.332,0.872)
        let exhale = CastBeat.hold(1.187,1.46,1.53,2.15,t)
        self["body"].turn = V3(-0.041+0.197*exhale,0.118+0.124*startled,0.143-0.072*startled+0.031*lag)
        self["body"].shift += V3(-0.047*startled,0.046*startled-0.086*duck-0.069*exhale,0)
        self["body"].size *= CastBeat.volume(1+0.044*startled-0.089*duck-0.064*exhale)
        hip(a,counter: -0.62*startled)
        let arc = 4*cover*(1-cover)
        arm(1,middle: V3(0.796,0.577+0.036*cover,0.211),
            hand: V3(0.76-0.21*cover+0.119*arc,0.519+0.32*cover+0.032*lag,0.4+0.165*cover+0.098*arc),
            turn: V3(0.28,0.343+0.534*cover,-0.217+0.781*cover+0.154*lag),grip: 0.92)
        expression.x = max(CastBeat.blink(t,at: 0.141),CastBeat.blink(t,at: 1.414,width: 0.257))
        expression.z = 0.78*(1-cover)+0.17*exhale
        expression.w = 0.57+0.19*cover-0.11*exhale
        accent.x = 0.71*CastBeat.hold(0.025,0.156,0.636,0.787,t)
        accent.y = 0.69*CastBeat.hold(0.214,0.352,0.883,1.16,t)
        worry(0.69*cover,weight: cover)
        show("oops",drop*(1+0.15*lag))
        self["oops"].shift = V3(0,0.037+0.06*lag-0.232*CastBeat.ease(0.729,1.559,t),0.058)
        self["oops"].turn.z = 0.17*lag
        follow(a,ripple: lag,roll: 0.69*lag)
    }
}

extension CastPose {
    private mutating func weather(_ id: CastClip, _ t: Float, _ a: Float) {
        self["body"].turn.y -= 0.048
        self["footR"].turn.z = 0.05
        switch id {
        case .rain:
            // Five little showers with two quite different reactions.
            let brace = CastBeat.hold(0.069,0.284,0.328,0.589,t)
            let splash = CastBeat.ring(t-0.48,0.793)
            let flick = CastBeat.hold(0.356,0.698,1.217,2.055,t)
            let recoil = CastBeat.ring(t-0.69,0.787)
            let second = CastBeat.hold(1.526,1.795,1.861,2.457,t)
            let pulse = 0.5+0.5*cos(5*a-2.19)
            detail.w = 1
            show("wet")
            self["wet"].shift.y = 0.013*sin(2*a-0.52)
            self["pool"].size = V3(1+0.026*pulse,1.023+0.107*splash,1-0.027*pulse)
            expression.x = max(CastBeat.blink(t,at: 0.28),CastBeat.blink(t,at: 1.78))
            expression.y = (1-expression.x)*CastBeat.hold(0.306,0.451,1.127,1.431,t)
            accent.y = 0.84*CastBeat.hold(0.051,0.227,0.381,0.751,t)
            self["body"].turn += V3(0.092*brace-0.079*second,0.089*second,-0.104*brace+0.033*recoil)
            self["body"].shift.y += -0.065*brace+0.029*flick-0.039*second
            self["body"].size *= CastBeat.volume(1-0.064*brace+0.029*splash-0.036*second)
            self["band"].shift.y -= 0.039
            hip(a,counter: -flick)
            let palm = V3(0.818+0.142*flick,0.692+0.229*flick+0.053*recoil-0.071*brace,
                          0.238+0.108*second+0.229*flick*(1-flick))
            arm(1,middle: V3(0.802,0.672+0.044*flick,0.045),hand: palm,
                turn: V3(0.441+0.167*recoil,0.95,-0.79+0.25*flick+0.237*recoil),grip: 0.96)
            for (i,name) in ["rain0","rain1","rain2"].enumerated() {
                let k = Float(i)
                let u = (5*t/CastClip.rain.period+k/3+0.196).truncatingRemainder(dividingBy: 1)
                let size = CastBeat.hold(0,0.15,0.762,1,u)
                show(name,size)
                self[name].shift = V3(0.113-0.34*u,-1.27*u-0.46*u*u,0.27+0.071*k)
                self[name].size.y *= 0.89+0.21*u
            }
            light = 0.12*CastBeat.hold(0.567,0.714,0.735,0.925,t)
            follow(a,ripple: splash-0.38*second,roll: recoil)
        case .snow:
            detail.z = 1
            for key in ["powder","drift","mound","catchL","catchR"] { show(key) }
            let left = CastBeat.hold(0.059,0.47,0.899,1.489,t)
            let right = CastBeat.hold(1.479,1.871,2.361,3.094,t)
            let land = CastBeat.ring(t-0.652,0.969)+CastBeat.ring(t-2.086,1.026)
            self["body"].turn.y += 0.173*(right-left)
            self["body"].turn.z += 0.094*(left-right)
            self["body"].shift += V3(0.055*(right-left),-0.037*land,0)
            self["body"].size *= CastBeat.volume(1-0.042*land)
            expression.x = max(CastBeat.blink(t,at: 1.271),CastBeat.blink(t,at: 2.704))
            accent.x = 0.91*(CastBeat.hold(1.285,1.441,2.307,2.667,t)-CastBeat.hold(0,0.128,0.761,1.042,t))
            accent.y = 0.68-0.81*(left+right)
            self["powder"].shift.y = 0.016*sin(2*a-0.7)+0.066*land
            self["powder"].turn.z = 0.05*sin(2*a-0.45)
            self["drift"].shift.y = 0.016*land
            for (d,name) in [(Float(-1),"L"),(1,"R")] {
                let first = d < 0
                let flake = first ? "flake0" : "flake1"
                let catchIt = first ? left : right
                let hit = CastBeat.ring(t-(first ? 0.635 : 2.062),0.86)
                let u = (t/CastClip.snow.period*(first ? 2 : 3)+(first ? 0.243 : 0.536))
                    .truncatingRemainder(dividingBy: 1)
                show(flake,CastBeat.hold(0,0.139,0.792,1,u))
                self[flake].shift = V3(0.122*sin(2*a+d*0.83)*d,0.34-0.965*u,0.129)
                self[flake].turn.z = d*0.098*sin(3*a+d*0.4)
                let x = 0.811+0.056*catchIt+0.023*sin(2*a+d)
                let y = 0.89+0.141*catchIt-0.11*hit
                arm(d,middle: V3(0.779*d,0.649+0.057*catchIt,0.172),
                    hand: V3(d*x,y,0.361+0.076*catchIt),
                    turn: V3(-1.276+0.17*hit,-0.028*d,(0.14+0.14*hit)*d),grip: 0.159+0.091*catchIt)
                self["catch"+name].shift = V3(-0.046*d,0.007,0.033*hit)
                self["catch"+name].size = CastBeat.volume(1-0.107*hit)
            }
            light = 0.19*max(0,land)
            follow(a,ripple: -land,roll: left-right)
        case .heat:
            detail.y = 1
            for key in ["sun","sweat","fan","tongue"] { show(key) }
            let breath = sin(2*a)+0.24*sin(a)
            // Speed up for a short burst, then let the fan drift. Both
            // the angle and its derivative match at the end of the phrase.
            let stroke = 6*a-0.78*sin(2*a)+0.48*sin(a)
            let burst = 0.804-0.18*cos(2*a)
            let fan = sin(stroke)*burst, delayed = sin(stroke-0.78)*burst
            let sigh = CastBeat.hold(1.372,1.94,1.99,2.513,t)
            self["sun"].turn.z = 0.152*sin(a)
            self["sun"].shift.y = 0.036*cos(a)
            self["sweat"].shift.y = 0.023*cos(2*a-0.35)-0.056*sigh
            self["tongue"].turn.z = -0.138*sin(2*a-0.38)+0.082*delayed
            self["tongue"].shift.y = -0.019*sigh+0.005*delayed
            self["body"].size = CastBeat.volume(0.933+0.022*breath-0.052*sigh)
            self["body"].turn += V3(0.107*sigh,-0.072*sigh,0.029*breath+0.018*fan)
            self["body"].shift.y = -0.06+0.022*breath-0.049*sigh
            worry(0.613+0.066*sigh)
            expression = V4(CastBeat.blink(t,at: 1.793,width: 0.305),0,0.524,0.65+0.073*breath)
            accent.x = CastBeat.hold(0.088,0.286,0.681,0.889,t)
            accent.y = 0.69*CastBeat.hold(0.149,0.323,1.091,1.265,t)
            hip(a,counter: sigh)
            arm(1,middle: V3(0.812,0.572+0.038*fan,0.168),
                hand: V3(0.858+0.063*fan,0.812+0.047*cos(stroke)-0.087*sigh,0.488+0.058*fan),
                turn: V3(0.197+0.418*fan,-0.18,-0.459+0.249*fan),grip: 0.97)
            self["fan"].turn.x = 0.19*delayed
            self["fan"].shift.y = 0.024
            follow(a,ripple: 0.29*delayed,roll: 0.268*fan)
        default: break
        }
    }
}

extension CastPose {
    private mutating func celebrate(_ t: Float, _ a: Float, landing: Bool, still: Bool) {
        let clock = t-(landing ? 0.15 : 0)
        let squat = still ? 0 : CastBeat.hold(0,0.087,0.095,0.193,clock)
        let launch: Float = landing ? 0.103 : 0.122
        let impact: Float = landing ? 0.427 : 0.497
        let u = clamp((clock-launch)/(impact-launch))
        // Preserve the middle of a ballistic arc but soften toe-off and
        // touchdown. Its value and first derivative are zero at both ends.
        let arc = 4*u*(1-u)
        let height: Float = still ? 0 : arc*arc*(2-arc)
        let contact = still ? 0 : CastBeat.hold(impact-0.04,impact+0.025,impact+0.037,impact+0.17,clock)
        let returnWave = still ? 0 : CastBeat.ring(clock-impact-0.031,0.634)
        let spring = CastBeat.ease(0.036,0.267,clock)+0.078*CastBeat.ring(clock-0.226,0.551)
        let up: Float = still ? 1 : spring-0.23*contact
        let size: Float = landing ? 0.9+0.1*CastBeat.spring(clock,0.518) : 1
        let compression = 0.147*squat+0.145*contact-0.069*height-0.047*returnWave
        self["base"].size = size*CastBeat.volume(1-compression)
        self["base"].shift.y = height*(landing ? 0.32 : 0.36)
        self["body"].turn = V3(-0.047+0.113*squat+0.115*contact,
                               0.174+0.058*sin(a),0.135+height*0.055+0.019*sin(2*a))
        self["body"].shift.x = -0.037*squat+0.039*height+0.017*sin(a)
        self["thighL"].turn.z = -0.158-0.224*height
        self["thighR"].turn.z = 0.105+0.085*height
        self["footL"].turn.z = -0.099*height
        self["footR"].turn.z = -0.32*height
        shadow = 1-0.614*height
        shadowWidth = 1-0.24*height+0.114*squat+0.167*contact-0.052*returnWave
        let grin: Float = still ? 1 : CastBeat.hold(0.098,0.182,0.774,1.109,clock)
        expression = V4(max(grin,CastBeat.blink(t.truncatingRemainder(dividingBy: 3.4),at: 2.67)),
                        0,1,0.713+0.286*grin+0.051*sin(a)*(1-grin))
        accent.y = 0.68*squat
        for d: Float in [-1,1] {
            let reach = up+0.026*sin(2*a+d*0.78)
            let y = 0.64+0.559*reach+height*(0.1+0.041*d)-0.103*squat
            let x = 0.786+0.186*reach+0.113*4*reach*(1-reach)
            arm(d,middle: V3(0.796*d,0.619+0.351*reach,0.192),
                hand: V3(x*d,y,0.249+0.079*squat),
                turn: V3(0.77,0.224*d,-d*(0.891-0.398*reach+0.117*returnWave)),grip: 1)
        }
        if !still {
            confetti((clock-0.02)/0.7)
            light = 0.238*CastBeat.hold(0.135,0.272,0.294,0.532,clock)
        }
        follow(a,ripple: returnWave-0.72*contact+0.47*height,roll: 0.54*returnWave-0.4*height)
    }

    private mutating func confetti(_ t: Float) {
        guard t >= 0 && t < 1 else { return }
        for i in 0...5 {
            let k = Float(i)
            let name = "paper"+String(i)
            let angle = k*Float.pi/3+0.264
            let delay = 0.076*(1+cos(k*4.535))
            let u = clamp((t-delay)/(1-delay))
            show(name,CastBeat.hold(0,0.21,0.734,1,u))
            self[name].turn = V3(0.779*sin(4*u+angle),0.64*sin(5*u+angle),3.21*u+angle)
            self[name].shift = V3(cos(angle)*0.231*(2*u-1),0.979*u-1.457*u*u,0.086)
        }
    }

    private mutating func dance(_ t: Float, _ a: Float, shuffle: Bool) {
        // Four weight changes per phrase. The shuffle has a held backbeat
        // and an extra toe accent. The high step travels up in a wide arc.
        let pulse = shuffle ? 0.233*sin(2*a+0.36) : -0.157*sin(a+0.28)
        let phase = 2*a+pulse
        let sway = sin(phase)
        let pickUp = sin(phase-0.138)
        let up = pickUp*pickUp
        let load = cos(2*phase+0.392)
        let pop = cos(4*phase-0.36)
        let side: Float = shuffle ? 0.173 : 0.126
        let hop: Float = shuffle ? 0.042 : 0.114
        let dip: Float = shuffle ? 0.087*load-0.022*pop : 0.089*load
        let turn = sin(phase-0.471)
        self["body"].size = CastBeat.volume(1-dip)
        self["body"].shift = V3(side*sway,hop*up+0.017-0.032*load,0.039*turn)
        self["body"].turn = V3(-0.06+0.075*load,0.121+0.384*turn,(shuffle ? -0.237 : 0.216)*sin(phase-0.246))
        shadow = 1-0.149*up
        shadowWidth = 1+0.093*load
        let gaze = sin(phase+0.414)
        accent.x = 0.59*gaze
        accent.y = 0.148*cos(phase)
        let blink = CastBeat.blink(t,at: shuffle ? 1.183 : 0.857)
        let wink = CastBeat.hold(0.298,0.421,0.509,0.667,t)
        expression = V4(blink,wink*(1-blink),1,0.871+0.114*up)
        for (d,name) in [(Float(-1),"L"),(1,"R")] {
            let step = max(0,d*pickUp)
            let lift = step*step
            let reach = d*sin(phase-0.248)
            let wrist = d*sin(phase-0.691)
            let knee = "thigh"+name, toe = "foot"+name
            self[knee].shift = V3(side*sway*0.79*lift,lift*(shuffle ? 0.096 : 0.14),0.181*lift)
            self[knee].turn = V3(-0.47*lift,0,d*(shuffle ? 0.51 : 0.38)*lift)
            self[toe].turn = V3(-0.269*lift+0.022*load,0.23*d,0.177*d*lift)
            if shuffle {
                let center = 0.858+0.047*reach+0.03*cos(2*phase)
                let palm = V3(center*d,0.743-0.23*reach,0.428+0.122*cos(phase)*d)
                arm(d,middle: V3(0.813*d,0.762-0.14*reach,0.19),hand: palm,
                    turn: V3(0.528+0.12*wrist,-d*0.27,0.672*wrist),grip: 0.969)
            } else {
                let wave = 0.5+0.5*reach
                let open = 0.5+0.5*wrist
                let arc = cos(phase-0.25)
                arm(d,middle: V3(0.827*d,0.631+0.377*wave,0.128),
                    hand: V3(d*(0.934+0.093*arc*arc),0.563+0.766*wave,0.28+0.124*d*arc),
                    turn: V3(-0.213,-d*0.299,d*(-0.483+0.331*wrist)),grip: 0.85-0.799*open)
            }
        }
        let accent: Float = shuffle ? 0.273 : 0.156
        light = 0.139*CastBeat.hold(accent,accent+0.124,accent+0.165,accent+0.326,t)
        confetti((t-accent)/0.923)
        follow(a,ripple: -0.698*cos(2*phase-0.523),roll: sin(phase-0.861))
    }
}
