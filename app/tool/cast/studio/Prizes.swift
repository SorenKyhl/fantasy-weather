// The game chooses which collectible has been earned. Each reveal has
// one impact and ends on its exact front plate. The quiet pose never
// depends on the screen's refresh rate, elapsed time or a random draw.
import Foundation
import simd

enum Prizes {
    typealias B = CastBeat
    static var takes: [TakeSource] {
        [
            TakeSource("revealWeek","weekTrophy",1.05,1.05,[0.48],sample: week),
            TakeSource("revealSeason","seasonTrophy",1.55,1.55,[0.85],sample: season),
            TakeSource("revealSnow","snowBadge",0.9,0.9,[0.375],sample: snow),
            TakeSource("revealUpset","upsetBadge",0.85,0.85,[0.335],sample: upset),
            TakeSource("revealLineup","lineupBadge",1.05,1.05,[0.518333],sample: lineup),
            TakeSource("showInvite","inviteTicket",0.9,0.9,[0.45],sample: invite),
        ]
    }

    static func base(_ t: Float, y: Float, lift: Float, hit: Float, shine: Float) -> CastPose {
        var p = CastPose()
        p["base"].size = B.volume(y)
        p["base"].shift.y = lift
        p.shadow = 1-0.862*clamp(lift/0.578)
        p.shadowWidth = 1/sqrt(y)-0.177*lift
        p.light = shine*B.hold(-0.049,0.012,0.065,0.288,t-hit)
        p.accent.z = B.hold(-0.054,0.263,0.299,0.404,t-hit)
        p.studio = lift*2-0.45*B.hold(-0.199,-0.08,0.039,0.327,t-hit)
        return p
    }

    static func week(_ t: Float) -> CastPose {
        let wind = B.hold(0,0.071,0.089,0.213,t)
        let pop = Toys.hop(t,0.092,0.269,0.48)
        let hit = B.hold(0.403,0.48,0.501,0.612,t)
        let air = B.hold(0.082,0.169,0.197,0.36,t)
        let roll = B.ring(t-0.481,0.561,waves: 1.46)
        let swell = B.ring(t-0.489,0.492,waves: 1.32)
        let y = 1-0.145*wind+0.143*air-0.201*hit+0.151*swell
        var p = base(t,y: y,lift: 0.408*pop,hit: 0.48,shine: 0.681)
        p["base"].turn = V3(0.06*wind-0.088*pop,0.472*wind-0.854*pop+0.249*roll,
                             -0.068*wind+0.161*pop-0.037*swell)
        for (d,part) in [(Float(-1),"handleL"),(1,"handleR")] {
            let lag = B.ring(t-(d < 0 ? 0.473 : 0.495),0.523,waves: 1.76)
            p[part].turn.z = d*(0.153*lag-0.066*hit+0.073*pop)
        }
        p["snow"].shift.y = -0.046*wind+0.059*pop-0.106*hit+0.126*roll
        p["snow"].size = B.volume(1-0.19*hit+0.18*roll)
        p["emblem"].turn.z = -0.169*wind+0.637*pop-0.286*roll
        p["emblem"].size = V3(repeating: 1+0.133*B.hold(0.398,0.535,0.573,0.783,t))
        return p
    }

    static func season(_ t: Float) -> CastPose {
        let wind = B.hold(0,0.122,0.139,0.314,t)
        let up = B.hold(0.132,0.223,0.267,0.451,t)
        let pop = Toys.hop(t,0.138,0.476,0.85)
        let spin = B.ease(0.122,0.809,t)
        let hit = B.hold(0.772,0.85,0.873,0.989,t)
        let flex = B.ring(t-0.87,0.67,waves: 1.507)
        let follow = B.ring(t-0.88,0.605,waves: 1.57)
        let y = 1-0.157*wind+0.115*up-0.219*hit+0.157*flex
        var p = base(t,y: y,lift: 0.513*pop,hit: 0.85,shine: 0.856)
        p["base"].turn = V3(0.086*wind-0.104*pop,-0.367*wind+B.tau*spin+0.233*flex,
                             0.081*wind-0.12*pop+0.063*follow)
        let wide = B.hold(0.376,0.741,0.814,0.947,t)
        for (d,part) in [(Float(-1),"wingL"),(1,"wingR")] {
            let lag = B.ring(t-(d < 0 ? 0.811 : 0.844),0.694,waves: 1.65)
            p[part].turn = V3(-0.124*pop,d*(0.537*wind-0.114*wide),
                               d*(0.151*wind-0.221*wide-0.078*hit+0.158*lag))
        }
        // The globe's meridians coast after the heavier plinth lands.
        p["orb"].turn.y = -B.tau*B.ease(0.41,1.347,t)-0.138*flex
        p["crest"].shift.y = 0.05*pop-0.062*hit+0.087*follow
        p["crest"].turn.z = 0.174*pop-0.202*follow
        return p
    }

