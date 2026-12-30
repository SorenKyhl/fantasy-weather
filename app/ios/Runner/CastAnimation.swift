import Foundation
import simd

extension CastPose {
    /// Cross sections follow a quadratic spine. Each has its own
    /// transform in the torso frame, so the full sleeve stays connected
    /// even as the palm turns independently or a clip is interrupted.
    mutating func arm(_ direction: Float, middle: V3, hand: V3, turn: V3,
                      grip: Float, index: Float? = nil, thumb: Float? = nil) {
        let name = direction < 0 ? "L" : "R"
        let root = V3(0.54*direction,0.866,0.094)
        let control = middle*2-(root+hand)*0.5
        var last = V3(direction,0,0)
        var frame = simd_quatf(angle: direction*Float.pi/2,axis: V3(0,0,1))
        for i in 0...6 {
            let t = Float(i)/6
            let a = root+(control-root)*t, b = control+(hand-control)*t
            let p = a+(b-a)*t
            var part = CastTransform()
            part.shift = p-(root-V3(0,t*0.452,0))
            if simd_length_squared(b-a)>0.000001 {
                let tangent = normalize(b-a)
                frame = simd_quatf(from: last,to: tangent)*frame
                last = tangent
                part.axis = frame
            }
            self["arm"+name+String(i)] = part
        }
        let palm = "hand"+name
        self[palm].shift = hand - V3(direction*0.54,0.414,0.094)
        self[palm].turn = turn
        func fold(_ grip: Float) -> CastTransform {
            CastTransform(shift: V3(0,-0.068*grip,0.004*grip),turn: V3(1.42*grip,0,0),
                          size: V3(1-0.08*grip,1-0.50*grip,1+0.21*grip))
        }
        self["fingers"+name] = fold(grip)
        self["index"+name] = fold(index ?? grip)
        let bend = thumb ?? grip
        self["thumb"+name].turn = V3(1.41*bend,0,-direction*1.84*bend)
        self["thumb"+name].shift = V3(direction*0.063*bend,-0.046*bend,-0.002*bend)
        self["thumb"+name].size = V3(1+0.21*bend,1-0.28*bend,1+0.11*bend)
    }

    static func greeting(_ t: Float) -> Self {
        var pose = Self()
        let a = Float.pi * t
        pose["body"].turn = V3(-0.058,0.278+0.032*sin(a),0.182+0.024*sin(a))
        pose["body"].shift = V3(0.036,0.038+0.018*sin(a*2),0)
        pose["footR"].turn = V3(0.04,0.17,0.157)
        pose["footL"].turn.y = -0.21
        pose["thighL"].shift = V3(-0.015,0.006,0)
        pose["thighR"].shift = V3(0.037,0,0)
        pose["thighR"].turn.z = 0.076
        pose["footR"].shift.y = 0.024
        pose["band"].turn.z = 0.015*sin(a*2-0.48)
        pose["band"].shift.y = 0.008*sin(a*4-0.3)
        pose.arm(-1,middle: V3(-0.831,0.666,0.193),hand: V3(-0.639,0.59,0.442),
                 turn: V3(0.07,-1.96,-0.71),grip: 1)
        pose.arm(1,middle: V3(0.837,0.855,0.125),hand: V3(0.862+0.032*sin(4*a),0.978,0.413),
                 turn: V3(-0.06,-0.2,-0.405+0.36*sin(4*a)),grip: 0)
        pose["handR"].size = V3(repeating: 1.23)
        pose["handL"].size = V3(repeating: 1.14)
        pose.expression = V4(0,0,1,1)
        return pose
    }
}

enum CastClip: String, CaseIterable {
    case wave, point, rain, snow, heat, cheer, gauge, wait, oops, dance, shuffle
    case welcome, landing

    var still: Self {
        switch self {
        case .welcome: return .wave
        case .landing, .dance, .shuffle: return .cheer
        default: return self
        }
    }
}

