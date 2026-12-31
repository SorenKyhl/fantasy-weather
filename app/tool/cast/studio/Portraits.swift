// Local-space performances for all eight portraits. Each file is baked
// against its own skeleton, including the sun's glasses and Rain's umbrella.
import Foundation
import simd

struct Portraits {
    enum Feeling: String, CaseIterable {
        case happy, smug, worried, shocked, sad
        var time: Float {
            switch self {
            case .happy: return 0.65
            case .smug: return 0.75
            case .worried: return 0.85
            case .shocked: return 0.6
            case .sad: return 0.95
            }
        }
    }
    static let models = ["bear","bolt","cactus","drop","penguin","snowman","sun","yeti"]
    let actor: String
    let pivot: [String:V3]
    let lead: Float
    let shoulder: Float
    typealias B = CastBeat
    init(_ character: String, _ bones: [CastMesh.Joint]) {
        actor = character
        pivot = Dictionary(uniqueKeysWithValues: bones.map { ($0.name,$0.pivot) })
        lead = ["drop","bolt","snowman"].contains(character) ? -1 : 1
        switch character {
        case "drop": shoulder = 0.472
        case "sun": shoulder = 0.492
        case "yeti","penguin": shoulder = 0.712
        case "cactus": shoulder = 0.536
        default: shoulder = 0.618
        }
    }

    var takes: [TakeSource] {
        let rig = actor+"Avatar"
        let suffix = actor.capitalized
        var list = [
            TakeSource("picked"+suffix,rig,0.5,0.18,[0.32],sample: picked),
            TakeSource("arrive"+suffix,rig,0.45,0.2,[0.2],sample: arrive),
        ]
        for mood in Feeling.allCases {
            list.append(TakeSource(mood.rawValue+suffix,rig,mood.time,mood.time,[]) { expression($0,mood) })
        }
        list.append(TakeSource("taunt"+suffix,rig,1.1,0.515,[0.365],sample: taunt))
        list.append(TakeSource("cheer"+suffix,rig,0.95,0.34,[0.6],sample: cheer))
        return list
    }

    // A tucked insert scales out of its own recess. The surrounding
    // opaque shell keeps the default portrait unchanged in a legacy pose.
    func insert(_ p: inout CastPose, _ name: String, _ strength: Float,
                size: V3 = V3(repeating: 1), turn: Float = 0, shift: V3 = .zero) {
        guard pivot[name] != nil else { return }
        p[name].size = size*(4*strength)
        p[name].turn.z = turn
        p[name].shift = shift+V3(0,0,0.236)
    }

