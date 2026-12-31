import Foundation
import simd

struct Signature {
    typealias B = CastBeat
    let city: String
    let floor: ToyFloor
    let idleTime, quiet, scoreTime, hit: Float

    // Length and selected sample of each ambient loop, then the length
    // and single feedback mark of the bigger performance. Units are seconds.
    static let list: [(String,Float,Float,Float,Float)] = [
        ("Buffalo",2.4,0.81,1.10,0.32),
        ("Seattle",2.5,1.02,1.00,0.43),
        ("Phoenix",2.2,0.89,0.90,0.28),
        ("SanAntonio",2.0,0.66,0.90,0.43),
        ("Miami",2.6,1.01,1.10,0.35),
        ("Denver",2.4,0.91,1.05,0.39),
        ("Chicago",2.0,0.83,0.85,0.26),
        ("NewOrleans",2.1,0.74,0.95,0.29),
        ("Portland",2.5,1.15,1.00,0.37),
        ("Orlando",2.1,0.86,0.90,0.38),
        ("Cleveland",2.2,0.78,0.90,0.24),
        ("Reno",2.0,0.80,1.10,0.41),
        ("KansasCity",2.3,0.87,0.90,0.32),
        ("SiouxFalls",2.0,0.73,0.95,0.35),
        ("Bangor",2.2,0.88,1.00,0.42),
        ("LosAngeles",2.4,1.18,1.00,0.36),
        ("Cheyenne",2.3,0.88,1.10,0.57),
        // Two examples from the wider pool, outside the two sample teams.
        ("Boston",2.15,0.82,0.90,0.31),
        ("Houston",2.1,0.88,1.10,0.39),
    ]

    static func takes() throws -> [TakeSource] {
        var takes = [TakeSource]()
        for (name,length,quiet,seconds,hit) in list {
            let rig = "city"+name
            let act = Signature(city:name,floor:ToyFloor(try Bake.mesh(rig)),
                                idleTime:length,quiet:quiet,scoreTime:seconds,hit:hit)
            takes.append(TakeSource("idle"+name,rig,length,quiet,[],loop:true,sample:act.idle))
            takes.append(TakeSource("scored"+name,rig,seconds,hit,[hit],sample:act.score))
            if name == "Buffalo" {
                takes.append(TakeSource("bisonFlurry","snowPuff",seconds,hit,[],sample:act.flurry))
            }
        }
        return takes
    }