/// Display-time sampling. On interruption, carry the incoming velocity of
/// the visible pose, including any prop and partially blended facial keys.
struct CastAnimator {
    private(set) var clip: CastClip
    private(set) var started: Double
    private(set) var action: CastInteraction?
    private var source, previous: CastPose?
    private var release: CastRelease?
    private var scoring: Double?
    private(set) var celebrated = false
    var sockets: GaugeSockets?
    var hands: CastHands?
    var portrait: [CastMesh.Joint]?
    var value: Float = 0.74

    init(_ clip: CastClip, at time: Double) {
        self.clip = clip
        started = time
        celebrated = clip == .landing
    }

    mutating func beginPlayback(at time: Double) {
        started = time
        release = nil
        source = nil
        previous = nil
        if scoring != nil { scoring = time }
    }

    private mutating func interrupt(_ t: Double, reduced: Bool) {
        // During a grip, interpolating two completed skeletons would cut
        // through the solid staff. Finish or unwind the physical reach on
        // its own path. A second interruption only changes the destination.
        if !reduced, let release, t < release.end { return }
        if !reduced, let rig = sockets, let hands,
           let old = action ?? (clip == .gauge ? .lean : nil), old != .nudge,
           t-started >= 0.25,
           let departure = CastRelease(old,at: t,began: started,held: action == nil,fill: value) {
            release = departure
            started = departure.end
            previous = departure.pose(at: started-1.0/480,rig: rig,hands: hands)
            source = departure.pose(at: started,rig: rig,hands: hands)
        } else {
            let was = reduced ? nil : pose(at: t-1.0/480,reduced: false)
            let poseNow = reduced ? nil : pose(at: t,reduced: false)
            previous = was
            source = poseNow
            release = nil
            started = t
        }
    }

    mutating func play(_ target: CastClip, at t: Double, reduced: Bool) {
        guard target != .landing || !celebrated else { return }
        if target == .landing { celebrated = true }
        interrupt(t,reduced: reduced)
        action = nil
        clip = target
    }

    mutating func interact(_ target: CastInteraction, at t: Double, reduced: Bool) {
        interrupt(t,reduced: reduced)
        action = target
    }

    mutating func repeatPreview(at t: Double) {
        celebrated = false
        play(.welcome,at: t,reduced: false)
    }

    mutating func score(at t: Double) { scoring = t }

    func shine(at t: Double, reduced: Bool) -> Float {
        guard let scoring, !reduced else { return 0 }
        let phase = Float(t-scoring)
        return CastBeat.hold(0,0.09,0.1,0.54,phase)
    }

    private func sample(_ elapsed: Float, still: Bool) -> CastPose {
        if let portrait {
            var p = CastPose.object(portrait,fill: value,at: elapsed,still: still)
            if action == .nudge, let sockets {
                p.look(at: sockets,time: elapsed,fill: value,still: still)
            }
            return p
        }
        if let sockets, let hands, action != nil || clip == .gauge {
            return CastPose.interaction(action ?? .lean,at: elapsed,fill: value,
                                        sockets: sockets,hands: hands,still: still,leaned: action == nil)
        }
        return CastPose.sample(still ? clip.still : clip,at: elapsed,still: still)
    }

    func pose(at t: Double, reduced: Bool) -> CastPose {
        if !reduced, let release, t < release.end, let sockets, let hands {
            return release.pose(at: t,rig: sockets,hands: hands)
        }
        let elapsed: Float = reduced ? 0 : Float(max(0,t-started))
        let target = sample(elapsed,still: reduced)
        guard !reduced, let source, let previous, elapsed < 0.25 else { return target }
        if elapsed == 0 { return source }
        let advance = elapsed*exp(-28*elapsed)*480
        let moving = previous.mix(source,1+advance)
        return moving.mix(target,CastBeat.ease(0,0.25,elapsed))
    }
}

extension CastPose {
    static let attachments = [
        "wet","pool","rain0","rain1","rain2","powder","drift","mound","catchL","catchR","flake0","flake1",
        "sun","sweat","tongue","fan","oops","paper0","paper1","paper2","paper3","paper4","paper5",
        "hello"
    ]

    mutating func show(_ name: String, _ size: Float = 1) {
        self[name].size = V3(repeating: max(0,size))
    }

