// Weather hits are body beats. Secondary splashes, paper, snow and
// hand-held objects use the existing mascot mesh, with no extra draws.
import Foundation
import simd

extension Cloud {
    static var seasons: [TakeSource] {
        [
            TakeSource("weatherSnow","mascot",1.65,0.851,[0.475],sample: firstFlake),
            TakeSource("weatherRain","mascot",1.4,0.665,[0.426667],sample: puddle),
            TakeSource("weatherHeat","mascot",1.8,0.706667,[0.46],sample: fan),
            TakeSource("weatherCold","mascot",1.55,0.608333,[0.275],sample: shiver),
        ]
    }

    // Keep the sky and spray in stage space. Without this correction the
    // sun flattens and raindrops jump up when the character springs.
    mutating func weather(_ name: String, pivot: V3, at center: V3, size: Float) {
        let stage = p["base"]
        p[name].size = V3(repeating: size)/stage.size
        p[name].shift = (center-stage.shift)/stage.size-pivot
    }

    mutating func flurry(_ start: Float, _ life: Float, blowing: Bool = false) {
        for i in 0..<2 {
            let d: Float = i == 0 ? -1 : 1
            let age = clamp((t-start-(i == 0 ? 0 : 0.238))/(life+(i == 0 ? 0 : 0.046)))
            let bone = "flake"+String(i)
            let grow = B.hold(0,0.154,0.781,1,age)
            let wind = blowing ? 1.057*(age-0.5) : 0.131*sin(B.tau*age)
            weather(bone,pivot: V3(0,1.08,0),
                    at: V3(wind+0.056*d,1.64-0.688*age-0.411*age*age,0.083),
                    size: grow*(blowing ? 0.884 : 1.013))
            p[bone].turn.z = d*(0.044+0.165*sin(1.65*B.tau*age))
        }
    }

    static func firstFlake(_ t: Float) -> CastPose {
        var c = Self(t)
        let see = c.hold(0.042,0.191,0.384,0.562)
        let gaze = c.hold(0.518,0.74,0.918,1.142)
        let stretch = c.hold(0.079,0.246,0.279,0.446)
        let land = c.hold(0.368,0.475,0.495,0.613)
        let beanie = c.hold(0.281,0.474,1.103,1.513)
        let tilt = c.hold(0.543,0.793,0.981,1.361)
        let lag = c.ring(0.468,0.617,1.439)
        let shake = c.hold(0.984,1.097,1.196,1.422)*sin((t-0.985)*26.4)
        let echo = c.ring(1.192,0.458,1.263)
        let whisk = c.hold(1.056,1.227,1.259,1.429)
        let smile = c.hold(0.471,0.667,1.183,1.621)
        let open = c.hold(0.153,0.397,0.938,1.399)
        c.load(1+0.071*stretch-0.172*land+0.104*lag-0.073*whisk+0.068*echo)
        c.p["body"].turn += V3(-0.194*see+0.126*land+0.094*gaze,-0.303*tilt+0.288*shake,
                                -0.094*see+0.114*tilt+0.118*shake+0.053*lag)
        c.p["body"].shift = V3(0.079*tilt+0.054*shake,0.048*stretch-0.074*land,0)
        let blink = max(c.hold(0.399,0.464,0.535,0.642),c.hold(1.053,1.115,1.258,1.392))
        c.p.expression = V4(blink,0,1-0.71*see,0.66-0.16*see+0.34*smile)
        c.p.detail.z = smile
        c.p.accent = V4(0.893*gaze,0.927*see-0.447*gaze,0,0)
        c.flurry(0.018,0.993)
        c.follow(-lag+0.529*echo,lag+0.94*shake,land+0.367*whisk)
        c.p.show("powder",beanie)
        c.p["powder"].shift.y = 0.476*(1-c.ease(0.25,0.475))+0.084*lag+0.211*whisk
        c.p["powder"].turn.z = 0.121*lag-0.149*shake
        c.p.show("mound",c.hold(0.367,0.515,1.176,1.615))
        for (d,n) in sides {
            let hold = d < 0 ? open : c.hold(0.231,0.448,1.084,1.461)
            let front = d < 0 ? 0 : tilt
            let palm = V3(d*(0.763+0.167*hold-0.076*front),
                          0.581+0.274*hold+0.198*front-0.114*lag,0.356+0.078*hold)
            c.mitt(d,hand: palm,turn: V3(0.41-1.713*hold+0.177*lag,-0.21*d+0.171*d*hold,
                                          d*(-0.86+0.967*hold+0.162*lag)),
                   grip: 0.76-0.602*hold,thumb: 0.76-0.513*hold)
            let catchSnow = c.hold(d < 0 ? 0.306 : 0.402,d < 0 ? 0.493 : 0.61,1.041,1.297)
            c.p.show("catch"+n,catchSnow)
            c.p["catch"+n].shift = V3(-0.04*d,0.008,0.041*lag+0.19*whisk)
            c.p["catch"+n].turn.x = 0.122*lag+0.319*whisk
        }
        c.p.shadowWidth = 1+0.127*land
        c.p.light = 0.35*c.hold(0.44,0.511,0.544,0.692)
        c.p.studio = 1.231*tilt-0.792*shake
        return c.p
    }

