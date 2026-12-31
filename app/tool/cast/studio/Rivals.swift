// A pair is rendered in one origin with one playhead. Both sides have
// independent keys, so either can lead or win without mirroring a skin.
import Foundation
import simd

struct Rivals {
    enum Beat: String, CaseIterable {
        case stare, flex, slump, shake

        var timing: (duration:Float,hit:Float,still:Float) {
            switch self {
            case .stare: return (1.2,0.41,0.535)
            case .flex,.slump: return (1.65,0.55,0.615)
            case .shake: return (1.5,0.48,0.715)
            }
        }
    }

    let actor: Portraits
    let left: Bool
    let d: Float   // inward
    let support: V3
    let turn: V3
    static let gripSize: Float = 1.21
    static let approach: Float = 0.36
    static let space: Float = 1.451
    typealias B = CastBeat

    init(_ who: String, _ mesh: CastMesh, left: Bool) {
        actor = Portraits(who,mesh.joints)
        self.left = left
        let inward: Float = left ? 1 : -1
        let hand = left && who != "drop" ? 1 : 0
        d = inward
        let settings = V3(0.083,-0.368*inward,-0.957*inward)
        turn = settings
        let index = mesh.joints.firstIndex { $0.name == "mitt"+String(hand) }!
        let at = mesh.joints[index].pivot
        let yaw = simd_quatf(angle:Self.approach*inward,axis:V3(0,1,0))
        let orientation = yaw*CastTransform(turn:settings).rotation
        // Use the outermost mitten vertex along the support plane x=0.
        // Its y and z solve the remaining two alignment axes too.
        support = mesh.vertices.withUnsafeBytes { (bytes:UnsafeRawBufferPointer) -> V3 in
            var result = V3(-100*inward,0,0)
            for i in stride(from:0,to:bytes.count,by:CastMesh.stride) where Int(bytes[i+32]) == index {
                let v = bytes.loadUnaligned(fromByteOffset:i,as:V4.self)
                precondition(bytes[i+36] == 255)
                let p = orientation.act((V3(v.x,v.y,v.z)-at)*(4*Self.gripSize))
                if inward*p.x > inward*result.x { result = p }
            }
            precondition(inward*result.x > 0.1)
            return result
        }
    }

    var takes: [TakeSource] {
        Beat.allCases.map { beat in
            let a = beat.timing
            let name = (left ? "duel" : "rival")+beat.rawValue.capitalized+actor.actor.capitalized
            // Keep both edges of the grip exact on the two independent
            // tracks. A pinned key does not emit a second contact event.
            let grip = beat == .shake ? [288,619] : []
            return TakeSource(name,actor.actor+"Avatar",a.duration,a.still,left ? [a.hit] : [],
                              fitSegments:true,pins:grip) { t in
                switch beat {
                case .stare: return stare(t)
                case .flex,.slump: return result(t,win:(beat == .flex) == left)
                case .shake: return shake(t)
                }
            }
        }
    }

    func pose(_ y: Float, _ x: Float, _ up: Float, _ angle: Float) -> CastPose {
        var p = CastPose()
        p["base"].shift = V3(d*(x-Self.space),up,0)
        p["base"].turn.y = d*angle
        p["base"].size = B.volume(y)
        // Only one subject receives a native floor shadow per slot.
        p.shadow = 0
        return p
    }

    func trailing(_ p: inout CastPose, _ lean: Float, _ swing: Float) {
        actor.follow(&p,lean,d*swing)
        if actor.actor == "drop" && left {
            // Hold the curved shaft in the outside hand. The canopy
            // turns with its shaft. The free mitten can reach centre.
            let root = actor.pivot["umbrella"]!
            p["umbrella"].shift.x = -2*root.x-0.213
            p["umbrella"].shift.z = -0.245
            p["umbrella"].turn.y += .pi
        }
    }

    func glove(_ p: inout CastPose, _ i: Int, _ amount: Float, _ palm: V3,
               _ roll: Float, _ twist: Float, _ scale: Float, bend: Float = 0) {
        let outside: Float = i == 0 ? -1 : 1
        let small = actor.actor == "drop"
        if small && outside != d { return }
        let joint = small ? 0 : i
        actor.arm(&p,side:joint,weight:amount,to:palm,roll:roll,twist:twist,size:scale,
                  shoulderSide:outside)
        let elbow = "elbow"+String(joint)
        let sleeve = "sleeve"+String(joint)
        let ball = p[sleeve].shift
        let base = p[elbow].shift-ball
        // Pull the elbow into the body for an offer. For the flex,
        // shorten the wrist arc and round out the upper sleeve.
        let fold = max(bend,0)
        let width = 1+0.151*amount+0.396*fold
        p[elbow].shift = ball+base*max(0.076,1+min(bend,0))
        p[elbow].shift += V3(outside*0.176,-0.093,-0.053)*fold*amount
        for bone in [sleeve,elbow] {
            p[bone].size *= V3(width,1,width)
        }
    }