    func face(_ p: inout CastPose, _ mood: Feeling, _ w: Float,
              blink: Float = 0, wink: Float = 0, look: Float = 0, bead: Float = 0) {
        let joy = mood == .happy ? w : 0
        let smug = mood == .smug ? w : 0
        let worry = mood == .worried ? w : 0
        let gasp = mood == .shocked ? w : 0
        let sad = mood == .sad ? w : 0
        let duck = max(worry,sad)
        let swap = max(duck,gasp,smug,pivot["grin"] != nil ? joy : 0)
        let fold = B.ease(0.13,0.96,swap)
        p["mouth"].size = V3(1-0.42*fold,1-0.81*fold,1-0.52*fold)
        p["mouth"].shift.z = -0.218*fold*fold
        insert(&p,"grin",B.ease(0.152,1,joy))
        insert(&p,"gasp",B.ease(0.173,0.975,gasp))
        insert(&p,"pout",B.ease(0.193,1,duck),size: V3(1-0.21*worry,1-0.308*worry,1),
               turn: 0.168*worry)
        insert(&p,"smirk",B.ease(0.168,0.984,smug))
        insert(&p,"tear",bead,size: V3(1,1+0.12*bead,1),shift: V3(-0.016*bead,-0.061*bead,0.018*bead))
        if actor == "penguin" {
            p["bill"].turn.x = -0.127*joy+0.187*duck-0.326*gasp
            p["bill"].shift.y = 0.027*gasp+0.016*duck
            p["pout"].shift += V3(0,0.016*duck,0.045*duck)
            p["pout"].size.y *= 1+0.324*duck
            p["smirk"].shift.z += 0.043*smug
        }
        if actor == "sun" {
            let peek = max(gasp,duck)
            p["shades"].turn = V3(-0.345*peek,0,-0.164*smug+0.103*worry-0.054*joy)
            p["shades"].shift = V3(0,0.283*peek,0.041*peek+0.034*smug)
            for i in 0..<2 {
                insert(&p,"sunEye"+String(i),peek,size: V3(1+0.12*gasp,1+0.21*gasp-0.37*sad,1))
            }
        }
        for (i,d) in [Float(-1),1].enumerated() {
            let side = String(i)
            let squint = max(blink,d == lead ? wink : 0)
            let closed = squint
            let eye = (actor == "snowman" ? "coal" : "blink")+side
            if pivot[eye] != nil {
                let width = 1+0.143*gasp-0.071*smug
                let y = 1+0.162*gasp+0.123*worry-0.284*smug-0.268*sad
                p[eye].size = V3(width,y,1+0.172*gasp)*(1-B.ease(0.29,0.92,closed))
                p[eye].turn.z = d*(0.123*smug-0.213*duck)
                p[eye].shift = V3(0.012*look,0.011*gasp-0.019*sad,0.006*gasp+0.013*duck)
                let arc = B.ease(0.441,0.82,closed)
                insert(&p,"crescent"+side,arc,turn: 0.141*smug*d)
            }
            let lift = 0.033*joy+0.064*gasp+0.023*worry-0.024*sad-0.041*smug*d*lead
            let angle = d*(0.216*smug-0.56*duck-0.179*gasp)
            let key = "brow"+side
            if pivot[key] != nil {
                // Open Storm's naturally scowling brows for a smile.
                let soft = actor == "bolt" ? 0.406*max(joy,gasp,duck)+0.311*smug : 0
                p[key].shift = V3(0,lift+0.039*soft,0.012*w)
                p[key].turn.z = angle-d*soft
            } else if actor != "sun" {
                insert(&p,"arch"+side,max(smug,duck,gasp),turn: angle,shift: V3(0,lift,0))
            }
        }
    }

    func arm(_ p: inout CastPose, side: Int, weight: Float, to palm: V3, roll: Float,
             twist: Float = 0, size: Float = 1, shoulderSide: Float? = nil) {
        let s = String(side)
        let name = "mitt"+s
        guard let home = pivot[name] else { return }
        let d: Float = shoulderSide ?? (side == 0 ? -1 : 1)
        let root = V3(d*shoulder,0.201,actor == "sun" ? -0.15 : 0.082)
        // Both ends stay buried in the shoulder and cuff. The sleeve
        // stretches only along its own axis as the arm comes up.
        let turn = V3(0.083,twist,roll)
        let wrist = palm+CastTransform(turn: turn).rotation.act(V3(0,-0.089,0))
        let span = wrist-root
        let sleeve = "sleeve"+s
        let visible = B.ease(0,0.42,weight)
        p[sleeve].axis = simd_quatf(from: V3(0,1,0),to: normalize(span))
        p[sleeve].shift = root+0.5*weight*span-home
        p[sleeve].size = V3(visible,(length(span)*weight+0.143*visible)/0.676,visible)*4
        let bend = "elbow"+s
        if pivot[bend] != nil {
            p[bend] = p[sleeve]
            let sideReach = B.ease(0.1,0.726,abs(span.x))
            let wrap = B.ease(0.22,0.65,abs(span.z))
            let pole = V3(d*(0.096+0.173*wrap-0.042*sideReach),-0.061-0.099*sideReach,-0.064)
            p[bend].shift += weight*pole
        }
        p[name].shift = root+weight*(palm-root)-home+V3(-0.29*d,0,0)*(1-visible)
        p[name].turn = turn
        p[name].size = V3(repeating: 4*visible*size)
    }

