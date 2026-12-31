import Foundation
import simd

extension BigWeather {
    /// Children of the base are stage sockets. Their own children inherit
    /// blink, spin or squeeze after the socket is moved in actor space.
    func companion(_ t: Float, hero: Bool) -> CastPose {
        var prop = CastPose()
        prop.shadow = 0
        switch self {
        case .snow: dump(&prop,t,hero)
        case .rain: wring(&prop,t,hero)
        case .heat: shimmer(&prop,t,hero)
        case .cold: frost(&prop,t,hero)
        }
        let at = layout.hit
        prop.light = 0.49*B.hold(at-0.043,at,at+0.043,at+0.241,t)
        prop.studio = 1.03*B.hold(0,at,at+0.085,layout.seconds,t)
        return prop
    }

    private func dump(_ p: inout CastPose,_ t: Float,_ hero: Bool) {
        let actor = hero ? mascot(t) : toy(t)
        let arrival = B.ease(0.012,0.19,t)
        let fall = clamp((t-0.185)/0.29)
        let press = B.hold(0.373,0.475,0.51,0.679,t)
        let echo = B.ring(t-0.491,0.463,waves:1.223)
        let jump = Toys.hop(t,1.055,1.266,1.574)
        let toss = B.ease(1.049,1.499,t)
        let shown = arrival*(1-B.ease(1.209,1.556,t))
        let wind = B.hold(0.761,0.991,1.067,1.231,t)*sin((t-0.83)*24)
        var landing: V3
        if hero {
            landing = Paired.torso(actor).point(V3(0,1.925,0.052))
        } else {
            // Even the lowest profile in the 72-toy set catches the lip.
            landing = actor["base"].matrix(at:.zero).point(V3(0,1.575,0))
        }
        let home = V3(0,0.64,0)
        let rise: Float = (hero ? 1.264 : 1.29)*(1-fall*fall)
        let position = landing+V3(-0.351*(1-fall)+0.042*wind-1.203*toss,
                                  rise+0.474*jump-0.729*toss+0.027*echo,0.123*toss)
        let r: Float = hero ? 0.928 : 1.047
        let squash = 1-0.284*press+0.096*echo
        p["bank"].shift = position-home
        p["bank"].size = V3(1/sqrt(squash),squash,1.075)*r*shown
        p["bank"].turn = V3(-0.082*arrival,0.304*wind-0.312*toss,0.289*(1-fall)-0.081*echo+0.128*wind+1.96*toss)
        for i in 0...1 { p["eye"+String(i)].size.y = 1-0.892*max(press,toss) }
        for i in 0...5 {
            let bone = "flock"+String(i)
            let d: Float = i%2 == 0 ? -1 : 1
            let k = Float(i/2)
            let h0: [V3] = [V3(0.821,1.421,0.081),V3(0.579,1.653,-0.125),V3(0.91,0.422,0.164)]
            var bind = h0[i/2]
            bind.x *= d
            bind.y += 0.048*d
            // First puff on compression, then fly off with the cap.
            let origin = t < 0.95 ? Float(0.437) : 1.011
            let u = clamp((t-origin-0.026*k-0.012*d)/(0.358+0.037*k))
            let q = u*(2-u)
            let hop = 4*u*(1-u)
            let size = B.hold(0,0.142,0.461,1,u)
            let x: Float = d*(0.394+0.088*k+q*(0.833-0.107*k))
            let up = (0.328+0.177*k)*hop-1.064*u*u
            let y = t < 0.95 ? (hero ? Float(1.63) : 1.43) : (hero ? 1.994 : 1.811)
            p[bone].shift = V3(x,y+up,0.2+0.132*k+0.183*hop)-bind
            p[bone].size = V3(repeating:size)
            p[bone].turn.z = d*(1.14+2.237*u)
        }
    }