    static func sample(_ clip: CastClip, at t: Float, still: Bool = false) -> Self {
        // Frequencies are evaluated at the render time, independent of 60/120 Hz.
        let beat = Float.pi*t
        let cycle = t.truncatingRemainder(dividingBy: 3.54)
        let blink = still ? 0 : ramp(1.08,1.155,cycle)*(1-ramp(1.17,1.266,cycle))
        var pose = Self.greeting(t)
        for name in attachments { pose.show(name,0) }
        pose.expression.x = blink
        pose["body"].size = V3(1-0.008*sin(2*beat),1+0.014*sin(2*beat),1)
        switch clip {
        case .wave, .welcome:
            pose.show("hello",0.92+0.16*cos(4*beat))
            pose["hello"].turn.z = 0.075*sin(4*beat-0.37)
            if clip == .welcome {
                // A 40 pt drop. First contact 320 ms into the 500 ms move.
                let u = clamp((t-0.3)/0.5)
                let bounce = 4*clamp((u-0.64)/0.36)*(1-clamp((u-0.64)/0.36))
                pose.rise = 40*(1-pow(min(1,u/0.64),2))+5*bounce
                let landing = ramp(0.54,0.64,u)*(1-ramp(0.64,1,u))
                pose["base"].size = V3(1+0.056*landing,1-0.084*landing,1)
                pose.shadow = 1-0.65*pose.rise/40
            }
        case .point:
            let reach = sin(beat)*0.046
            pose["body"].turn = V3(0.04,-0.232,0.26+0.028*sin(beat))
            pose["body"].shift = V3(-0.022,0.035+reach*0.5,0)
            pose.arm(-1,middle: V3(-0.79,0.78,0.173),hand: V3(-0.94-reach,0.621,0.362),
                     turn: V3(0.1,-0.12,2.1),grip: 1,index: 0)
            pose.arm(1,middle: V3(0.827,0.564,0.09),hand: V3(0.824,0.526,0.319),
                     turn: V3(0.7,0.15,-0.54),grip: 1)
            pose["indexL"].size.y = 1.5
            pose["handL"].size = V3(repeating: 1.16)
            pose["footR"].turn.z = 0.02
            pose.accent.x = -1
        case .oops:
            pose["body"].turn = V3(-0.048,0.263,0.098+0.019*sin(beat))
            pose["body"].shift.y = 0.018
            pose.arm(1,middle: V3(0.779,0.568,0.227),hand: V3(0.548,0.83,0.55),
                     turn: V3(0.28,0.88,0.53),grip: 1)
            pose.expression.z = 0
            pose.expression.w = 0.77
            pose.worry(0.72)
            pose.show("oops",1-0.16*sin(beat))
            pose["oops"].shift = V3(0,0.037*cos(beat),0.051)
        case .wait:
            pose.waiting(t,beat)
        case .gauge:
            pose.waiting(t,beat) // The gauge load is still pending.
        case .rain,.snow,.heat:
            pose.weather(clip,at: t,beat: beat)
        case .cheer,.landing:
            pose.celebrate(t,landing: clip == .landing,still: still)
        case .dance,.shuffle:
            pose.dance(t,shuffle: clip == .shuffle)
        }
        return pose
    }

    mutating func worry(_ angle: Float, weight: Float = 1) {
        for (d,name) in [(Float(-1),"browL"),(1,"browR")] {
            self[name].turn.z = -d*angle
            self[name].shift = V3(-d*0.034,0.009,0.047)*weight
            self[name].size = V3(repeating: 1)-V3(0.14,0.23,0.11)*weight
        }
    }