    func stare(_ t: Float) -> CastPose {
        let lag: Float = left ? 0 : 0.052
        let pull = B.hold(0.018+lag,0.165+lag,0.193+lag,0.368,t)
        let glare = B.hold(0.154+lag,0.409,0.763,1.162,t)
        let lunge = B.hold(0.228+lag,0.41,0.443,0.671,t)
        let twitch = B.ring(t-0.417,0.447,waves:1.272)
        let lift = B.hold(0.59+lag,0.704+lag,0.78+lag,1.106,t)
        let blink = B.hold(0.041+lag,0.091+lag,0.114+lag,0.182+lag,t)
        let answer = B.hold(0.678+lag,0.772+lag,0.812+lag,0.981+lag,t)
        let fists = B.hold(0.105+lag,0.361,0.789+lag,1.092+lag,t)
        let size = 1+0.079*pull-0.117*lunge-0.047*glare+0.081*twitch+0.042*lift
        let x = 0.079*glare+0.037*lunge-0.091*pull-0.052*twitch
        var p = pose(size,x,0,0.231+0.159*glare+0.071*lunge-0.144*pull)
        p["portrait"].turn = V3(0.096*glare-0.184*lift-0.146*pull+0.09*twitch,
                                 d*(0.209*glare+0.088*lunge-0.085*lift),
                                 d*(0.115*pull-0.141*glare-0.092*lunge+0.089*twitch+0.116*lift))
        p["portrait"].shift.x = d*(0.049*glare-0.042*pull)
        actor.face(&p,.smug,glare,blink:blink,wink:left ? 0 : answer,look:d*glare)
        for (i,s) in [Float(-1),1].enumerated() {
            let brow = (actor.pivot["brow"+String(i)] != nil ? "brow" : "arch")+String(i)
            if actor.pivot[brow] != nil {
                p[brow].turn.z += 0.269*s*glare
                p[brow].shift.y -= 0.029*glare
            }
            let near = d == s
            let extra = near && left ? answer : 0
            let palm = V3(s*(0.637+0.069*lift-0.041*extra),0.37+(near ? 0.096 : 0.137)*glare+0.123*extra,
                          0.509+0.143*glare+0.067*extra)
            glove(&p,i,fists,palm,s*(-0.503+0.21*extra),-s*0.182,1.055,bend:0.105*glare)
        }
        trailing(&p,-pull+twitch,lunge+0.351*twitch)
        p.studio = -d*0.536*glare
        p.light = 0.465*lunge
        return p
    }