    func follow(_ p: inout CastPose, _ wind: Float, _ wave: Float) {
        if pivot["crest"] != nil {
            p["crest"].turn = V3(0.324*wind,0,0.331*wave)
            p["crest"].shift.y = -0.044*wind
        }
        if actor == "drop" {
            p["umbrella"].turn = V3(-0.076*wind,0.12*wave,-0.14*wave-0.068*wind)
            p["umbrella"].shift.y = -0.051*wind
        }
    }

    func picked(_ t: Float) -> CastPose {
        var p = CastPose()
        let load = B.hold(0,0.043,0.055,0.107,t)
        let spin = B.ease(0.048,0.223,t)
        let air = Toys.hop(t,0.062,0.18,0.32)
        let open = B.hold(0.047,0.164,0.264,0.421,t)
        let press = B.hold(0.249,0.32,0.331,0.411,t)
        let flick = B.ring(t-0.318,0.182,waves: 1.02)
        let lag = -B.ring(t-0.089,0.232,waves: 1.16)+B.ring(t-0.312,0.188,waves: 1.28)
        let turn = lead*(Float.pi*(spin-1)-0.096*load+0.083*flick)
        p["base"].size = B.volume(1-0.149*load+0.15*air-0.209*press+0.103*flick)
        p["base"].shift.y = 0.417*air
        p["base"].turn.y = turn
        p["portrait"].turn = V3(0.143*load-0.079*air+0.108*press,0.168*lead*air,
                                 lead*(0.122*air+0.068*lag))
        p["portrait"].shift.y = 0.034*lag-0.047*press
        let grin = B.hold(0.069,0.161,0.293,0.489,t)
        face(&p,.happy,grin,blink: max(load,press))
        for (i,d) in [Float(-1),1].enumerated() {
            let high = air*(0.06*d*lead)
            arm(&p,side: i,weight: open,to: V3(d*(1.188+0.085*air),0.558+0.168*air+high,0.28),
                roll: -d*(0.817+0.34*air-0.28*lag),twist: d*0.226,size: 1.133)
        }
        follow(&p,lag,lead*(lag-0.42*open))
        if actor == "drop" {
            p["umbrella"].turn.z -= 0.253*open
            p["umbrella"].shift.x = 0.143*open
            p["umbrella"].shift.y += 0.047*open
        }
        p.shadow = 1-0.574*air
        p.shadowWidth = 1+0.178*press-0.214*air
        p.light = 0.534*B.hold(0.273,0.32,0.345,0.472,t)
        p.studio = 1.159*air+0.738*lag
        return p
    }

    func arrive(_ t: Float) -> CastPose {
        var p = CastPose()
        let load = B.hold(0,0.036,0.046,0.091,t)
        let rise = 1-powf(1-clamp((t-0.038)/0.162),2.32)
        let high = B.hold(0.041,0.2,0.211,0.361,t)
        let wave = B.hold(0.051,0.174,0.282,0.441,t)
        let wrist = sin(35.8*(t-0.174))*wave
        let echo = B.ring(t-0.199,0.251,waves: 1.43)
        let land = B.hold(0.294,0.349,0.357,0.422,t)
        let ring = B.ring(t-0.354,0.096,waves: 0.87)
        p["base"].shift.y = -1.432*(1-rise)-0.062*load+0.306*high
        p["base"].size = B.volume(1-0.116*load+0.089*high-0.106*land+0.067*ring)
        p["portrait"].turn = V3(0.183*(1-rise)-0.081*high,lead*(-0.121*high+0.133*echo),
                                 lead*(0.128*wave-0.044*wrist))
        face(&p,.happy,wave,blink: 1-B.ease(0.041,0.161,t))
        let hand = V3(lead*(1.125-0.086*wrist),1.131+0.063*echo,0.469)
        arm(&p,side: lead > 0 ? 1 : 0,weight: wave,to: hand,roll: lead*(-0.258+0.589*wrist),
            twist: -0.207*lead,size: 1.219)
        follow(&p,echo,lead*(echo+0.43*wrist))
        p.shadow = (1-0.359*high)*rise
        p.shadowWidth = 1-0.16*high+0.117*land
        p.studio = 0.81*high+0.61*echo
        p.light = 0.283*B.hold(0.135,0.2,0.227,0.346,t)
        return p
    }