    func idle(_ time: Float) -> CastPose {
        let u = time/idleTime
        let a = B.tau*u
        let ease = 0.5-0.5*cos(a)
        let sway = sin(a)*ease
        func hold(_ i: Float, _ j: Float, _ k: Float, _ l: Float) -> Float {
            B.hold(i,j,k,l,u)
        }
        func pulse(_ delay: Float, _ width: Float) -> Float {
            hold(delay,delay+0.42*width,delay+0.48*width,delay+width)
        }
        var p = CastPose(), foot = V3(0,0.94,0)
        var lift: Float = 0
        var y: Float = 1
        switch city {
        case "Buffalo":
            let scent = hold(0.09,0.331,0.44,0.693)
            let huff = pulse(0.411,0.17)+0.64*pulse(0.588,0.171)
            y += 0.032*scent-0.019*huff
            p["base"].turn.y = -0.188*ease
            p["nod"].turn = V3(0.025*huff,-0.229*scent,-0.304*scent+0.181*huff)
            p["nod"].size = V3(repeating:1+0.05*scent)
            p["tail"].turn = V3(0.74*sway,0,0.619*pulse(0.57,0.25))
        case "Seattle":
            let scan = hold(0.067,0.408,0.49,0.861)
            let turn = 1.42*scan-0.243*pulse(0.651,0.314)
            p["lookout"].turn = V3(-0.085*scan,turn,0.098*sway)
            p["lookout"].shift.y = 0.046*scan
            p["base"].turn.z = -0.06*sway
            foot.y = 0
        case "Phoenix":
            let wake = hold(0.078,0.405,0.56,0.887)
            p["bloom"].size = V3(repeating:1+0.245*wake)
            p["bloom"].turn.z = -0.754*wake+0.332*sway
            p["base"].turn.z = 0.065*wake-0.054*sway
            y += 0.041*wake
            foot.y = 0
        case "SanAntonio":
            let tap = pulse(0.114,0.457)+0.62*pulse(0.557,0.261)
            foot = V3(0.554,0,0)
            p["base"].turn.z = -0.223*tap
            p["badge"].turn.z = 0.32*pulse(0.31,0.332)-0.189*pulse(0.57,0.341)
            y -= 0.034*pulse(0.512,0.147)
        case "Miami":
            let gust = sin(a-0.62)*ease
            p["base"].turn.z = -0.179*sway
            p["crown"].turn = V3(0.14*ease,0.31*gust,-0.337*gust)
            foot.y = 0
        case "Denver":
            let dawn = hold(0.093,0.39,0.51,0.913)
            y += 0.057*dawn
            p["base"].turn = V3(-0.061*dawn,0.37*sway,-0.021*dawn)
            p.light = 0.236*dawn
            foot.y = 0
        case "Chicago":
            let signal = pulse(0.09,0.34)+0.8*pulse(0.51,0.35)
            p["tip0"].turn.z = 0.43*signal
            p["tip1"].turn.z = -0.437*(pulse(0.243,0.372)+pulse(0.651,0.308))
            p["base"].turn = V3(0,0.152*sway,0.056*sin(2*a)*ease)
            foot.y = 0
        case "NewOrleans":
            for k in 0...2 {
                let delay = 0.06+Float(k)*0.108
                p["key"+String(k)].shift.y = -0.152*pulse(delay,0.294)-0.089*pulse(0.678,0.192)
            }
            p["base"].turn = V3(-0.038*ease,-0.233*ease,0.134*sway)
            lift = 0.078*ease
        case "Portland":
            let nod = hold(0.119,0.469,0.509,0.88)
            p["bloom"].turn = V3(0.234*nod,-0.28*sway,-0.17*sway)
            p["bloom"].size = V3(repeating:1+0.068*nod)
            p["base"].turn.z = 0.104*sway
            foot.y = 0
        case "Orlando":
            let rock = sin(a+0.227)*ease
            p["base"].turn.z = -0.324*rock
            p["base"].shift.x = 0.236*rock
            p["sprig"].turn.z = 0.286*sin(a-0.82)*ease
            foot.y = 0.738
        case "Cleveland":
            let pluck = pulse(0.128,0.293)+pulse(0.405,0.224)+0.64*pulse(0.604,0.2)
            p["base"].turn.z = 0.198*sway
            p["base"].turn.y = 0.115*sin(a-0.42)*ease
            p["strum"].turn.z = -0.631*pluck
            foot = V3(-0.331,0.382,0)
        case "Reno":
            let teeter = hold(0.068,0.399,0.573,0.902)
            p["base"].turn = V3(-0.171*teeter,0.187*sway,0.242*teeter-0.064*sway)
            foot = V3(-0.252,0.18,0)
        case "KansasCity":
            let spurt = pulse(0.131,0.61)
            p["jet"].size = V3(1-0.151*spurt,1+0.287*spurt+0.086*sin(3*a)*ease,1)
            p["jet"].turn.y = 0.288*sway
            p["base"].turn.y = -0.149*sway
        case "SiouxFalls":
            let boil = pulse(0.094,0.56)+0.364*pulse(0.65,0.22)
            p["foam"].size = V3(1+0.07*sway,1+0.403*boil,1)
            p["foam"].turn.z = -0.086*sin(2*a)*ease
            p["foam"].shift.x = 0.114*sway
            p["base"].turn.y = 0.224*sway
        case "Bangor":
            let balance = hold(0.065,0.399,0.487,0.83)
            foot = V3(0.821,0.06,0)
            p["base"].turn = V3(0,-0.142*ease,-0.235*balance+0.041*pulse(0.633,0.36))
        case "LosAngeles":
            let feed = B.ease(0.048,0.569,u)+B.ease(0.593,0.939,u)
            p["reel0"].turn.z = -B.tau*feed
            p["reel1"].turn.z = -B.tau*(B.ease(0.084,0.613,u)+B.ease(0.62,0.991,u))
            p["base"].turn.y = -0.309*ease
            p["base"].turn.z = -0.085*sway
        case "Cheyenne":
            let paw = pulse(0.134,0.548)+0.57*pulse(0.655,0.284)
            p["swing"].turn.z = -0.196*paw
            p["nod"].turn.z = 0.241*pulse(0.229,0.467)-0.089*sway
            p["tail"].turn = V3(0.394*ease,-0.33*sway,0.418*sin(2*a-0.2)*ease)
            p["base"].turn.y = 0.217*sway
            foot.y = 0.182
        case "Boston":
            p["claw0"].turn.z = -0.388*pulse(0.102,0.46)
            p["claw1"].turn.z = 0.388*pulse(0.427,0.453)
            p["base"].turn.z = 0.137*sway
            p["base"].shift.x = -0.109*sway
        case "Houston":
            p["jet"].size.y = 1+0.232*ease+0.132*sin(6*a)*ease
            p["base"].turn.z = 0.127*sway
            p["base"].shift.x = 0.055*ease
            lift = 0.088*ease
        default: preconditionFailure(city)
        }
        p["base"].size = B.volume(y)
        p.studio = 0.883*sway
        p.shadowWidth = 1-0.65*lift
        p.shadow = 1-lift
        return floor.plant(p,over:foot,lift:lift)
    }

    // The actor carries only one impact. Two jets leave the nostrils and
    // four clumps depart along the back. The companion never sends feedback.
    func flurry(_ t: Float) -> CastPose {
        var p = CastPose()
        p.shadow = 0
        let shake = score(hit).matrices(floor.bones)
        let head = shake[floor.bones.firstIndex { $0.name == "nod" }!]
        for i in 0..<6 {
            let f = Float(i), a = f*Float.pi/3+0.273
            let bone = "puff"+String(i)
            let pivot = V3(0.784*sin(a),0.126,0.546*cos(a))
            let snort = i < 2
            let age = t-hit+(snort ? 0.045 : 0.064-0.016*(f-2))
            let u = clamp(age/(snort ? 0.31 : 0.431+0.021*(f-2)))
            let trail = u*(2-u)
            let start: V3, travel: V3
            if snort {
                let q = i == 0 ? V3(-0.97,0.954,0.168) : V3(-0.88,0.954,0.429)
                start = head.point(q)
                travel = V3(-0.452-0.076*f,-0.249+0.254*u,0.18+0.381*f)
            } else {
                let j = f-2
                start = shake[0].point(V3(-0.371+0.321*j,1.674-0.074*j,0.071+0.15*sin(f)))
                travel = V3(-0.442+0.449*j,-0.639,0.43*cos(2.06*f))
            }
            var q = start+travel*trail
            if !snort { q.y += (0.538+0.096*sin(1.69*f))*4*u*(1-u) }
            let grow = B.ease(0,0.14,u)*(1-B.ease(0.39,1,u))
            p[bone].size = V3(repeating:(snort ? 0.588+0.37*u : 0.67)*grow)
            p[bone].shift = q-pivot
            p[bone].turn.z = (i%2 == 0 ? -1 : 1)*(0.25+1.82*u)
        }
        return p
    }
}