    static func puddle(_ t: Float) -> CastPose {
        var c = Self(t)
        let wind = c.hold(0,0.071,0.105,0.219)
        let seen = c.hold(0,0.09,0.186,0.337)
        let jump = Toys.hop(t,0.12,0.263,256.0/600)
        let lift = c.hold(0.093,0.24,0.286,0.445)
        let splash = c.hold(0.367,256.0/600,0.451,0.543)
        let explode = c.hold(0.423,0.509,0.538,0.745)
        let wet = c.hold(0.384,0.461,0.964,1.322)
        let lag = c.ring(0.433,0.484,1.327)
        let shake = sin(25.84*(t-0.687))*c.hold(0.652,0.772,0.983,1.207)
        let shakeOff = c.hold(0.637,0.768,0.987,1.241)
        let open = c.hold(0.292,0.544,0.66,0.857)
        let roll = c.ring(1.068,0.332,1.24)
        let grin = c.hold(0.161,0.286,0.652,1.222)
        c.load(1-0.169*wind+0.102*jump-0.243*splash+0.145*lag-0.048*shakeOff+0.069*roll)
        c.p["base"].shift.y = 0.376*jump
        c.p["body"].turn += V3(0.169*wind-0.081*jump+0.119*splash-0.096*open,
                                -0.267*jump+0.399*shake,0.163*jump-0.113*open+0.132*shake)
        c.p["body"].shift.x = 0.073*shake-0.041*jump
        c.p.expression = V4(max(wind,splash,shakeOff),0,1,0.66-0.293*seen+0.34*grin)
        c.p.expression.y = (1-c.p.expression.x)*c.hold(0.457,0.536,0.616,0.668)
        c.p.accent = V4(-0.517*seen,0.79*seen,0,0)
        c.legs(jump,spread: 0.373,kick: 0.513,lead: -0.57)
        let pool = c.hold(0.055,0.322,0.929,1.321)
        c.p["pool"].size = V3(1+0.261*explode,1+1.956*explode,1+0.193*explode)*pool
        // The puddle is in actor space, so cancel the jump and keep it
        // planted while the character passes over it.
        let scale = c.p["base"].size.y
        c.p["pool"].shift.y = (0.01-0.376*jump)/scale-0.01
        c.p.detail.w = wet
        c.p.show("wet",wet)
        c.p["wet"].shift = V3(-0.061*shake,0.033*lag+0.049*shake,0.024*explode)
        for i in 0...2 {
            let k = Float(i), key = "rain"+String(i)
            let t0 = 0.064*k
            let touch = 0.396+0.034*k
            let u = clamp((t-t0)/(touch-t0))
            let spray = clamp((t-touch)/0.388)
            let size = B.hold(0,0.156,0.86,1,u)
            let spatter = B.hold(0,0.236,0.59,1,spray)
            let airborne = 4*spray*(1-spray)
            let radius = 0.91*size+0.834*spatter
            let x = 0.069-0.129*u+(k-1)*0.443*spray
            let y = 0.074+1.895*(1-u*u)+(0.48+0.127*k)*airborne
            c.weather(key,pivot: V3(0,1.36,0),
                      at: V3(x,y-0.417*radius,0.249+0.166*k+0.131*airborne),
                      size: radius)
            c.p[key].turn.z = (k-1)*0.142*airborne
        }
        for (d,_) in sides {
            let spread = open+0.514*shakeOff
            let palm = V3(d*(0.763+0.254*spread),0.581+0.386*lift+0.366*open+0.085*d*shake,
                          0.356+0.178*wind-0.153*d*shake)
            c.mitt(d,hand: palm,turn: V3(0.41-0.233*spread,-0.21*d,d*(-0.86+0.197*open)+0.392*shake),
                   grip: 0.76-0.599*open+0.197*shakeOff)
        }
        c.follow(-lag+0.371*roll,0.711*lag+0.909*shake,splash+0.314*wet)
        c.p.light = 0.436*explode
        c.p.studio = 1.456*jump-0.799*shake
        c.p.shadow = 1-0.467*jump
        c.p.shadowWidth = 1+0.221*splash-0.163*jump
        return c.p
    }