    // Expressions land in a held pose, ready for a duel card. The short
    // taunt and cheer below return to the exact neutral bust instead.
    func expression(_ t: Float, _ mood: Feeling) -> CastPose {
        var p = CastPose()
        let start: Float = mood == .shocked ? 0.135 : mood.time*0.384
        let wind = B.hold(0,0.056,0.063,start,t)
        let reveal = B.ease(0.062,start,t)
        let spring = B.ring(t-start,mood.time-start,waves: mood == .worried ? 2.23 : 1.386)
        let w = reveal+0.219*spring
        let body = B.hold(0.053,start,start+0.01,mood.time*0.79,t)
        var height: Float = 1-0.092*wind+0.066*spring
        var neck = V3(0.127*wind,0,0)
        let drift = sin(42*t)*B.hold(0.119,0.302,0.512,mood.time,t)
        var blink = B.blink(t,at: 0.079,width: 0.124)
        var wink: Float = 0
        var glance: Float = 0
        var tear: Float = 0
        switch mood {
        case .happy:
            height += 0.084*body
            neck += V3(-0.102*w,0.127*w*lead,0.126*w*lead)
            blink = max(blink,reveal)
            p["portrait"].shift.y = 0.043*body
            p.light = 0.163*body
        case .smug:
            neck += V3(-0.146*w,-0.317*w*lead,0.183*w*lead)
            wink = B.ease(0.126,start+0.038,t)
            glance = 0.84*lead*reveal
            p["portrait"].shift.x = -0.048*w*lead
        case .worried:
            height -= 0.061*w
            neck += V3(0.097*w,-0.119*w*lead+0.082*drift,-0.126*w*lead+0.047*drift)
            glance = 0.83*lead*reveal-0.981*drift
            p["portrait"].shift.y = -0.034*w
            let up = B.ease(0.115,0.352,t)
            for (i,d) in [Float(-1),1].enumerated() {
                let x: Float = actor == "drop" ? 0.834 : actor == "yeti" ? 0.754 : 0.658
                let y: Float = actor == "drop" ? 0.478 : actor == "yeti" ? 0.759 : 0.674
                let z: Float = actor == "yeti" ? 0.78 : 0.648
                arm(&p,side: i,weight: up,to: V3(x*d,y+0.041*drift,z),
                    roll: 0.338*d+0.083*drift,twist: -0.329*d)
            }
        case .shocked:
            height += 0.147*body
            neck += V3(-0.138*w,0,0.047*lead*spring)
            p["portrait"].shift.y = 0.079*w
            p["portrait"].size = V3(repeating: 1+0.048*w)
            p.light = 0.322*body
            for (i,d) in [Float(-1),1].enumerated() {
                arm(&p,side: i,weight: B.ease(0.069,0.215,t),
                    to: V3(0.869*d,0.893+0.134*spring,0.395),roll: -0.501*d,twist: 0.46*d)
            }
        case .sad:
            height -= 0.104*w
            neck += V3(0.119*w,0.118*w*lead,-0.128*w*lead)
            p["portrait"].shift = V3(0.042*lead*w,-0.078*w,0)
            tear = B.ease(0.294,0.648,t)
        }
        p["base"].size = B.volume(height)
        if actor == "penguin" && (mood == .sad || mood == .worried) {
            p["portrait"].shift.y += 0.134*reveal
            neck.x -= 0.061*reveal
        }
        if actor == "drop" && mood == .smug {
            neck.y -= 0.349*reveal
        }
        p["portrait"].turn = neck
        face(&p,mood,reveal,blink: blink,wink: wink,look: glance,bead: tear)
        follow(&p,spring+wind,lead*spring)
        p.shadowWidth = 1+0.108*(1-height)
        p.studio = 0.719*reveal-0.61*spring
        return p
    }

