// A shared 600 Hz clock drives a moving character and a second CST1. A
// city keeps its native detail animation but yields the root to the cue.
import Foundation
import simd

enum BigWeather: String, CaseIterable {
    typealias B = CastBeat
    case snow = "Snow", rain = "Rain", heat = "Heat", cold = "Cold"

    // Original art stem, duration, contact, Reduce Motion. The quiet
    // picture favours open faces with the weather still in the shot.
    var layout: (prop:String,seconds:Float,hit:Float,still:Float) {
        switch self {
        case .snow: return ("snowDump",1.65,0.475,0.817)
        case .rain: return ("rainBurst",1.55,0.49,0.718)
        case .heat: return ("heatShimmer",1.8,0.46,0.707)
        case .cold: return ("coldSnap",1.75,0.475,0.718)
        }
    }

    static var takes: [TakeSource] {
        var takes = [TakeSource]()
        for motif in allCases {
            let a = motif.layout
            for hero in [false,true] {
                let who = hero ? "Hero" : "City"
                let key = "big"+motif.rawValue+who
                let prop = a.prop+who
                takes.append(TakeSource(key,hero ? "mascot" : "city",a.seconds,a.still,[a.hit]) {
                    hero ? motif.mascot($0) : motif.toy($0)
                })
                takes.append(TakeSource(prop,a.prop,a.seconds,a.still,[]) {
                    motif.companion($0,hero:hero)
                })
            }
        }
        return takes
    }

    func mascot(_ t: Float) -> CastPose {
        switch self {
        case .snow:
            var p = Cloud.firstFlake(t)
            // The new cap follows the upper tuft and springs free. Keep
            // the handfuls and the mound that explain where the snow went.
            p["powder"] = CastTransform(size:.zero)
            for f in ["flake0","flake1"] { p[f] = CastTransform(size:.zero) }
            let duck = B.hold(0.331,0.475,0.503,0.691,t)
            p["band"].shift.y -= 0.041*duck
            p["body"].turn.y += 0.171*B.ring(t-1.049,0.493,waves:2.81)
            p.light += 0.257*duck
            return p
        case .rain:
            return Self.drench(t)
        case .heat:
            var p = Cloud.fan(t)
            p["sun"] = CastTransform(size:.zero)
            let scorch = B.hold(0.24,0.46,0.576,0.783,t)
            p["body"].turn.z += 0.088*scorch
            p["band"].shift.y -= 0.053*scorch
            p.light += 0.231*scorch
            return p
        case .cold:
            var p = Cloud.shiver(max(0,t-0.2))
            p["drift"] = CastTransform(size:.zero)
            for f in ["flake0","flake1"] { p[f] = CastTransform(size:.zero) }
            let startled = B.hold(0.018,0.177,0.205,0.388,t)
            p.accent.y -= 0.636*startled
            p["body"].turn.x += 0.202*startled
            p.light = 0.429*B.hold(0.412,0.475,0.521,0.679,t)
            return p
        }
    }

    // Duck, take the first drop, cup the drizzle, then wring both mitts
    // out. The umbrella-free silhouette keeps the cloud and hands apart.
    static func drench(_ t: Float) -> CastPose {
        var c = Cloud(t)
        let peek = c.hold(0.01,0.228,0.301,0.439)
        let scrunch = c.hold(0.367,0.49,0.523,0.712)
        let wet = c.hold(0.429,0.543,1.002,1.367)
        let catchRain = c.hold(0.241,0.476,0.783,1.088)
        let shake = c.hold(0.806,0.911,1.026,1.229)
        let snap = shake*sin((t-0.818)*27.9)
        let lift = c.hold(1.043,1.211,1.244,1.419)
        let spring = c.ring(0.511,0.461,1.52)
        let drip = c.ring(1.17,0.374,1.34)
        let blink = max(scrunch,shake)
        c.load(1+0.066*peek-0.221*scrunch+0.146*spring-0.065*shake+0.087*lift-0.043*drip)
        c.p["body"].turn += V3(-0.205*peek+0.114*scrunch-0.14*lift,
                                0.161*peek+0.434*snap,-0.119*peek-0.139*spring+0.143*snap+0.073*drip)
        c.p["body"].shift = V3(0.073*snap,0.027*peek-0.062*scrunch,0)
        c.p.expression = V4(blink,0,1-0.476*peek,0.66-0.251*peek+0.136*wet+0.31*lift)
        c.p.expression.y = (1-blink)*c.hold(1.213,1.285,1.336,1.456)
        c.p.accent = V4(-0.54*peek+0.151*snap,0.954*peek,0,0)
        c.p.detail.w = wet
        c.p.show("wet",wet)
        c.p["wet"].shift = V3(-0.047*snap,0.058*spring,0.056*catchRain)
        let pool = c.hold(0.487,0.803,1.096,1.475)
        c.p["pool"].size = V3(1+0.105*lift,1+1.884*lift,1+0.082*wet)*pool
        for (d,_) in Cloud.sides {
            let cup = d < 0 ? catchRain : c.hold(0.299,0.552,0.824,1.047)
            let palm = V3(d*(0.763+0.231*cup+0.179*lift)+0.089*snap,
                          0.581+0.396*cup-0.106*scrunch+0.214*shake+0.114*snap*d,
                          0.356+0.142*cup+0.207*shake)
            c.mitt(d,hand:palm,turn:V3(0.41-1.34*cup+0.221*snap,-0.21*d+0.062*cup,
                                         d*(-0.86+0.941*cup)+0.336*snap),
                   grip:0.76-0.636*cup+0.147*shake,thumb:0.76-0.589*cup)
        }
        c.follow(-spring+0.68*drip,spring+0.927*snap,scrunch+0.281*wet)
        c.p.light = 0.521*scrunch+0.206*lift
        c.p.shadowWidth = 1+0.214*scrunch
        c.p.studio = -0.713*peek+0.971*wet-0.393*snap
        return c.p
    }