    static func fan(_ t: Float) -> CastPose {
        var c = Self(t)
        let sun = c.hold(0.01,0.236,1.299,1.627)
        let peek = c.hold(0.051,0.243,0.29,0.45)
        let wilt = c.hold(0.284,0.46,0.505,0.693)
        let flushed = c.hold(0.238,0.439,1.201,1.683)
        let out = c.hold(0.296,0.562,1.17,1.459)
        let weary = c.hold(0.348,0.499,1.152,1.427)
        let open = c.hold(0.423,0.628,1.279,1.59)
        let cooling = c.hold(0.517,0.683,1.076,1.39)
        let sigh = c.hold(1.107,1.343,1.383,1.591)
        let release = c.ring(1.371,0.428,1.246)
        let lag = c.ring(0.462,0.534,1.25)
        // The wrist leads the ribs of the fan. Successive strokes get a
        // little shorter, then coast to a stop under the relieved sigh.
        let theta = (t-0.511)*21.48-0.223*sin(7.09*(t-0.511))
        let stroke = cooling*sin(theta)
        let air = cooling*sin(theta-0.788)
        let chin = cooling*sin(theta-1.201)
        let blink = max(wilt,sigh)
        c.load(1+0.066*peek-0.164*wilt-0.092*weary+0.079*lag+0.074*sigh+0.051*release)
        c.p["body"].turn += V3(-0.209*peek+0.193*wilt-0.091*sigh,
                                0.273*peek-0.169*weary-0.068*air,0.109*peek+0.143*weary-0.061*chin)
        c.p["body"].shift = V3(-0.089*weary,-0.061*wilt+0.039*lag-0.014*chin,0)
        c.p.expression = V4(blink,0,1-0.47*weary-0.224*peek,0.66-0.186*peek+0.132*weary+0.174*sigh)
        c.p.worry(0.659*flushed,weight: flushed)
        c.p.detail.y = flushed
        c.p.accent = V4(0.849*peek+0.57*weary,0.931*peek-0.145*weary,0,0)
        let solar = V3(Float(0.625),1.685,-0.386)
        c.weather("sun",pivot: solar,
                  at: solar+V3(0.172*sun,0.231*sun+0.109*lag-0.081*weary,0),size: sun)
        c.p["sun"].turn.z = 0.362*sun-0.274*weary+0.115*lag
        c.p.show("sweat",flushed)
        c.p["sweat"].shift.y = 0.021*lag-0.036*weary-0.009*air
        c.p.show("tongue",out)
        c.p["tongue"].turn.z = 0.107*lag+0.189*chin+0.23*out
        c.p["tongue"].shift.y = -0.024*out+0.013*chin
        c.p.show("fan",open)
        c.p["fan"].turn.x = 0.277*air
        c.p["fan"].shift.y = 0.026*open
        let fan = V3(0.763+0.155*open+0.104*stroke,0.581+0.293*open+0.059*air,0.356+0.123*open-0.111*stroke)
        c.mitt(1,hand: fan,turn: V3(0.41-0.264*open+0.46*stroke,-0.21+0.145*stroke,
                                   -0.86+0.578*open+0.327*stroke),grip: 0.76+0.24*open)
        let hip = V3(-0.763+0.274*weary,0.581-0.107*wilt+0.027*lag,0.356+0.129*weary)
        c.mitt(-1,hand: hip,turn: V3(0.41-1.04*weary,0.21,0.86+0.658*weary),grip: 0.76-0.28*weary,
               arc: V3(0.143+0.139*weary,-0.097,-0.069))
        c.follow(0.61*release-0.81*lag,lag+0.651*air+0.37*release,wilt+0.42*weary)
        c.p.shadowWidth = 1+0.176*wilt
        c.p.light = 0.393*wilt
        c.p.studio = 1.16*sun+0.238*air
        return c.p
    }