    func result(_ t: Float, win: Bool) -> CastPose {
        let expect = B.hold(0.005,0.149,0.221,0.39,t)
        let load = B.hold(0.097,0.242,0.264,0.413,t)
        let change = B.hold(0.27,0.55,1.149,1.586,t)
        let punch = B.hold(0.381,0.55,0.583,0.781,t)
        let spring = B.ring(t-0.571,0.537,waves:1.372)
        let second = B.hold(0.793,0.917,0.986,1.178,t)
        let settle = B.ring(t-1.297,0.353,waves:1.373)
        var p: CastPose
        if win {
            let leap = Toys.hop(t,0.262,0.397,0.55)
            let open = B.hold(0.162,0.336,0.39,0.551,t)
            let flex = B.hold(0.326,0.55,0.784,1.316,t)
            let y = 1-0.143*load+0.157*open-0.156*punch+0.124*spring+0.069*second-0.051*settle
            p = pose(y,0.076*expect+0.041*leap-0.156*change,0.302*leap,0.231-0.35*change+0.127*expect)
            p["portrait"].turn = V3(0.169*load-0.068*leap-0.193*change+0.151*punch-0.057*second,
                                     d*(0.118*expect+0.226*second),d*(0.134*open-0.169*punch+0.095*spring))
            actor.face(&p,.smug,change,blink:load,wink:second,look:d*(expect+second))
            for (i,s) in [Float(-1),1].enumerated() {
                let delay: Float = s == d ? 0.062 : 0
                let reveal = B.hold(0.096+delay,0.265+delay,1.2+delay,1.465+delay,t)
                let pump = s == d ? second : 0.47*second
                let hand = V3(s*(0.682+0.268*change+0.146*open-0.068*pump),
                              0.414+0.844*change+0.388*open-0.054*punch+0.092*pump+0.039*spring,
                              0.417+0.132*change+0.072*flex)
                glove(&p,i,reveal,hand,s*(-0.219*open+0.732*flex+0.232*pump),
                      -s*0.32,1.205,bend:0.888*change+0.106*pump)
            }
            trailing(&p,load+spring,-leap+0.667*punch-settle)
            p.light = 0.741*punch+0.16*second
        } else {
            // A delayed nod at the winner turns the sad hold into a
            // sportsmanlike recovery before the neutral seam.
            let shock = B.hold(0.153,0.345,0.367,0.518,t)
            let nod = B.hold(1.116,1.247,1.279,1.443,t)
            let tear = B.hold(0.598,0.848,1.052,1.329,t)
            let y = 1+0.097*shock-0.189*change-0.075*punch+0.087*spring-0.066*nod+0.049*settle
            p = pose(y,-0.044*change-0.076*shock,0,0.231+0.246*shock-0.137*change+0.227*nod)
            p["portrait"].shift = V3(-d*0.042*change,0.023*shock-0.041*change,0)
            p["portrait"].turn = V3(-0.224*shock+0.183*change+0.063*punch+0.135*nod,
                                     d*(0.154*shock+0.088*second+0.287*nod),
                                     -d*(0.083*shock+0.147*change-0.067*spring-0.114*nod))
            actor.face(&p,.sad,change,blink:max(punch,nod),look:d*(shock+second+nod),bead:tear)
            for (i,s) in [Float(-1),1].enumerated() {
                let arms = B.hold(0.09,0.312,1.212,1.485,t)
                let hand = V3(s*(0.798+0.083*shock+0.038*spring),0.365+0.543*shock-0.109*change,
                              0.414+0.038*change)
                glove(&p,i,arms,hand,-s*(0.869+0.584*change),s*0.239,1.053)
            }
            trailing(&p,shock-spring+nod,-shock+0.627*spring)
            p.light = 0.063*punch
        }
        p.studio = d*(0.361*expect-0.981*change-0.081*settle)
        return p
    }

    func shake(_ t: Float) -> CastPose {
        let load = B.hold(0.012,0.144,0.18,0.357,t)
        let step = B.hold(0.153,0.409,1.038,1.391,t)
        let arrive = B.hold(0.238,0.48,0.518,0.689,t)
        let bend = B.hold(0.304,0.534,0.554,0.716,t)
        let first = B.hold(0.489,0.634,0.649,0.782,t)
        let second = B.hold(0.761,0.877,0.889,1.04,t)
        let shake = 0.237*first+0.16*second
        let pump = B.ring(t-0.48,0.568,waves:1.956)
        let release = B.ring(t-1.035,0.465,waves:1.236)
        let smile = B.hold(0.254,0.473,1.185,1.439,t)
        let y = 1-0.081*load+0.063*release
        var p = pose(y,0.218*step,0,0.231+(Self.approach-0.231)*step)
        let nod = B.hold(0.792,0.99,1.019,1.194,t)
        p["portrait"].turn = V3(0.114*load+0.182*bend-0.103*first+0.21*nod-0.121*release,
                                 d*(0.172*step-0.239*second-0.104*nod),
                                 d*(0.046*load-0.111*bend+0.052*pump+0.121*release))
        p["portrait"].shift = V3(0,-0.043*bend+0.074*shake-0.036*nod,0)
        let blink = left ? nod : bend
        actor.face(&p,.happy,smile,blink:blink,look:d*step)
        let progress = B.hold(left ? 0.121 : 0.191,left ? 0.31 : 0.362,1.101,1.364,t)
        let reach = B.hold(left ? 0.187 : 0.269,0.48,1.032,1.22,t)
        let target = V3(0,0.524+shake,0.781)
        let local = p["base"].matrix(at:.zero).inverse.point(target-support)
        let waiting = V3(d*0.642,0.497+0.107*step,0.533)
        let center = waiting+(local-waiting)*reach
        glove(&p,left ? 1 : 0,progress,center,turn.z,turn.y,Self.gripSize,bend:-0.809*reach)
        if actor.actor != "drop" {
            let back = B.hold(0.117,0.331,1.126,1.378,t)
            let lift = B.hold(0.442,0.641,0.803,1.089,t)
            let spot = V3(-d*(0.921+0.105*lift),0.345+0.263*lift,0.278+0.036*lift)
            glove(&p,left ? 0 : 1,back,spot,d*(0.514-0.071*lift),0.26*d,1.036)
        }
        trailing(&p,pump-0.44*release,arrive-nod+0.33*release)
        p.light = 0.513*arrive
        p.studio = 0.731*d*step
        return p
    }
}