    func toy(_ t: Float) -> CastPose {
        func hold(_ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float { B.hold(a,b,c,d,t) }
        var p = CastPose()
        let hit = layout.hit
        let flash = hold(hit-0.078,hit,hit+0.024,hit+0.21)
        let shake = hold(0.859,1.01,1.141,1.374)*sin(25.86*(t-0.881))
        let echo = B.ring(t-hit-0.013,0.547,waves:1.46)
        var y: Float = 1
        switch self {
        case .snow:
            let peek = hold(0.022,0.202,0.272,0.464)
            let press = hold(0.367,0.475,0.511,0.683)
            let burden = hold(0.382,0.503,1.031,1.265)
            let toss = hold(0.991,1.165,1.218,1.352)
            let air = Toys.hop(t,1.088,1.213,1.346)
            let land = hold(1.279,1.346,1.364,1.478)
            y += 0.068*peek-0.141*press-0.071*burden+0.128*echo+0.132*toss-0.129*land
            p["base"].turn = V3(-0.069*peek+0.063*press,-0.222*peek+0.338*shake,
                                0.119*peek-0.068*burden+0.159*shake+0.074*echo)
            p["base"].shift = V3(0.044*shake,0.18*air,0)
            p.shadow = 1-0.341*air
        case .rain:
            let reach = hold(0.089,0.216,0.294,0.456)
            let duck = hold(0.351,0.49,0.534,0.716)
            let shield = hold(0.496,0.667,0.774,1.095)
            let pop = Toys.hop(t,1.012,1.141,1.257)
            let land = hold(1.181,1.257,1.27,1.421)
            y += 0.039*reach-0.223*duck+0.134*echo-0.077*shield+0.095*pop-0.115*land
            p["base"].turn = V3(-0.077*reach+0.141*duck,0.31*reach-0.381*shake,
                                -0.128*reach+0.224*shield-0.165*shake)
            p["base"].shift = V3(-0.123*shield+0.058*shake,0.206*pop,0)
            p.shadow = 1-0.429*pop
        case .heat:
            let see = hold(0.04,0.198,0.259,0.403)
            let sag = hold(0.289,0.46,1.191,1.529)
            let pant = hold(0.519,0.674,1.143,1.421)*sin(18.93*t)
            let release = B.ring(t-1.381,0.419,waves:1.32)
            y += 0.063*see-0.216*sag-0.062*flash+0.033*pant+0.103*release
            p["base"].turn = V3(-0.145*see+0.154*sag+0.026*pant,-0.26*see+0.173*sag,
                                -0.082*see+0.202*sag+0.037*pant-0.153*release)
            p["base"].shift = V3(-0.081*sag,0.091*sag,0)
        case .cold:
            let start = hold(0.162,0.343,0.361,0.47)
            let huddle = hold(0.373,0.475,1.136,1.393)
            let tremor = hold(0.532,0.666,1.104,1.359)*sin(33.1*(t-0.517))
            let release = Toys.hop(t,1.297,1.436,1.559)
            let land = hold(1.482,1.559,1.58,1.699)
            y += 0.09*start-0.114*huddle-0.072*flash+0.029*tremor+0.13*release-0.096*land
            p["base"].turn = V3(-0.06*start+0.086*huddle,0.213*start+0.21*tremor,
                                0.081*start-0.095*huddle+0.104*tremor)
            p["base"].shift = V3(0.071*tremor,0.241*release,0)
            p.shadow = 1-0.362*release
        }
        p["base"].size = B.volume(y)
        p.shadowWidth = 1+0.77*(1-y)
        p.light = 0.762*flash
        p.studio = -0.816*hold(0,0.23,0.281,hit)+1.228*flash-0.639*echo
        return p
    }
}