    mutating func waiting(_ t: Float, _ a: Float) {
        self["body"].shift = V3(-0.025,-0.308+0.014*sin(a),0)
        self["body"].turn = V3(-0.163,0.274,0.21+0.026*cos(a))
        self["thighL"].turn.x = -0.84
        self["thighR"].turn.x = -0.93+0.135*sin(2*a)
        self["thighL"].shift = V3(0.074,-0.163,0.151)
        self["thighR"].shift = V3(0.063,-0.188,0.181)
        self["footL"].turn = V3(0.24,-0.21,0.14)
        self["footR"].turn = V3(-0.282,0.52,0.095*sin(2*a-0.48))
        arm(-1,middle: V3(-0.403,0.534,0.486),hand: V3(-0.438,0.754,0.559),
            turn: V3(-0.1,-1.18,-0.66),grip: 1)
        arm(1,middle: V3(0.44,0.507,0.465),hand: V3(-0.024,0.45,0.533),
            turn: V3(-0.48,0.085,2.36),grip: 1)
        expression.z = 0.86
        expression.w = 0.51
        accent.x = 0.76
        accent.y = 1
    }

}

extension CastPose {
    mutating func weather(_ id: CastClip, at t: Float, beat: Float) {
        let pulse = sin(beat*2)
        self["body"].turn = V3(-0.04,0.153,0.123+0.025*sin(beat))
        self["body"].shift.y = 0.012+0.018*pulse
        self["footR"].turn.z = 0.06
        switch id {
        case .rain:
            detail.w = 1
            show("pool",1+0.024*pulse)
            show("wet")
            expression.y = 1-expression.x
            arm(1,middle: V3(0.815,0.672,0.03),hand: V3(0.94,0.88+0.065*pulse,0.184),
                turn: V3(0.43,0.9,-0.61),grip: 1)
            self["band"].shift.y -= 0.04
            for (i,name) in ["rain0","rain1","rain2"].enumerated() {
                let progress = (t*1.85+Float(i)/3+0.12).truncatingRemainder(dividingBy: 1)
                show(name,ramp(0,0.12,progress)*(1-ramp(0.83,1,progress)))
                self[name].shift = V3(0.12-0.33*progress,-1.73*progress,0.35)
            }
        case .snow:
            detail.z = 1
            for id in ["powder","drift","mound","catchL","catchR"] { show(id) }
            for (d,name) in [(Float(-1),"flake0"),(Float(1),"flake1")] {
                let x = (0.56*t+(d<0 ? 0.24 : 0.54)).truncatingRemainder(dividingBy: 1)
                show(name,ramp(0,0.15,x)*(1-ramp(0.73,1,x)))
                self[name].shift = V3(0.09*sin(1.7*beat)*d,0.31-0.865*x,0.15)
                self[name].turn.z = d*0.057*sin(beat)
                arm(d,middle: V3(0.768*d,0.666,0.175),hand: V3(0.839*d,0.924+d*0.045*pulse,0.38),
                    turn: V3(-1.287,-0.02*d,0.128*d),grip: 0.22)
            }
            self["catchL"].shift.x = 0.05
            self["catchR"].shift.x = -0.05
            self["powder"].shift.y = 0.012*sin(2*beat-0.74)
        case .heat:
            detail.y = 1
            for id in ["sun","sweat","fan","tongue"] { show(id) }
            self["sun"].turn.z = beat*0.092
            self["sweat"].shift.y = 0.013*cos(beat)
            self["tongue"].turn.z = -0.14*sin(beat*2)
            self["body"].size = V3(1.044,0.909-0.015*pulse,1.021)
            self["body"].shift.y = -0.062+0.012*pulse
            worry(0.63)
            expression.z = 0.54
            expression.w = 0.64
            let fan = sin(beat*5)
            arm(1,middle: V3(0.81,0.566,0.16),hand: V3(0.866+0.034*fan,0.825,0.508),
                turn: V3(0.22+0.37*fan,-0.18,-0.48+0.21*fan),grip: 1)
            self["fan"].turn.x = 0.15*sin(beat*5-0.39)
            self["fan"].shift.y = 0.024
        default: break
        }
    }

