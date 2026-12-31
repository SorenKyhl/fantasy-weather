import Foundation
import simd

extension Cloud {
    static var gestures: [TakeSource] {
        [
            TakeSource("thumbsUp","mascot",0.6,0.275,[0.25],sample: thumbsUp),
            TakeSource("yourTurn","mascot",0.7,0.32,[0.3]) { point($0,both: true) },
            TakeSource("pointAtYou","mascot",0.95,0.37,[0.35]) { point($0,both: false) },
            TakeSource("beckon","mascot",1.25,0.56,[0.45],sample: beckon),
            TakeSource("lineupNudge","mascot",1.55,0.76,[0.565],sample: nudge),
        ]
    }

    static func thumbsUp(_ t: Float) -> CastPose {
        var c = Self(t)
        let load = c.hold(0,0.057,0.063,0.155)
        let up = c.hold(0.073,0.25,0.373,0.591)
        let thumb = c.hold(0.147,0.25,0.398,0.543)
        let air = Toys.hop(t,0.073,0.196,0.303)
        let land = c.hold(0.254,0.309,0.317,0.405)
        let lag = c.ring(0.215,0.341)+0.48*c.ring(0.307,0.284)
        c.load(1-0.131*load+0.092*air-0.129*land+0.029*lag)
        c.p["base"].shift.y = 0.183*air
        c.p["body"].turn += V3(0.106*up+0.104*load,-0.286*up,0.128*up-0.103*load)
        c.p["body"].shift = V3(-0.058*up,-0.036*load,0.079*up)
        c.legs(air,spread: 0.187,kick: 0.216,lead: -0.4)
        let palm = V3(0.763+0.324*up,0.581+0.363*up+0.078*lag-0.062*load,0.356+0.078*up)
        c.mitt(1,hand: palm,turn: V3(0.41-0.22*up,-0.21-1.12*up,-0.86-0.59*up+0.168*lag),
               grip: 0.76+0.24*up,thumb: 0.76*(1-thumb),size: 1.1+0.36*up)
        // Resolve the raised digit in palm space. Counter-rotate the
        // knuckle as the fist rolls so the thumb stays vertical in profile.
        let wrist = c.p["handR"].rotation
        let straight = simd_quatf(angle: -0.615,axis: V3(0,0,1))
        let pin = V3(-0.137,0.011,0.023)
        let raised = CastTransform(shift: wrist.inverse.act(V3(-0.043,0.145,0.076))-pin,
                                   size: V3(1.279,1.366,1.102),axis: wrist.inverse*straight)
        c.p["thumbR"] = c.p["thumbR"].blended(to: raised,thumb)
        c.p["indexR"].shift.y += 0.058*thumb
        c.p["fingersR"].shift.y += 0.054*thumb
        c.p.expression = V4(0,c.hold(0.156,0.249,0.331,0.442),1,0.66+0.33*up-0.198*load)
        c.p.accent.x = 0.47*load
        c.p.shadow = 1-0.322*air
        c.p.shadowWidth = 1+0.12*(land+load)-0.096*air
        c.p.show("hello",0.901*c.hold(0.204,0.252,0.303,0.444))
        c.p["hello"].shift = V3(0.041,-0.042,0)*up
        c.follow(-lag,lag,land)
        c.p.studio = 1.2*up
        c.p.light = 0.318*thumb
        return c.p
    }

    static func point(_ seconds: Float, both: Bool) -> CastPose {
        let t = both ? seconds : seconds*0.7/0.95
        var c = Self(t)
        let draw = c.hold(0.007,0.083,0.102,0.237)
        let reach = c.hold(0.128,0.3,0.411,0.689)
        let extend = c.hold(0.147,0.281,0.47,0.636)
        let gaze = c.hold(0,0.1,0.114,0.208)
        let spring = c.ring(0.267,0.404,1.37)
        let body = c.hold(0.088,0.274,0.413,0.628)
        let accent: Float = both ? 0 : 1
        let lean = body+0.23*spring
        c.load(1-0.096*draw+0.056*reach-0.052*spring)
        c.p["body"].shift = V3(-0.055*accent*lean,-0.067*lean,0.142*lean)
        c.p["body"].turn += V3(0.088*lean-0.084*draw,-0.085*body-0.264*accent*body,
                                -0.052*body+0.227*accent*body+0.066*spring)
        c.p["eyeL"].size *= 1+0.053*reach
        c.p["eyeR"].size *= 1+0.053*reach
        c.p["browL"].shift.y = 0.028*reach
        c.p["browR"].shift.y = (0.028-0.012*accent)*reach
        c.p.expression = V4(0,0,1,0.66-0.292*draw+0.32*reach)
        c.p.accent = V4(gaze*0.493*accent,0.239*lean,0,0)
        for (d,_) in sides {
            let active: Float = d > 0 || both ? 1 : 0
            let punch = active*reach
            let flick = spring*active
            let open = active*extend
            let elbow = 4*punch*(1-punch)
            let x = 0.763-0.093*punch+0.13*elbow+0.091*draw
            let y = 0.581+0.132*punch-0.079*draw+0.067*flick
            let palm = V3(x*d,y,0.356+0.426*punch-0.171*draw+0.071*flick)
            let roll = d*(-0.86+0.35*punch-0.153*flick)
            let turn = V3(0.41+0.852*punch,d*(-0.21+0.273*accent*punch),roll)
            c.mitt(d,hand: palm,turn: turn,grip: 0.76+0.232*body,index: (0.76+0.24*draw)*(1-open),
                   thumb: 0.76-0.12*open,size: 1.1+0.367*punch+0.113*flick,
                   arc: V3(0.143-0.078*punch,-0.097+0.063*punch,-0.069+0.055*punch))
            let index = d > 0 ? "indexR" : "indexL"
            c.p[index].size += V3(0.164,0.47,0.08)*open
        }
        c.follow(spring,-spring+0.39*draw,draw)
        c.p.shadowWidth = 1+0.099*draw+0.038*lean
        c.p.studio = -1.08*reach
        c.p.light = 0.251*c.hold(0.218,0.3,0.336,0.463)
        return c.p
    }

