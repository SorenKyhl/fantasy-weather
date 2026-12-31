// The primary always settles to the same neutral pose as its named loop.
// Each gesture uses its own support, wind-up, overshoot and recovery.
import Foundation
import simd

extension Signature {
    func score(_ t: Float) -> CastPose {
        func hold(_ a: Float,_ b: Float,_ c: Float,_ d: Float) -> Float { B.hold(a,b,c,d,t) }
        func echo(_ a: Float,_ n: Float = 1.59) -> Float { B.ring(t-a,scoreTime-a,waves:n) }
        func ease(_ a: Float,_ b: Float) -> Float { B.ease(a,b,t) }
        let snap = hold(hit-0.082,hit,hit+0.023,hit+0.173)
        let glint = hold(hit-0.051,hit,hit+0.036,hit+0.312)
        let after = echo(hit+0.026)
        var p = CastPose(), foot = V3(0,0.95,0)
        var y: Float = 1, lift: Float = 0
        var width: Float?
        switch city {
        case "Buffalo":
            // Drop the head, flare the muzzle and throw the snow sideways.
            let brace = hold(0,0.13,0.154,0.293)
            let toss = hold(0.165,hit,0.365,0.663)
            let shake = B.ring(t-0.321,0.701,waves:3.7)
            y += -0.093*brace+0.102*toss-0.095*after
            p["base"].turn = V3(0,0.35*toss+0.446*shake,0.083*brace-0.068*toss)
            p["nod"].turn = V3(0.204*shake,-0.177*brace+0.32*toss+0.57*shake,
                                0.493*brace-0.471*toss+0.391*after)
            p["nod"].size = V3(repeating:1+0.143*toss)
            p["tail"].turn = V3(0.75*shake,0,1.263*hold(0.192,0.375,0.419,0.752)-0.65*after)
            foot.y = 0.197
        case "Seattle":
            let coil = hold(0,0.118,0.137,0.26)
            let fire = hold(0.157,0.306,0.331,0.481)
            let lock = hold(0.362,hit,0.452,0.574)
            let spin = ease(0.117,0.468)
            y += -0.12*coil+0.104*fire-0.082*lock+0.079*after
            p["lookout"].turn = V3(-0.221*fire, B.tau*spin-0.432*coil+0.323*after,0.172*after)
            p["lookout"].size = V3(1+0.196*lock,1-0.084*lock,1+0.196*lock)
            p["lookout"].shift.y = 0.061*fire-0.052*lock
            p["base"].turn.y = -0.151*fire+0.121*after
        case "Phoenix":
            let shy = hold(0,0.101,0.114,0.253)
            let bloom = hold(0.143,hit,0.47,0.816)
            let lean = hold(0.078,0.203,0.229,0.524)
            y += -0.115*shy+0.121*snap-0.094*after
            p["base"].turn.z = -0.117*shy+0.117*lean-0.189*after
            p["bloom"].turn.z = -0.407*shy+1.482*bloom+0.439*after
            p["bloom"].size = V3(repeating:1-0.393*shy+0.644*bloom+0.162*snap)
            foot.y = 0
        case "SanAntonio":
            let tip = hold(0,0.121,0.138,0.27)
            let kick = hold(0.12,0.271,0.312,hit)
            lift = 0.251*Toys.hop(t,0.132,0.271,hit)+0.049*Toys.hop(t,0.499,0.549,0.604)
            y += -0.095*tip+0.093*kick-0.229*snap+0.119*after
            p["base"].turn = V3(0,-0.232*kick,0.214*tip-0.494*kick+0.121*after)
            p["base"].shift.x = -0.193*kick
            p["badge"].turn.z = -0.32*kick+B.tau*ease(0.393,0.737)
            let star = 0.239*hold(0.391,0.47,0.533,0.761)
            p["badge"].size = V3(1+star,1+star,1)
            foot.x = -0.142
        case "Miami":
            let lull = hold(0,0.114,0.134,0.261)
            let gale = hold(0.124,hit,0.419,0.698)
            let leaves = hold(0.178,0.405,0.467,0.709)
            let lash = echo(0.552,1.87)
            y += 0.054*lull-0.145*gale+0.078*lash
            p["base"].turn.z = 0.148*lull-0.401*gale+0.276*lash
            p["crown"].turn = V3(-0.188*leaves,0.55*leaves-0.342*lash,0.243*lull-0.684*leaves+0.413*lash)
            p["crown"].size.y = 1-0.189*leaves
            foot.y = 0
        case "Denver":
            // Three ridges swing into the sun, the centre peak rises last.
            let fault = hold(0,0.156,0.161,0.276)
            let range = hold(0.174,hit,0.552,0.82)
            let tilt = hold(0.107,0.273,0.294,0.453)
            y += -0.103*fault+0.147*range+0.09*snap-0.192*after
            width = 1+0.112*fault-0.062*range+0.054*after
            p["base"].turn = V3(-0.081*range,-0.477*fault+0.574*range+0.143*after,
                                -0.125*tilt+0.078*after)
            foot.y = 0.145
        case "Chicago":
            let coil = hold(0,0.09,0.101,0.207)
            let pulse = hold(0.133,hit,0.286,0.476)
            let twang = echo(0.296,2.78)
            y += -0.138*coil+0.198*pulse-0.128*after
            p["base"].turn.y = 0.319*coil-0.247*pulse+0.137*after
            for i in 0...1 {
                let sign: Float = i == 0 ? 1 : -1
                let part = "tip"+String(i)
                p[part].turn.z = sign*(-0.25*coil+0.671*snap-0.574*twang)
                p[part].size.y = 1+0.297*pulse-0.232*twang
            }
            foot.y = 0
        case "NewOrleans":
            let inhale = hold(0,0.122,0.143,0.255)
            let note = hold(0.151,hit,0.493,0.738)
            let release = echo(0.491,1.32)
            // Tip the bell into the camera. The two outer valves spring
            // apart on release and the middle piston catches up last.
            y += -0.096*inhale+0.151*note+0.061*snap-0.08*release
            width = 1+0.058*inhale-0.12*note
            p["base"].turn = V3(0.118*note,-0.626*note+0.193*inhale,-0.203*inhale+0.188*note+0.081*release)
            p["base"].shift.z = 0.167*note
            lift = 0.118*note
            for i in 0...2 {
                let n = Float(i)
                let press = hold(0.071+0.031*n,0.178+0.028*n,0.386+0.078*n,0.498+0.079*n)
                p["key"+String(i)].shift.y = -0.151*press+0.033*echo(0.485+0.076*n)
            }
        case "Portland":
            let bud = hold(0,0.139,0.158,0.324)
            let flower = hold(0.165,hit,0.542,0.888)
            y += -0.073*bud+0.072*flower-0.048*after
            p["base"].turn.z = -0.118*bud+0.147*flower-0.212*after
            p["bloom"].turn = V3(0.41*bud-0.123*flower,-0.619*bud+0.124*after,
                                  -0.274*bud+0.73*flower-0.389*after)
            let swell = 1-0.264*bud+0.231*flower+0.104*snap
            p["bloom"].size = V3(swell,1-0.21*bud+0.096*flower,1+0.15*flower)
            foot.y = 0
        case "Orlando":
            let squeeze = hold(0,0.077,0.093,0.18)
            let toss = Toys.hop(t,0.094,0.227,hit)
            let bounce = Toys.hop(t,0.435,0.53,0.636)
            lift = 0.416*toss+0.127*bounce
            y += -0.142*squeeze+0.114*toss-0.217*snap+0.091*bounce
            y -= 0.068*hold(0.597,0.636,0.648,0.734)
            p["base"].turn = V3(0.117*toss,0.387*toss,-0.633*toss+0.207*bounce)
            p["base"].shift.x = 0.231*toss-0.099*bounce
            p["sprig"].turn.z = 0.46*toss-0.683*snap+0.726*after
            foot.y = 0.736
        case "Cleveland":
            let wind = hold(0,0.116,0.123,0.217)
            let chord = hold(0.111,hit,0.32,0.613)
            let tremolo = echo(0.232,4.53)
            y += -0.078*wind+0.11*chord-0.117*after
            p["base"].turn = V3(-0.151*chord,-0.266*chord+0.183*after,
                                -0.276*wind+0.469*chord+0.108*tremolo)
            p["strum"].turn.z = 0.472*wind-1.254*chord+0.414*tremolo
            foot = V3(-0.311,0.382,0)
        case "Reno":
            // Quarter turn in the die's own basis. Show a different face,
            // then rock back to the original five without a visible cut.
            let prime = hold(0,0.109,0.123,0.213)
            let face = hold(0.108,0.401,0.66,1.012)
            let tip = hold(0.037,0.174,0.182,0.37)
            let turnAxis = CastTransform(turn: V3(15,-31,-10)*radians).rotation.act(V3(1,0,0))
            p["base"].axis = simd_quatf(angle:0.173*tip-0.074*after,axis:V3(0,0,1)) *
                simd_quatf(angle:0.165*prime-Float.pi*0.5*face,axis:turnAxis)
            lift = 0.246*Toys.hop(t,0.127,0.272,hit)+0.077*Toys.hop(t,0.73,0.839,0.974)
            y += -0.069*prime-0.128*snap+0.112*after
            p["base"].shift.x = 0.163*face
            foot.y = 1
        case "KansasCity":
            let suction = hold(0,0.117,0.135,0.259)
            let rise = hold(0.145,hit,0.39,0.607)
            let fall = echo(0.376,1.73)
            y += -0.059*suction+0.058*rise-0.082*after
            p["jet"].size = V3(1-0.281*suction+0.271*rise,1-0.55*suction+0.647*rise-0.347*fall,1)
            p["jet"].turn = V3(0.115*rise,0.475*suction-0.259*rise,0.139*fall)
            p["base"].turn.y = 0.21*fall
        case "SiouxFalls":
            let gather = hold(0,0.129,0.166,0.296)
            let plunge = hold(0.186,hit,0.397,0.593)
            let crest = hold(0.237,hit,0.415,0.693)
            let slosh = echo(0.42,2.22)
            y += 0.073*gather-0.147*plunge+0.121*after
            p["base"].turn = V3(-0.138*gather+0.13*plunge,-0.266*crest,0.049*slosh)
            p["foam"].size = V3(1+0.118*crest,1-0.337*gather+1.138*crest+0.41*slosh,1+0.31*crest)
            p["foam"].shift = V3(0.148*slosh,0.263*crest+0.082*slosh,0.135*crest)
            p["foam"].turn.z = 0.135*slosh
        case "Bangor":
            let wind = hold(0,0.181,0.212,0.367)
            let chop = hold(0.215,hit,0.526,0.865)
            let recoil = echo(0.447,2.4)
            // Keep the long diagonal in frame through the edge plant.
            p["base"].turn = V3(0,-0.103*wind,-0.598*wind+1.106*chop-0.13*recoil)
            p["base"].shift.x = 0.126*wind-0.104*chop
            lift = 0.207*wind+0.234*Toys.hop(t,0.53,0.681,0.857)
            y += -0.093*snap+0.082*recoil
            foot.y = 1
        case "LosAngeles":
            let wind = hold(0,0.14,0.165,0.313)
            let expose = hold(0.141,hit,0.453,0.785)
            y += -0.067*wind+0.097*expose-0.11*after
            p["base"].turn = V3(0.039*expose,0.267*wind-0.921*expose+0.135*after,
                                0.081*wind-0.171*snap+0.094*after)
            p["base"].shift.z = 0.291*expose
            p["reel0"].turn.z = 0.453*wind-2*B.tau*ease(0.142,0.747)
            p["reel1"].turn.z = 0.211*wind-2*B.tau*ease(0.188,0.89)
        case "Cheyenne":
            let coil = hold(0,0.109,0.12,0.226)
            let liftOff = hold(0.118,0.247,0.271,0.419)
            let rear = hold(0.265,0.398,0.437,hit)
            let air = Toys.hop(t,0.134,0.351,hit)
            let flick = echo(0.48,1.64)
            y += -0.169*coil+0.128*air-0.195*snap+0.139*after
            p["base"].turn = V3(-0.081*air,0.397*air,0.113*coil-0.191*liftOff+0.175*rear)
            p["swing"].turn.z = -0.353*liftOff+0.461*rear-0.197*after
            p["nod"].turn.z = -0.166*liftOff+0.288*rear+0.339*snap-0.272*after
            p["tail"].turn = V3(0.741*air,0.563*rear,-0.357*liftOff+0.503*rear+0.549*flick)
            lift = 0.477*air
        case "Boston":
            let open = hold(0,0.155,0.179,0.269)
            let clap = hold(0.171,hit,0.38,0.607)
            y += -0.132*open+0.145*clap-0.136*after
            for i in 0...1 {
                let d: Float = i == 0 ? -1 : 1
                p["claw"+String(i)].turn = V3(0.29*clap,-0.191*d*open,
                                                 d*(-0.46*open+0.526*clap-0.222*after))
            }
            p["base"].turn.z = -0.122*open+0.145*after
        case "Houston":
            let coil = hold(0,0.134,0.173,0.312)
            let burn = hold(0.165,hit,0.483,0.811)
            let liftoff = hold(0.204,0.536,0.557,0.869)
            let returnHit = hold(0.799,0.869,0.878,0.992)
            lift = 0.486*liftoff
            y += -0.094*coil+0.071*burn-0.108*returnHit+0.061*echo(0.88)
            p["jet"].size = V3(1+0.23*burn,1-0.412*coil+0.64*burn+0.144*after,1)
            p["base"].turn = V3(-0.041*burn,0.24*liftoff,0.341*burn+0.032*after)
            p["base"].shift.x = 0.221*liftoff
        default: preconditionFailure(city)
        }
        let x = width ?? 1/sqrt(y)
        p["base"].size = V3(x,y,1/(x*y))
        p.light = 0.791*glint
        p.studio = -0.617*hold(0,hit*0.41,hit*0.50,hit)+1.18*glint-0.87*after
        p.shadow = 1-1.03*lift
        p.shadowWidth = 1-0.48*lift+(x-1)*0.78
        return floor.plant(p,over:foot,lift:lift)
    }
}