    private func wring(_ p: inout CastPose,_ t: Float,_ hero: Bool) {
        let show = B.hold(0.015,0.219,0.883,1.361,t)
        let windup = B.hold(0.037,0.206,0.233,0.378,t)
        let wring = B.hold(0.208,0.389,0.466,0.721,t)
        let snap = B.ring(t-0.453,0.638,waves:2.15)
        let exit = B.ease(0.872,1.319,t)
        let h: Float = hero ? 2.656 : 2.554
        // Wind over the actor, leaving room to see a drop in the air
        // before the squash. The shoulder lobes are wider when wound up.
        let clearance = (hero ? Float(0.316) : 0.392)*B.hold(0.093,0.269,0.359,0.516,t)
        let center = V3(0.451*windup-0.111*wring-1.053*exit,
                        h+clearance+0.143*windup-0.084*wring+0.081*snap+0.279*exit,-0.052)
        p["vapor"].shift = center-V3(0,1.402,0)
        p["vapor"].turn = V3(-0.043*show,0.512*wring-0.326*snap,0.309*windup-0.253*wring+0.339*snap+0.394*exit)
        let x = 1+0.133*windup-0.302*wring+0.214*snap
        p["vapor"].size = V3(x,1/sqrt(x),1/sqrt(x))*show
        for i in 0...1 {
            let d: Float = i == 0 ? -1 : 1
            let key = "wring"+String(i)
            p[key].turn.x = d*(0.61*windup-1.513*wring+0.773*snap)
            p[key].shift = V3(0.077*d*windup,d*(0.169*wring-0.122*snap),0.139*wring)
            p["eye"+String(i)].size.y = 1-0.87*wring
        }

        let drops: [V2] = [V2(-0.664,0.754),V2(-0.329,0.449),V2(0,0.701),V2(0.329,0.451),
                           V2(0.664,0.747),V2(-0.685,0.254),V2(0.685,0.271)]
        for (i,xy) in drops.enumerated() {
            let key = "drop"+String(i)
            let d: Float = i%2 == 0 ? -1 : 1
            let lane = Float((i*3)%7-3)/3
            let touch = layout.hit+Float(i)*0.056
            let u = clamp((t-touch+0.219)/0.219)
            let v = clamp((t-touch)/0.435)
            let travel = v*(2-v)
            let extent = 4*v*(1-v)
            // Split the rain into two outward fans. The lead drop kisses
            // the top tuft at the hit, then the cloud shakes its sleeves.
            let side = [Float(0.05),0.427,-0.461,0.049,-0.291,0.58,-0.555][i]
            let low: Float = (hero ? 1.595 : 1.348)+0.312*B.ease(0.49,0.657,t)-0.119*abs(side)
            let descent = (h+clearance-0.281-low)*(1-u*u)
            let x = side+0.152*(u-1)+d*(0.927-0.43*abs(side))*travel
            let y = low+descent+(0.272+0.156*abs(lane))*extent-(1.29+0.159*lane)*v*v
            let z = 0.439+0.13*lane+0.172*u+0.07*extent
            let scale = B.ease(0,0.179,u)*(1-B.ease(0.618,1,v))
            let stretch = 1+0.533*B.hold(0.15,0.61,0.789,1,u)-0.332*B.hold(0,0.077,0.134,0.384,v)
            p[key].shift = V3(x,y,z)-V3(xy.x,xy.y,0.094-0.081*Float(i%2))
            p[key].size = B.volume(stretch)*scale
            p[key].turn.z = d*(0.161+1.014*extent+1.814*travel)
        }
    }