    mutating func celebrate(_ t: Float, landing: Bool, still: Bool) {
        let delay: Float = landing ? 0.15 : 0
        let u = clamp((t-delay)/0.5)
        let crouch = ramp(0,0.16,u)*(1-ramp(0.16,0.31,u))
        let s = clamp((u-0.15)/0.71)
        let height = still ? Float(0) : 4*s*(1-s)
        let land = ramp(0.757,0.865,u)*(1-ramp(0.865,1,u))
        let scale = landing ? 0.9+0.10*ramp(0,0.68,u) : 1
        let compression = 0.136*crouch+0.111*land-0.063*height
        self["base"].size = scale*V3(1+compression*0.58,1-compression,1)
        self["base"].shift.y = height*0.32
        self["body"].turn = V3(-0.045,0.195,0.135+height*0.055)
        self["band"].shift.y = 0.044*sin(.pi*(u-0.5)*3)*sin(.pi*u)
        self["thighL"].turn.z = -0.22-0.135*height
        self["thighR"].turn.z = 0.103
        self["footL"].turn.z = -0.072*height
        self["footR"].turn.z = -0.315*height
        shadow = 1-0.59*height
        expression = V4(1,0,1,1)
        for d: Float in [-1,1] {
            arm(d,middle: V3(0.788*d,0.96,0.193),hand: V3(0.98*d,1.217+height*0.099,0.247),
                turn: V3(0.77,0.22*d,-0.49*d),grip: 1)
        }
        if !still {
            let paper = clamp((t-delay-0.02)/0.7)
            confetti(paper)
        }
    }

    mutating func confetti(_ t: Float) {
        let k = ramp(0,0.19,t)*(1-ramp(0.77,1,t))
        for i in 0...5 {
            let name = "paper"+String(i)
            let angle = Float(i)*Float.pi/3+0.264
            show(name,k)
            self[name].turn = V3(0.63*sin(4*t+angle),0.54*sin(5*t+angle),3*t+angle)
            self[name].shift = V3(cos(angle)*0.25*(2*t-1),0.93*t-1.48*t*t,0.08)
        }
    }

    mutating func dance(_ t: Float, shuffle: Bool) {
        let a = t*Float.pi*(shuffle ? 2.22 : 2)
        let sway = sin(a)
        let lift = 0.5-0.5*cos(a*2)
        let side: Float = shuffle ? 0.196 : 0.13
        let hop: Float = shuffle ? 0.045 : 0.11
        let squash = 0.096*cos(2*a+0.27)
        self["body"].size = V3(1+0.55*squash,1-squash,1)
        self["body"].shift = V3(side*sway,hop*lift+0.018,0)
        self["body"].turn = V3(-0.08+0.047*cos(2*a),0.13+0.39*sin(a-0.48),
                               (shuffle ? -0.29 : 0.21)*sin(a-0.2))
        self["band"].shift.y = 0.033*sin(2*a-0.67)
        self["band"].turn.z = 0.063*sin(a-0.87)
        for (d,name) in [(Float(-1),"L"),(Float(1),"R")] {
            let step = max(0,d*sway)
            let reach = d*sin(a-0.22)
            let thigh = "thigh"+name, foot = "foot"+name
            self[thigh].shift = V3(side*sway*0.77,step*step*0.117,0.18*step)
            self[thigh].turn.x = -0.47*step
            self[thigh].turn.z = d*(shuffle ? 0.53 : 0.39)*step
            self[foot].turn = V3(-0.245*step,0.23*d,0.16*d*step)
            if shuffle {
                let center = 0.72+0.22*reach
                arm(d,middle: V3(0.797*d,0.745-0.11*reach,0.202),
                    hand: V3(center*d,0.81-0.285*reach,0.564),
                    turn: V3(0.52,-d*0.28,0.75*reach),grip: 1)
            } else {
                let wave = 0.5+0.5*reach
                arm(d,middle: V3(0.827*d,0.672+0.375*wave,0.093),
                    hand: V3(d*(0.875+0.13*cos(a)),0.62+0.735*wave,0.288),
                    turn: V3(-0.23,-d*0.3,-d*0.42+0.4*sin(a-0.68)),grip: 0.67-0.6*wave)
            }
        }
        expression.y = max(0,1-expression.x)*pow(max(0,sin(a*0.5)),20)
        if t<0.85 { confetti(t/0.85) }
    }
}