    static func beckon(_ t: Float) -> CastPose {
        var c = Self(t)
        let crouch = c.hold(0,0.075,0.093,0.217)
        let offer = c.hold(0.067,0.294,0.92,1.222)
        let first = c.hold(0.266,0.45,0.493,0.616)
        let second = c.hold(0.637,0.774,0.81,1.063)
        let pull = first+0.837*second
        let curl = c.hold(0.311,0.464,0.532,0.677)+c.hold(0.672,0.799,0.865,1.102)
        let lag = c.ring(0.425,0.447)+0.75*c.ring(0.744,0.438)
        let nod = c.hold(0.369,0.541,0.565,0.737)+0.71*c.hold(0.736,0.863,0.878,1.133)
        c.p["body"].turn += V3(0.127*nod,-0.289*offer,0.153*offer-0.119*pull)
        c.p["body"].shift = V3(-0.081*offer+0.088*pull,-0.062*nod+0.031*offer,0.082*pull)
        c.load(1-0.112*crouch+0.038*offer-0.054*nod)
        let palm = V3(0.763+0.143*offer-0.172*pull,0.581+0.197*offer+0.227*pull+0.059*lag,
                      0.356+0.314*offer-0.128*pull)
        c.mitt(1,hand: palm,turn: V3(0.41+0.796*offer-1.245*pull,-0.21-0.086*offer,
                                      -0.86+0.486*offer+0.321*pull),grip: 0.76*(1-offer)+0.85*curl,
               index: 0.76*(1-offer)+0.756*curl,thumb: 0.76*(1-offer)+0.321*curl,size: 1.1+0.214*offer)
        c.p.expression = V4(0,c.hold(0.667,0.746,0.831,0.976),1,0.66+0.288*offer-0.167*nod)
        c.p.accent.x = 0.55*c.hold(0.018,0.13,0.226,0.333)
        c.p.studio = 0.71*offer-0.941*curl
        c.follow(-lag,lag,nod*0.419)
        return c.p
    }

    static func nudge(_ t: Float) -> CastPose {
        var c = Self(t)
        let glance = c.hold(0.038,0.153,0.869,1.027)
        let look = c.hold(0.103,0.392,0.952,1.345)
        let shrug = c.hold(0.292,0.556,0.875,1.231)
        let first = c.hold(0.386,0.566,0.574,0.687)
        let second = c.hold(0.706,0.835,0.845,1.05)
        let tap = first+0.71*second
        let gather = c.hold(0.241,0.326,0.353,0.467)
        let echo = c.ring(0.546,0.521)+0.61*c.ring(0.813,0.64)
        c.p["body"].turn += V3(0.083*look+0.097*tap,0.216*look,-0.157*look+0.061*tap)
        c.p["body"].shift = V3(0.092*look,-0.036*tap,0)
        c.load(1+0.061*gather-0.098*tap+0.052*echo)
        c.p.expression = V4(B.blink(t,at: 0.316),0,1-0.531*look,0.66-0.339*look)
        c.p.expression.y = c.hold(0.978,1.104,1.142,1.287)
        c.p.accent = V4(0.92*glance,-0.81*glance,0,0)
        c.p.worry(0.293*look,weight: look)
        c.mitt(1,hand: V3(0.763+0.176*shrug,0.581+0.207*shrug-0.207*tap,0.356+0.162*shrug),
               turn: V3(0.41-0.298*shrug,-0.21,-0.86-1.687*shrug-0.262*tap),
               grip: 0.76+0.24*shrug,index: 0.76*(1-shrug),size: 1.1+0.134*shrug)
        c.p["indexR"].size.y += 0.479*shrug
        c.p["footL"].turn.x -= 0.193*tap
        c.p["footL"].shift.y += 0.048*tap
        c.p.show("hello",tap*0.73)
        c.p["hello"].shift = V3(0.165,-1.263,0.211)*shrug
        c.p["hello"].turn.z = -1.146*shrug
        c.follow(-echo,0.56*echo,0.42*tap)
        c.p.studio = -0.861*look
        return c.p
    }
}