    private func shimmer(_ p: inout CastPose,_ t: Float,_ hero: Bool) {
        let shine = B.hold(0,0.229,1.332,1.685,t)
        let lean = B.hold(0.257,0.46,0.623,1.012,t)
        let cool = B.ease(1.062,1.684,t)
        let ray = B.ring(t-0.475,0.523,waves:1.53)
        let fan = B.hold(0.56,0.731,1.1,1.421,t)*sin((t-0.531)*21.481)
        let sky: Float = hero ? 2.379 : 2.218
        let leanX: Float = hero ? 1.016 : 0.911
        let pos = V3(leanX-0.079*lean+0.084*fan+0.502*cool,
                     sky-0.285*lean+0.051*ray+0.311*cool,-0.247+0.167*lean)
        let hot: Float = hero ? 0.688 : 0.79
        p["sun"].shift = pos-V3(0,1.136,0)
        p["sun"].turn = V3(0.144*lean,-0.312*lean-0.143*fan,0.141*shine+0.372*lean-0.317*cool)
        p["sun"].size = V3(repeating:hot*shine*(1+0.164*lean+0.049*ray))
        p["rays"].turn.z = -2.276*B.ease(0,1.66,t)-0.46*lean
        p["rays"].size = V3(repeating:1+0.098*ray+0.058*fan)
        for i in 0..<3 {
            let d = Float(i-1)
            let key = "wave"+String(i)
            let bind = V3(d*0.475,i==1 ? 0.243 : 0.313,0.242)
            let age = t-0.07*Float(i)
            let progress = B.ease(0.219,1.37,age)
            let show = B.hold(0.193,0.411,0.959,1.398,age)
            let shimmer = sin(age*16.22)
            let clear = (hero ? Float(0.269) : 0.121)*B.ease(0.111,0.244,age)
            let x = 0.782+clear+0.271*d+0.069*shimmer+0.082*fan
            let y = (hero ? Float(1.5) : 1.37)-0.947*progress+0.092*d
            let size = V3(1+0.249*shimmer,1.179+0.114*shimmer,1)*show
            p[key].shift = V3(x,y,0.342-0.277*progress)-bind
            p[key].turn = V3(0,0.269*shimmer,-0.138*d+0.144*fan)
            p[key].size = size
        }
    }

    private func frost(_ p: inout CastPose,_ t: Float,_ hero: Bool) {
        let shudder = B.hold(0.527,0.647,0.967,1.277,t)*sin(32.05*(t-0.517))
        let release = B.ease(1.17,1.536,t)
        let chip = B.hold(0.209,0.475,1.226,1.603,t)
        let echo = B.ring(t-0.475,0.601,waves:1.761)
        let pop = Toys.hop(t,1.237,1.384,1.621)
        let reach: Float = hero ? 1.178 : 1.086
        let top: Float = hero ? 1.008 : 1.131
        let h: Float = hero ? 0.486 : 0.537
        let face = V3(-0.086+0.035*shudder-0.241*release,0.037+0.198*pop,0.798)
        p["chip"].shift = face-V3(0,0.076,0.167)
        p["chip"].size = B.volume(1+0.164*echo+0.057*shudder)*chip*h
        p["chip"].turn = V3(0,0.119*shudder,-0.17*echo-0.112*shudder+0.38*release)
        let wink = B.hold(0.408,0.475,0.52,0.624,t)
        for i in 0...1 { p["eye"+String(i)].size.y = 1-0.871*wink }
        for i in 0..<4 {
            let d: Float = i%2 == 0 ? -1 : 1
            let outer = i<2
            let lag: Float = (outer ? 0.169 : 0)+(d>0 ? 0.053 : 0)
            let grow = B.ease(0.049+lag,0.476+lag,t)
            let breakOff = B.ease(1.051+lag,1.363+lag,t)
            let flick = Toys.hop(t,1.047+lag,1.209+lag,1.393+lag)
            let height = grow*top*(1+0.083*echo+0.037*shudder)
            let width = B.ease(0,0.58,grow)*(outer ? 0.898 : 1.066)
            let x = d*reach*(outer ? 0.858 : 0.642)+d*0.323*breakOff
            let y: Float = 0.039+0.184*flick
            let z: Float = outer ? 0.427 : -0.236
            let bind = V3(d*(outer ? 0.718 : 0.412),0.117,outer ? 0.083 : -0.084)
            let k = "spike"+String(i)
            p[k].shift = V3(x,y,z)-bind
            p[k].turn.z = d*(-0.122+0.071*echo-0.312*breakOff)+0.023*shudder
            p[k].size = V3(width,height,width)*(1-breakOff)
        }
        for i in 0..<5 {
            let k = "rime"+String(i)
            let n = Float(i-2)
            let lag = 0.037*abs(n)
            let phase = B.hold(0.017+lag,0.272+lag,1.182+lag,1.58+lag,t)
            let bind = V3(n*0.404,0.213+0.064*Float(i%2),i%2==1 ? 0.407 : 0.435)
            let s: Float = i==2 ? 0.82 : 1.078
            p[k].shift = V3(n*0.48,0.132*s,0.564-0.074*abs(n))-bind
            p[k].size = V3(1.18,1+0.346*echo,1)*phase*s
        }
    }
}
