// Rest the mitt on a lower scale and drive a double spin from the front.
// These are two paired performances. The bank stays on the ground and
// the ruler reuses the existing CST1, including the cap's real top vertex.
import Foundation
import simd

struct CloseGauge {
    typealias B = CastBeat
    let hands: CastHands
    let rig: GaugeSockets
    let dial: CastPose
    let front: V3
    let floor = V3(0.855,0,0.104)
    let size: Float = 0.551

    init(_ hands: CastHands, _ mesh: CastMesh) {
        self.hands = hands
        let rig = GaugeSockets(mesh.joints)!
        self.rig = rig
        precondition(rig.base == .zero)
        // Allow for both the raised enamel and the thin strip of ice.
        let depth = mesh.vertices.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Float in
            var z = -rig.hub.z
            for i in stride(from: 0,to: raw.count,by: CastMesh.stride) {
                let bone = mesh.joints[Int(raw[i+32])].name
                guard ["base","fill","level"].contains(bone) else { continue }
                z = max(z,raw.loadUnaligned(fromByteOffset: i+8,as: Float.self))
            }
            return z
        }
        front = V3(0,rig.hub.y,depth)
        // Same seven-and-three-tenths reading as the original review.
        // Decorative character prop only. Real scores use a live gauge.
        var pose = CastPose.object(rig.bones,fill: 0.73,at: 0,still: true)
        pose.joints.removeValue(forKey: "splash")
        for i in 0..<3 { pose.show("flake"+String(i),0) }
        dial = pose
    }

    var takes: [TakeSource] {
        [
            TakeSource("leanClose","mascot",2.9,1.32,[0.71]) { lean($0).0 },
            TakeSource("gaugeLean","snowGauge",2.9,1.32,[]) { lean($0).1 },
            TakeSource("spinFront","mascot",3.25,1.257,[2.623333]) { spin($0).0 },
            TakeSource("gaugeSpin","snowGauge",3.25,1.257,[]) { spin($0).1 },
        ]
    }

    func staff(_ t: Float, roll: Float, hubOffset: V3, hit: Float, press: Float) -> CastPose {
        var p = dial
        let bb = B.ring(t-hit-0.037,0.617,waves: 1.938)
        let q = simd_quatf(angle: roll,axis: V3(0,0,1))
        let center = V3(0,rig.hub.y,0)
        var root = CastTransform(shift: floor+hubOffset,size: V3(repeating: size),axis: q)
        root.shift += (center-q.act(center))*size
        p["base"] = root
        p["cap"] = CastTransform(shift: V3(0,0.053*bb-0.035*press,0),
                                 turn: V3(0,0,0.091*bb),
                                 size: B.volume(1+0.133*bb-0.218*press))
        let toLocal = root.matrix(at: .zero).inverse
        p["bank"] = CastTransform(shift: toLocal.point(floor),size: V3(0.838,0.91,0.913),axis: q.inverse)
        p.shadowWidth = 0.518
        p.light = 0.586*B.hold(0,0.063,0.079,0.336,t-hit)
        p.accent.z = B.ease(0,0.337,t-hit)
        p.studio = 0.71*hubOffset.y
        return p
    }

    // Smooth hand path, then reconstruct the sleeve through a bent elbow.
    // The contact solver orients the palm in the scaled body frame. A
    // separate tuck on the thumb trails the fingers by about four frames.
    func place(_ c: inout Cloud, point: V3, normal: V3, up: V3, grip: CastGrip,
               weight w: Float, path: V3, pole: V3, finger: Float, thumb: Float,
               scale: Float) {
        let rest = V3(0.564,0.546,0.338)
        c.mitt(1,hand: rest)
        let first = c.p["handR"]
        c.p.reach(1,hands: hands,grip: grip,point: point,normal: normal,tangent: up,
                  weight: 1,clearance: 0.00265,scale: scale)
        var solved = first.blended(to: c.p["handR"],w)
        let local = Paired.torso(c.p).inverse
        solved.shift += local.vector(path*(4*w*(1-w)))
        let arc = V3(0.143,-0.097,-0.069)*(1-w) + local.vector(pole)*w
        c.mitt(1,hand: V3(0.54,0.414,0.094)+solved.shift,grip: finger,thumb: thumb,arc: arc)
        c.p["handR"] = solved
        Paired.sleeve(&c.p,"R",span: length(solved.shift-V3(0,0.452,0)))
    }

    func lean(_ t: Float) -> (CastPose,CastPose) {
        var c = Cloud(t)
        let wind = c.hold(0.064,0.184,0.235,0.489)
        let reach = c.hold(0.11,0.71,1.989,2.702)
        let clear = c.hold(0.26,0.559,0.594,0.71)+c.hold(1.989,2.138,2.178,2.466)
        let step = c.hold(0.161,0.653,1.986,2.629)
        let weight = c.hold(0.577,0.743,1.962,2.257)
        let down = c.hold(0.617,0.71,0.736,0.861)
        let lag = c.ring(0.716,0.693,1.357)
        let back = c.ring(2.321,0.573,1.33)
        let happy = c.hold(0.667,0.922,1.834,2.418)
        let gaze = c.hold(0.031,0.314,0.69,0.943)
        let wink = c.hold(0.917,1.078,1.408,1.726)
        let breath = 0.5-0.5*cos(B.tau*t/2.9)
        c.load(1-0.097*wind+0.062*clear-0.076*down+0.063*lag+0.031*back)
        c.p["base"].shift.x = -0.438
        c.p["body"].turn += V3(0.074*wind-0.073*happy,0.178*gaze-0.165*happy,
                                0.108*wind-0.178*weight-0.074*down+0.051*lag)
        c.p["body"].shift = V3(0.078*step,-0.043*down+0.031*breath,0.107*step)
        c.p.expression = V4(max(wind,down),wink,1,0.66-0.17*wind+0.304*happy)
        c.p.accent = V4(0.86*gaze,-0.158*gaze,0,0)
        c.p.studio = 0.853*breath+0.363*lag
        c.p.shadowWidth = 1+0.08*down
        c.follow(0.741*lag-0.415*back,lag+0.527*back,down)
        let hand = V3(-0.763-0.091*happy,0.581+0.364*happy+0.113*lag,0.356+0.159*happy)
        c.mitt(-1,hand: hand,turn: V3(0.41-0.363*happy,0.21,0.86-0.679*happy),
               grip: 0.76+0.174*happy,thumb: 0.76*(1-happy),size: 1.1+0.123*happy)
        c.p["thumbL"].turn.z -= 0.91*happy
        c.p["thumbL"].size.y += 0.345*happy
        let prop = staff(t,roll: 0.047*lag,hubOffset: .zero,hit: 0.71,press: weight)
        let root = prop["base"].matrix(at: .zero)
        let contact = root*prop["cap"].matrix(at: rig.cap)
        let point = contact.point(rig.lean)+V3(0,0.154*clear,0)
        place(&c,point: point,normal: normalize(contact.vector(V3(0,1,0))),
              up: V3(1,0,0.142),grip: .flat,weight: reach,path: V3(-0.185,0.312,0.307),
              pole: V3(-0.149,0.124,0.137),finger: 0.76-0.6*c.hold(0.213,0.48,1.99,2.53),
              thumb: 0.76-0.57*c.hold(0.283,0.563,2.047,2.614),scale: 1.206)
        return (c.p,prop)
    }

    func spin(_ t: Float) -> (CastPose,CastPose) {
        var c = Cloud(t)
        let grip = c.hold(0.081,0.434,2.679,3.139)
        let open = c.hold(0.072,0.306,0.319,0.441)
        let close = c.hold(0.311,0.45,2.611,2.944)
        let tuck = c.hold(0.378,0.517,2.67,3.037)
        let wind = c.hold(0.39,0.646,0.731,1.092)
        let lift = c.hold(0.469,0.972,2.066,2.623333)
        let top = c.ease(0.839,2.121)
        let wheel = B.tau*top
        let step = sin(wheel*2)*lift
        let bank = sin(wheel)*lift
        let arc = sin(.pi*top)*lift
        let catchIt = c.hold(2.506,2.623333,2.658,2.82)
        let lag = c.ring(2.64,0.586,1.476)
        let bounce = c.ring(2.623333,0.593,1.425)
        let smile = c.hold(0.668,0.983,2.223,2.721)
        let gaze = c.hold(0.035,0.204,2.513,2.96)
        c.load(1-0.092*wind+0.047*lift+0.042*step-0.127*catchIt+0.104*lag)
        c.p["base"].shift.x = -0.438
        c.p["body"].turn += V3(0.096*wind-0.138*lift+0.115*catchIt,
                                0.187*gaze+0.135*bank-0.166*lift,
                                -0.129*step-0.123*wind+0.081*lag)
        c.p["body"].shift = V3(0.071*grip-0.091*arc,0.073*arc-0.029*catchIt,0.118*grip)
        c.p.expression = V4(max(B.blink(t,at: 0.633),catchIt),0,
                            1-0.313*wind,0.66-0.196*wind+0.34*smile)
        c.p.accent = V4(0.826*gaze-0.205*arc,-0.535*gaze+0.81*lift+0.184*bank,0,0)
        c.p.studio = lift+0.718*step
        c.p.shadowWidth = 1+0.086*wind+0.135*catchIt
        c.follow(-lag+0.599*bank,0.792*step+0.624*bounce,catchIt+0.295*wind)
        for (d,n) in Cloud.sides {
            let skip = max(0,step*d)
            c.p["thigh"+n].shift = V3(d*0.087,0.149,0.099)*skip
            c.p["foot"+n].turn += V3(-0.459,0,0.258*d)*skip
        }
        let counter = V3(-0.763-0.185*lift+0.067*bank,0.581+0.772*lift+0.124*step,0.356+0.129*wind)
        c.mitt(-1,hand: counter,turn: V3(0.41-0.546*lift,0.21,0.86-0.326*lift+0.261*step),
               grip: 0.76+0.218*lift,size: 1.1+0.135*lift,
               arc: V3(0.143-0.073*lift,-0.097-0.089*lift,-0.069))
        let offset = V3(0.168*lift+0.068*wind+0.035*bank+0.039*step*step,0.535*lift+0.187*arc,0.155*lift)
        let roll = 0.261*wind-2*wheel-0.173*bounce
        var prop = staff(t,roll: roll,hubOffset: offset,hit: 2.623333,press: catchIt)
        prop.light += 0.667*c.hold(1.277,1.369,1.414,1.588)
        if t < 2.1 { prop.accent.z = c.hold(1.277,1.613,1.941,2.093) }
        let point = prop["base"].matrix(at: .zero).point(front)
        // The wrist turns a quarter arc while the dial spins freely.
        // Keep the front contact normal fixed so the index stays visible.
        place(&c,point: point,normal: V3(0,0,1),up: V3(-0.226-0.466*step,1,0),
              grip: .clasp,weight: grip,path: V3(-0.059,0.069,0.213),
              pole: V3(-0.121,-0.148,0.25),finger: 0.76-0.424*open+0.113*close,
              thumb: 0.76-0.451*open+0.195*tuck,scale: 1.314)
        return (c.p,prop)
    }
}