    static func shiver(_ t: Float) -> CastPose {
        var c = Self(t)
        let gust = c.hold(0.023,0.174,0.203,0.352)
        let start = c.hold(0.169,0.275,0.303,0.429)
        let cold = c.hold(0.165,0.334,0.914,1.213)
        let shelter = c.hold(0.107,0.279,0.896,1.356)
        let coat = c.hold(0.153,0.299,0.991,1.301)
        let beat = c.hold(0.3,0.438,0.859,1.111)
        let chatter = sin((t-0.313)*32.04)*beat
        let recoil = sin((t-0.345)*32.04)*beat
        let swing = c.ring(0.284,0.428,1.321)
        let flick = c.hold(0.964,1.096,1.12,1.311)
        let lag = c.ring(1.089,0.456,1.286)
        let grin = c.hold(0.965,1.196,1.323,1.534)
        c.load(1+0.086*gust-0.188*start-0.078*cold+0.088*swing+0.014*recoil+0.117*flick+0.054*lag)
        c.p["body"].turn += V3(-0.128*gust+0.139*cold-0.113*flick,
                                -0.266*gust+0.116*chatter+0.232*flick,-0.128*gust-0.101*cold+0.105*chatter)
        c.p["body"].shift = V3(0.132*gust+0.051*chatter,-0.069*cold+0.032*recoil,0)
        let blink = max(start,flick,c.hold(0.624,0.706,0.846,0.936))
        c.p.expression = V4(blink,(1-blink)*grin,1-0.729*cold-0.216*gust,
                            0.66-0.377*cold+0.174*recoil+0.266*grin)
        c.p.accent = V4(-0.91*gust-0.542*cold,0.437*gust+0.279*cold,0,0)
        c.p.worry(0.611*cold,weight: cold)
        c.flurry(0,0.933,blowing: true)
        c.p.show("drift",coat)
        c.p["drift"].shift = V3(0.014*recoil,-0.11*flick,0.078*flick)
        for (d,_) in sides {
            let raise = d > 0 ? shelter : c.hold(0.123,0.331,0.987,1.283)
            let palm = V3(d*(0.763-0.541*raise)+0.026*recoil,
                          0.581+0.147*raise+0.059*recoil*d,0.356+0.337*raise)
            c.mitt(d,hand: palm,turn: V3(0.41-0.101*raise,(-0.21-0.136*raise)*d,
                                          d*(-0.86-0.832*raise+0.171*recoil)),
                   grip: 0.76+0.24*raise,arc: V3(0.143+0.074*raise,-0.097-0.159*raise,-0.069))
        }
        c.follow(-swing+0.42*recoil+0.54*lag,0.68*swing-0.84*recoil+0.589*lag,start+0.71*cold)
        c.p.shadowWidth = 1+0.16*start-0.059*flick
        c.p.studio = 0.86*gust-0.203*recoil
        return c.p
    }
}