    static func snow(_ t: Float) -> CastPose {
        let ask = B.hold(0,0.063,0.072,0.176,t)
        let spin = B.ease(0.062,0.375,t)
        let air = Toys.hop(t,0.079,0.213,0.375)
        let hit = B.hold(0.31,0.375,0.389,0.465,t)
        let lag = B.ring(t-0.382,0.514,waves: 1.36)
        var p = base(t,y: 1-0.107*ask+0.041*air-0.092*hit+0.06*lag,
                     lift: 0.213*air,hit: 0.375,shine: 0.478)
        p["base"].turn = V3(-0.121*air,-1.175*(1-spin)-0.244*ask+0.305*lag,
                             -0.137*ask+0.25*air-0.093*lag)
        p["crystal"].turn.z = -2.094395*(1-spin)-0.235*ask+0.262*lag
        for (d,part) in [(Float(-1),"tailL"),(1,"tailR")] {
            let swing = B.ring(t-(d < 0 ? 0.379 : 0.406),0.489,waves: 1.39)
            p[part].turn = V3(0.42*air+0.292*swing,0.166*air,0.147*air+0.137*swing*d)
        }
        return p
    }

    static func upset(_ t: Float) -> CastPose {
        let wind = B.hold(0,0.066,0.084,0.231,t)
        let punch = B.hold(0.092,0.335,0.347,0.52,t)
        let air = Toys.hop(t,0.089,0.335,0.536)
        let hit = B.hold(0.482,0.536,0.552,0.637,t)
        let shock = B.ring(t-0.333,0.417,waves: 1.37)
        let ring = B.ring(t-0.553,0.296,waves: 1.194)
        var p = base(t,y: 1-0.141*wind+0.104*punch-0.143*hit+0.105*ring,
                     lift: 0.288*air,hit: 0.335,shine: 0.776)
        p["base"].turn = V3(0.14*wind-0.088*punch,-0.501*wind+0.258*punch+0.113*shock,
                             0.132*wind-0.179*punch+0.061*ring)
        p["base"].shift.x = -0.129*wind+0.164*punch
        p["arrow"].shift = V3(-0.082*wind+0.061*punch,-0.143*wind+0.116*punch,0.024*punch)
        p["arrow"].size = V3(repeating: 1-0.128*wind+0.167*punch+0.038*shock)
        for (d,part) in [(Float(-1),"sparkL"),(1,"sparkR")] {
            p[part].turn.z = d*(0.251*wind-0.093*punch-0.268*shock)
            p[part].size = V3(repeating: 1-0.42*wind+0.141*punch+0.173*shock)
        }
        return p
    }

    static func lineup(_ t: Float) -> CastPose {
        let press = B.hold(0,0.071,0.078,0.19,t)
        let flip = B.ease(0.077,0.417,t)
        let pop = Toys.hop(t,0.087,0.271,311.0/600)
        let land = B.hold(0.449,311.0/600,0.541,0.632,t)
        let ring = B.ring(t-0.542,0.505,waves: 1.357)
        let lock = B.hold(0.116,0.307,0.328,0.509,t)
        let snap = B.ring(t-0.506,0.494,waves: 1.137)
        var p = base(t,y: 1-0.106*press+0.071*pop-0.129*land+0.078*ring,
                     lift: 0.237*pop,hit: 311.0/600,shine: 0.532)
        p["base"].turn = V3(0.073*press-0.176*pop,0.719*(1-flip)+0.229*press-0.263*ring,
                             -0.068*press+0.119*pop)
        for (d,part) in [(Float(-1),"cardL"),(1,"cardR")] {
            let spread = B.ring(t-(d < 0 ? 0.381 : 0.461),0.575,waves: 1.36)
            p[part].turn.z = d*(0.294*(1-flip)-0.167*spread)
        }
        for i in 0..<7 {
            let age = t-0.107-Float(i)*0.05
            let strike = B.ring(age,0.296,waves: 1.15)
            let key = "spot"+String(i)
            p[key].size = V3(repeating: B.ease(-0.05,0.106,age)+0.21*max(strike,0))
            p[key].shift.y = 0.079*strike
        }
        p["check"].size = V3(repeating: 1-0.171*press+0.226*lock-0.185*land+0.202*snap)
        p["check"].turn.z = -0.231*press+0.286*lock-0.147*snap
        p["check"].shift.z = 0.054*lock-0.037*land
        return p
    }

    static func invite(_ t: Float) -> CastPose {
        let wind = B.hold(0,0.07,0.088,0.224,t)
        let turn = B.ease(0.082,0.45,t)
        let flip = Toys.hop(t,0.104,0.287,0.45)
        let hit = B.hold(0.389,0.45,0.463,0.539,t)
        let tail = B.ring(t-0.447,0.337,waves: 1.21)
        let coast = B.ring(t-0.464,0.386,waves: 1.35)
        var p = base(t,y: 1-0.107*wind+0.058*flip-0.081*hit+0.072*tail,
                     lift: 0.269*flip,hit: 0.45,shine: 0.513)
        p["base"].turn = V3(-0.219*flip+0.049*tail,Float.pi*(1-turn)+0.233*wind-0.207*tail,
                             -0.119*wind+0.204*flip-0.031*tail)
        p["base"].shift.x = 0.161*wind-0.198*flip
        p["stub"].turn.y = -0.271*wind+0.577*flip-0.189*hit-0.516*coast
        return p
    }
}