    func taunt(_ t: Float) -> CastPose {
        var p = CastPose()
        let load = B.hold(0,0.078,0.093,0.23,t)
        let side = B.hold(0.081,0.287,0.752,1.073,t)
        let tease = B.hold(0.101,0.271,0.804,1.062,t)
        let fist = B.hold(0.135,0.343,0.716,0.982,t)
        let tilt = B.hold(0.25,0.365,0.389,0.576,t)
        let second = B.hold(0.526,0.635,0.654,0.876,t)
        let laugh = tilt+0.83*second
        let wave = B.ring(t-0.346,0.463,waves: 1.19)+B.ring(t-0.619,0.481,waves: 1.47)
        let wink = B.hold(0.231,0.358,0.575,0.735,t)
        p["base"].size = B.volume(1-0.088*load+0.051*side-0.131*laugh+0.075*wave)
        p["base"].turn.y = lead*(0.127*load-0.261*side)
        p["portrait"].turn = V3(-0.137*side+0.155*laugh,-lead*0.099*side,
                                  lead*(0.211*tease-0.136*laugh-0.102*wave))
        p["portrait"].shift.x = -lead*0.073*side
        face(&p,.smug,tease,blink: load,wink: wink,look: 0.92*side*lead)
        let hand = V3(lead*(0.924-0.148*laugh),0.733+0.183*laugh+0.068*wave,0.544)
        arm(&p,side: lead > 0 ? 1 : 0,weight: fist,to: hand,
            roll: lead*(-0.497+0.896*laugh),twist: -0.457*lead,size: 1.147)
        follow(&p,wave,lead*wave)
        p.shadowWidth = 1+0.172*laugh
        p.light = 0.312*tilt
        p.studio = -1.23*tease+0.31*laugh
        return p
    }

    func cheer(_ t: Float) -> CastPose {
        var p = CastPose()
        let load = B.hold(0,0.073,0.091,0.192,t)
        let leap = Toys.hop(t,0.126,0.336,0.6)
        let leadArm = B.hold(0.067,0.26,0.427,0.713,t)
        let otherArm = B.hold(0.14,0.332,0.492,0.767,t)
        let jump = B.hold(0.07,0.182,0.193,0.317,t)
        let press = B.hold(0.519,0.6,0.619,0.711,t)
        let rock = B.ring(t-0.6,0.35,waves: 1.264)
        let lag = -B.ring(t-0.137,0.461,waves: 1.15)+B.ring(t-0.581,0.369,waves: 1.51)
        let laugh = B.hold(0.083,0.208,0.727,0.95,t)
        p["base"].size = B.volume(1-0.158*load+0.127*jump+0.03*leap-0.211*press+0.144*rock)
        p["base"].shift.y = 0.524*leap
        p["base"].turn.y = lead*(0.234*load-0.21*leap+0.177*rock)
        p["portrait"].turn = V3(0.132*load-0.118*leap+0.117*press,0.107*lead*leap,
                                 lead*(-0.146*leap-0.088*rock))
        let blink = max(load,press,B.hold(0.203,0.313,0.353,0.474,t))
        face(&p,.happy,laugh,blink: blink)
        for (i,d) in [Float(-1),1].enumerated() {
            let w = d == lead ? leadArm : otherArm
            let top = V3(d*(1.078+0.036*lag),1.154+0.17*leap+0.084*lag+0.101*d*lead,0.233)
            arm(&p,side: i,weight: w,to: top,roll: d*(-0.393+0.238*lag),
                twist: -0.338*d,size: 1.153)
        }
        follow(&p,lag,lead*lag)
        p.shadow = 1-0.588*leap
        p.shadowWidth = 1+0.158*(load+press)-0.185*leap
        p.light = 0.374*B.hold(0.284,0.323,0.357,0.511,t)
        p.studio = 1.257*leap-0.729*rock
        return p
    }
}
