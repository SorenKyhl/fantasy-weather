import Foundation
import simd

enum CastInteraction: String, CaseIterable {
    case welcome, lean, measure, hug, snow, bump, spin, peek, slip, nudge

    // The anticipation and return are part of each take. They can run
    // end to end without a cut, or settle into the same breathing stance.
    var duration: Float {
        switch self {
        case .welcome: return 3.2
        case .lean: return 2.9
        case .measure: return 3.6
        case .hug: return 3.1
        case .snow: return 3.5
        case .bump: return 2.1
        case .spin: return 3.25
        case .peek: return 3.3
        case .slip: return 2.7
        case .nudge: return 3
        }
    }

    var keyTime: Float {
        switch self {
        case .welcome: return 1.31
        case .lean: return 1.32
        case .measure: return 1.85
        case .hug: return 1.63
        case .snow: return 1.74
        case .bump: return 0.78
        case .spin: return 1.257
        case .peek: return 1.54
        case .slip: return 1.06
        case .nudge: return 1.15
        }
    }
}

/// Preserve velocity when the caller changes its mind mid-grip. Travel
/// through the existing contact solver, including its collision-free exit
/// arcs. Released snow and a spinning baton must keep going forwards.
struct CastRelease {
    private let action: CastInteraction
    private let start: Double
    private let from, to, clock, amount, speed: Float
    private let held: Bool
    let end: Double

    // Time travelled is measured in approximate hand lengths, so the
    // breakneck part of a reach gets more screen time than a held wink.
    // The integral and derivative are continuous at the window ends.
    private static func travel(_ move: CastInteraction, _ t: Float) -> (Float,Float) {
        var length = t, speed: Float = 1
        func slow(_ a: Float, _ b: Float, _ weight: Float) {
            let u = clamp((t-a)/(b-a))
            length += weight*u*u*(3-2*u)
            speed += weight*6*u*(1-u)/(b-a)
        }
        switch move {
        case .lean: slow(0,0.82,1.44); slow(1.92,2.79,1.51)
        case .hug: slow(0.07,1.21,1.11); slow(1.88,3,1.22)
        case .peek:
            slow(0.09,0.52,0.32); slow(0.51,1.11,1.37)
            slow(2.16,2.80,1.06); slow(2.88,3.3,0.38)
        case .snow: slow(0.58,1.161,0.77); slow(1.25,1.8,0.82)
        case .spin: slow(0,0.42,0.36); slow(0.79,2.21,1.88); slow(2.54,3.24,0.29)
        default: break
        }
        return (length,speed)
    }

    init?(_ old: CastInteraction, at now: Double, began: Double, held: Bool, fill: Float) {
        let age = Float(now-began)
        let origin = held ? min(age,old.keyTime) : age
        guard origin < old.duration-0.12 else { return nil }
        let commit: Float
        switch old {
        case .snow: commit = 1.06
        case .spin: commit = 1.16
        case .welcome: commit = 1.29
        default: commit = 0.5*old.duration
        }
        (from,speed) = Self.travel(old,origin)
        to = origin < commit ? 0 : Self.travel(old,old.duration).0
        start = now
        // Leaving the held lean only requires lifting the palm and
        // lowering the elbow. Give the next cue its own readable hold.
        let pace: Float = held ? 5.72 : old == .lean ? 3.09 : old == .spin ? 3.42 : 3.75
        end = now+Double(0.092+abs(to-from)/pace)
        action = old
        self.held = held
        clock = age
        amount = fill
    }

    func pose(at t: Double, rig: GaugeSockets, hands: CastHands) -> CastPose {
        let u = clamp(Float((t-start)/(end-start)))
        let dt = Float(t-start)
        let slope: Float = held && clock >= action.keyTime ? 0 : speed
        let travel = from+(to-from)*u*u*(3-2*u)+slope*dt*(1-u)*(1-u)
        var lo: Float = 0, hi = action.duration
        for _ in 0..<24 {
            let mid = 0.5*(lo+hi)
            if Self.travel(action,mid).0 < travel { lo = mid } else { hi = mid }
        }
        return CastPose.interaction(action,at: 0.5*(lo+hi),fill: amount,sockets: rig,hands: hands,
                                    leaned: held,breathing: clock+dt,releasing: CastBeat.ease(0,0.22,dt))
    }
}

/// Model space, +Y up. The base stays in the snow until the action
/// explicitly lifts the staff. Only the staff follows the hand. The
/// transforms of the bank and airborne particles cancel that motion.
private struct Ruler {
    let rig: GaugeSockets
    var base = V3(0.916,0,0.37)
    var floor = V3(0.916,0,0.37)
    var size: Float = 0.743
    var angle = V3.zero
    var amount: Float
    var cap: Float = 0
    var glint: Float = 0
    var reflection: Float = 0
    var pour: Float?
    var press: Float = 0
    var bank: Float = 1
    var anchor: CastTransform {
        CastTransform(shift: base,turn: angle,size: V3(repeating: size))
    }
    var rotation: simd_quatf { anchor.rotation }
    func at(_ local: V3) -> V3 { base+rotation.act(local*size) }
    mutating func hold(_ pivot: V3, at p: V3) { base = p-rotation.act(pivot*size) }

    var crown: CastTransform {
        CastTransform(shift: V3(0,0.043*cap-0.027*press,0),
                      turn: V3(0,0,0.12*cap),size: CastBeat.volume(1+0.09*cap-0.085*press))
    }

    mutating func hit(_ elapsed: Float, force: Float = 1) {
        angle.z += force*0.103*CastBeat.ring(elapsed,0.79)
        cap += force*CastBeat.ring(elapsed-0.039,0.96,waves: 2.25)
        let flash = CastBeat.hold(0.008,0.092,0.104,0.44,elapsed)
        if flash > glint {
            glint = flash
            reflection = CastBeat.ease(0.01,0.4,elapsed)
        }
    }

    func companion(_ t: Float) -> CastProp {
        var pose = CastPose.object(rig.bones,fill: amount,at: t,still: true)
        pose["cap"] = crown
        for i in 0..<3 { pose.show("flake"+String(i),0) }
        // Keep the root pivot on the ground without dragging the scenery
        // when a mitt turns the staff end over end.
        let local = anchor.matrix(at: .zero).inverse
        let floorScale = 0.694*bank
        pose["bank"] = CastTransform(shift: local.point(floor),
            size: V3(floorScale*0.80,floorScale*0.76,floorScale*0.89)/size,axis: rotation.inverse)
        if let time = pour {
            // Particle positions are evaluated from the release instant.
            // Once free, they fall in stage space, not in the rotating cap.
            let u = CastBeat.ease(0,0.31,time)*(1-CastBeat.ease(0.78,1.38,time))
            pose["cap"].size *= V3(1-0.13*u,1-0.65*u,1-0.16*u)
            pose["cap"].shift.y -= 0.025*u
            let deform = pose["cap"]
            let inverse = deform.matrix(at: rig.cap).inverse*local
            for (i,pivot) in rig.grains.enumerated() {
                let k = Float(i)
                let phase = (time-0.011*k)/(0.425+0.041*cos(k*3.8))
                let r = "powder"+String(i)
                if phase <= 0 || phase >= 1 { pose.show(r,0); continue }
                let pivotGrip = V3(0.916,0,0.37)+rig.left*size+V3(-0.06,0.77,0.39)
                let release = simd_quatf(angle: 1.124,axis: V3(0,0,1))
                let origin = pivotGrip+release.act((pivot-rig.left)*size)
                let land = V3(-0.43+0.47*sin(k*4.41),1.718+0.074*cos(k),0.49+0.087*sin(3*k))
                let position = origin+(land-origin)*V3(phase,phase*phase,phase)
                             + V3(-0.06,0.57+0.26*sin(k),0.13)*phase*(1-phase)
                let radius = 1.87*CastBeat.hold(0,0.18,0.78,1,phase)
                pose[r] = CastTransform(shift: inverse.point(position)-pivot,
                                        size: V3(repeating: radius)/deform.size,
                                        axis: deform.rotation.inverse)
            }
        }
        return CastProp(model: anchor,joints: pose.joints,value: amount,glint: glint,reflection: reflection,
                        shadow: min(1,bank),floor: floor,size: floorScale)
    }
}

private struct Mitt {
    var point: V3
    var normal: V3
    var up = V3(0,1,0)
    var grip = CastGrip.clasp
    var weight: Float
    var gap: Float = 0
    var bow: Float = 0
    var scale: Float = 1

    func apply(_ side: Float, _ hands: CastHands, _ ruler: Ruler, _ pose: inout CastPose) {
        pose.reach(side,hands: hands,grip: grip,point: ruler.at(point),
                   normal: ruler.rotation.act(normal),tangent: ruler.rotation.act(up),
                   weight: weight,clearance: gap,elbow: bow,scale: scale)
    }
}

extension CastPose {
    /// Evaluation has no dependency on the previous display callback.
    /// A settling hold and a moving grip both use the same rig and IK.
    static func interaction(_ action: CastInteraction, at seconds: Float,
                            fill: Float, sockets: GaugeSockets, hands: CastHands,
                            still: Bool = false, leaned: Bool = false,
                            breathing: Float? = nil, releasing: Float = 0) -> Self {
        let t = still ? action.keyTime : leaned ? min(action.keyTime,seconds) : max(0,seconds)
        let clock: Float = still ? 0 : breathing ?? seconds
        let a = CastBeat.tau*clock/action.duration
        let breath = sin(a)
        let idle = clock.truncatingRemainder(dividingBy: 3.7)
        let awake = CastBeat.blink(idle,at: 2.82)
        let blink = max(awake,CastBeat.blink(t,at: 0.27),CastBeat.blink(t,at: action.duration-0.39,width: 0.16))
        var p = Self()
        for key in attachments { p.show(key,0) }
        p.expression = V4(still ? 0 : blink,0,0.90,0.54+0.042*breath)
        p.studio = 0.91*breath
        p["base"].shift.x = -0.414
        p["body"].shift = V3(0.014*sin(a*2),0.014*breath,0)
        p["body"].turn = V3(-0.041+0.013*breath,0.131+0.036*breath,0.035*cos(a))
        p["body"].size = CastBeat.volume(1+0.012*breath)
        p["footL"].turn.y = -0.18
        p["footR"].turn.y = 0.19
        var g = Ruler(rig: sockets,amount: fill)
        var right: Mitt?, left: Mitt?
        func ease(_ x: Float, _ y: Float) -> Float { CastBeat.ease(x,y,t) }
        func hold(_ x: Float, _ y: Float, _ z: Float, _ w: Float) -> Float { CastBeat.hold(x,y,z,w,t) }
        func ring(_ x: Float, _ duration: Float) -> Float { CastBeat.ring(t-x,duration) }
        let gaze = hold(0.053,0.19,action.duration-0.63,action.duration-0.19)
        p.accent.x = gaze*0.82
        var nod: Float = 0
        var squash: Float = 0
        var turn: Float = 0.24*gaze
        var tilt: Float = 0
        var slide = V3.zero
        var cheer: Float = 0
        var thumbs: Float = 0
        var arc: Float = 0
        var step: Float = 0
        var react: Float = 0

        switch action {
        case .welcome:
            // Collect, carry for two steps, then plant butt first.
            let grip = hold(0.18,0.52,2.32,2.72)
            let collect = hold(0.33,0.59,0.60,0.94)
            let walk = hold(0.54,0.99,1.48,1.94)
            let lift = hold(0.55,0.94,1.66,1.986)
            let down = hold(1.88,2.03,2.046,2.43)
            let rock = sin((t-0.56)*8.75)*lift
            let travel = -0.213*walk
            p["base"].shift.x += travel
            g.base += V3(travel-0.077*lift,0.28*lift+0.039*rock,0.105*lift)
            g.angle.z = 0.13*rock-0.097*lift
            g.hit(t-1.986,force: 1.42)
            right = Mitt(point: sockets.left,normal: V3(-1,0,0),weight: grip)
            slide.y = 0.059*lift
            squash = 0.106*collect+0.148*down-0.051*lift
            tilt = -0.147*collect+0.082*rock-0.176*down
            step = 0.31*rock
            arc = 0.8*walk
            cheer = hold(2.08,2.39,2.68,3.14)
            react = ring(1.97,0.79)
        case .lean:
            let settle = CastBeat.spring(t-0.19,0.94)*(1-ease(2.01,2.65))
            let grip = hold(0.08,0.71,2.01,2.61)
            g.press = hold(0.659,0.767,2.01,2.207)
            g.hit(t-0.71,force: 0.59)
            tilt = -0.181*settle
            turn -= 0.208*settle
            slide.x = 0.139*settle
            thumbs = hold(0.58,0.99,1.92,2.43)
            let blinkHold: Float = leaned && !still ? CastBeat.hold(0.83,1.015,1.64,1.87,idle) : 1
            p.expression.y = (1-p.expression.x)*hold(0.85,1.025,1.56,1.77)*blinkHold
            p.accent.x *= 1-thumbs
            right = Mitt(point: g.crown.matrix(at: sockets.cap).point(sockets.lean),
                         normal: g.crown.rotation.act(V3(0,1,0)),up: V3(1,0,0),grip: .flat,weight: grip,
                         gap: 0.205*hold(0.12,0.53,0.56,0.71)+0.16*hold(2.01,2.16,2.22,2.56),
                         bow: 0.041)
        case .measure:
            // The eyes track the waterline before the head. Tap that
            // actual level, including very low and full-scale readings.
            let read = hold(0.2,0.7,2.46,3.21)
            let tip = hold(0.49,1.18,2.16,2.84)
            let tap = hold(1.61,1.798,1.914,2.17)
            let dip = hold(2.02,2.255,2.294,2.66)
            if !still { g.amount *= ease(0.27,1.584) }
            g.hit(t-1.797,force: 0.725)
            let level = sockets.reading(g.amount)
            right = Mitt(point: V3(sockets.left.x,level.y,0),normal: V3(-1,0,0),
                         grip: .tap,weight: tip,gap: 0.107*(1-tap),bow: -0.041)
            p.accent.y = (g.amount*1.56-0.973)*gaze
            slide.x = -(0.082+0.087*g.amount)*read
            slide.y = -0.125*read*(1-g.amount)
            turn += 0.083*read
            tilt = -0.102*read
            nod = (0.24-0.265*g.amount)*read+0.21*dip-0.079*ring(2.3,0.64)
            thumbs = hold(2.17,2.53,2.84,3.18)
            p.accent.x *= 1-thumbs
            p.expression.w += 0.29*dip
        case .hug:
            let bring = hold(0.39,1.21,2.01,2.74)
            let squeeze = hold(1.05,1.36,1.77,2.09)
            let approach = hold(0.08,0.74,2.33,2.94)
            let center = hold(0.22,1.12,2.02,2.78)
            let lift = hold(0.12,0.575,2.52,2.956)
            let liftArc = 4*bring*(1-bring)
            p["base"].shift.x += 0.296*center
            g.base += V3(-0.497*bring-0.057*squeeze,0.125*liftArc-0.014*bring+0.042*squeeze,0.601*lift+0.074*liftArc)
            g.angle.z = -0.066*bring+0.052*ring(1.17,0.84)
            g.press = squeeze
            g.hit(t-1.234,force: 0.42)
            g.hit(t-2.735,force: 0.63)
            right = Mitt(point: sockets.right,normal: V3(1,0,0),weight: approach,bow: 0.109)
            left = Mitt(point: sockets.left,normal: V3(-1,0,0),weight: hold(0.59,1.06,2.01,2.56),bow: 0.097)
            p.expression.x = max(p.expression.x,hold(1.02,1.194,1.933,2.131))
            p.expression.w *= 1-0.82*squeeze
            p.accent.x *= 1-bring
            nod = 0.107*squeeze+0.047*ring(1.33,0.638)
            squash = 0.073*squeeze-0.018*liftArc
            tilt = -0.179*squeeze
            turn *= 1-bring
            slide.y = 0.048*liftArc
        case .snow:
            let reach = hold(0.11,0.418,1.598,2.08)
            let lift = hold(0.424,1.038,1.265,1.794)
            let crane = hold(0.725,1.051,1.357,1.696)
            let pause = hold(1.24,1.51,1.96,2.33)
            let duck = hold(0.66,1.04,1.51,1.86)
            let shake = hold(1.91,2.14,2.53,2.92)*(1-releasing)
            let tossed = shake*sin(27*(t-1.996))
            let catchSnow = hold(1.275,1.612,2.046,2.446)
            let pivot = g.at(sockets.left)+V3(-0.06*crane,0.77*lift,0.39*crane)
            g.angle.z = 1.124*crane
            g.hold(sockets.left,at: pivot)
            if !still { g.pour = t-1.061 }
            g.hit(t-1.035,force: 0.84)
            g.hit(t-1.797,force: 0.71)
            right = Mitt(point: sockets.left,normal: V3(-1,0,0),weight: reach,bow: 0.093)
            p.show("powder",catchSnow)
            p["powder"].shift = V3(0.059*tossed,0.051*ring(1.531,0.66)+0.024*shake,0)
            p["powder"].turn.z = -0.089*tossed
            for i in 0...1 {
                let d: Float = i == 0 ? -1 : 1
                let flake = "flake"+String(i)
                let u = clamp((t-2.08-Float(i)*0.137)/0.79)
                p.show(flake,0.96*(1-releasing)*CastBeat.hold(0,0.24,0.65,1,u))
                p[flake].shift = V3(d*(0.87*u-0.439),0.13+0.45*u-1.29*u*u,0.37)
                p[flake].turn.z = d*3*u
            }
            p.expression.x = max(p.expression.x,pause,shake)
            p.accent.y = 0.82*crane
            p.expression.w *= 1-0.68*pause
            squash = 0.107*duck+0.083*pause
            nod = -0.12*crane
            tilt = -0.12*lift+0.112*tossed
            turn += 0.285*tossed
            react = 0.41*tossed+ring(1.44,0.66)
            arc = shake
        case .bump:
            let load = hold(0.13,0.414,0.45,0.7)
            let fist = hold(0.385,0.731,0.825,1.304)
            let follow = hold(0.49,0.805,0.903,1.383)
            g.hit(t-0.727,force: -1.68)
            right = Mitt(point: sockets.left,normal: V3(-1,0,0),weight: fist,bow: 0.10)
            tilt = 0.168*load-0.17*follow+0.054*ring(0.754,0.847)
            slide.x = -0.062*load+0.147*follow
            squash = 0.103*load-0.063*follow
            react = ring(0.73,0.79)
            p.expression.y = (1-p.expression.x)*hold(0.651,0.75,0.97,1.12)
            cheer = hold(0.679,0.968,1.41,1.867)
        case .spin:
            // Palm behind the pivot. The long axis clears the shoulder,
            // and the pivot follows an arc before the turn accelerates.
            let grasp = hold(0.036,0.434,2.64,3.14)
            let wind = hold(0.41,0.69,0.71,1.056)
            let fly = hold(0.486,0.956,2.022,2.613)
            let turnAmount = ease(0.84,2.122)
            let bend = hold(0.27,0.58,0.66,0.97)+hold(2.38,2.62,2.659,3)
            let orbit = sin(CastBeat.tau*turnAmount)
            let hub = g.at(sockets.hub)+V3(0.102*orbit,0.343*fly+0.228*sin(.pi*turnAmount),0.941*fly)
            g.angle.z = 0.314*wind-CastBeat.tau*turnAmount*2-0.114*ring(2.119,0.43)
            g.hold(sockets.hub,at: hub)
            g.hit(t-2.623,force: 1.07)
            if t >= 1.281 && t < 1.65 {
                g.glint = hold(1.281,1.382,1.426,1.65)
                g.reflection = ease(1.281,1.65)
            }
            right = Mitt(point: sockets.hub,normal: V3(0,0,-1),up: g.rotation.inverse.act(V3(0,1,0)),
                         weight: grasp,bow: 0.122,scale: 1.03)
            step = sin(2*CastBeat.tau*turnAmount)*fly
            tilt = -0.169*step+0.107*wind
            arc = fly
            squash = 0.094*bend-0.059*abs(step)
            turn += 0.167*step
            slide += V3(-0.078*fly,0.082*step*step,0)
            p.expression.w += 0.389*fly
            react = ring(2.59,0.58)
        case .peek:
            let slideIn = hold(0.19,0.962,2.38,3.056)
            let glance = hold(1.035,1.488,1.895,2.26)
            let tuck = hold(0.37,0.926,2.234,2.92)
            let stay = hold(0.06,0.477,2.93,3.282)
            g.base += V3(-0.649*slideIn,0,0.729*stay)
            g.floor = g.base
            g.angle.z = -0.046*glance
            right = Mitt(point: sockets.right,normal: V3(1,0,0),weight: hold(0.478,1.021,2.245,2.824))
            p["base"].shift.x += 0.624*slideIn
            slide.x = -0.527*glance
            slide.y = 0.123*glance-0.116*tuck
            turn = 0.041*slideIn-0.195*glance
            tilt = 0.215*glance-0.046*ring(1.45,0.84)
            p.accent.x = -0.941*hold(0.831,1.219,1.55,1.856)
            p.expression.y = (1-p.expression.x)*hold(1.416,1.567,1.718,1.882)
            slide.y += 0.043*sin(.pi*slideIn)
        case .slip:
            let skid = hold(0.294,0.692,0.931,1.59)
            let catchIt = hold(0.493,0.809,1.579,2.099)
            let impact = hold(0.723,0.898,0.923,1.317)
            let exhale = hold(1.528,1.848,1.931,2.409)
            g.angle.z = 0.153*skid
            g.hit(t-0.802,force: 1.25)
            right = Mitt(point: sockets.left,normal: V3(-1,0,0),weight: catchIt,bow: 0.051)
            step = -1.49*skid
            arc = skid
            let wobble = ring(1.203,0.88)
            tilt = 0.142*wobble+0.207*skid-0.196*impact+0.044*ring(0.84,0.637)
            slide = V3(-0.062*skid,-0.108*skid,0)
            react = 0.866*ring(0.816,0.828)
            squash = 0.116*impact
            p.expression.z -= 0.827*skid
            p.expression.w += 0.272*skid
            p.expression.x = max(p.expression.x,exhale)
            p.worry(0.577*skid,weight: skid)
            p.show("oops",hold(0.49,0.72,1.317,1.743))
            p["oops"].shift.y = 0.126*ring(0.61,0.68)
        case .nudge: break // A portrait uses the separate neck rig below.
        }
        p["body"].turn += V3(nod,turn,tilt)
        p["body"].shift += slide+V3(0,-0.089*squash,0)
        p["body"].size *= CastBeat.volume(1-squash)
        p["band"].turn.z = 0.019*sin(a*2-0.58)+0.084*react
        p["band"].shift.y = 0.011*sin(a-0.68)+0.056*react
        p.shadowWidth = 1+squash
        for (d,name) in [(Float(-1),"L"),(1,"R")] {
            let lift = max(0,step*d)
            p["thigh"+name].shift += V3(d*lift*0.073,lift*0.137,lift*0.129)
            p["foot"+name].turn += V3(-0.37*lift,0,0.23*d*lift)
            p["cheek"+name].shift.y = 0.012*react+0.004*sin(a-0.34*d)
            let swing = 0.024*sin(a+0.5*d)
            let liftArm = d == 1 ? Float(0) : arc+cheer
            let hand = V3(d*((d > 0 ? 0.524 : 0.737)+swing+0.229*liftArm),0.536+swing+0.723*liftArm+0.321*thumbs,
                          (d > 0 ? 0.428 : 0.324)+0.142*liftArm+0.141*thumbs)
            let elbow = V3(d*((d > 0 ? 0.619 : 0.789)+0.068*liftArm),0.643+0.242*liftArm,0.133)
            p.arm(d,middle: elbow,hand: hand,turn: V3(0.37,-0.42*d,-d*(1.05-0.59*liftArm)),
                  grip: 0.718+0.172*thumbs,thumb: d < 0 ? 0.718*(1-thumbs) : nil)
        }
        switch action {
        case .welcome: p.plant(stride: -0.213)
        case .hug: p.plant(stride: 0.296)
        case .peek: p.plant(stride: 0.624)
        default: break
        }
        p["thumbL"].turn.z -= 0.93*thumbs
        p["thumbL"].size.y += 0.34*thumbs
        if let right { right.apply(1,hands,g,&p) }
        if let left { left.apply(-1,hands,g,&p) }
        if still { g.glint = 0 }
        p.prop = g.companion(clock)
        return p
    }

    // Stagger the steps across the hip's travel. The supporting shoe
    // stays in world space until the other one has accepted the weight.
    private mutating func plant(stride: Float) {
        let u = clamp((self["base"].shift.x+0.414)/stride)
        for (d,name) in [(Float(-1),"L"),(1,"R")] {
            let ahead = d*stride > 0
            let portion = ahead ? CastBeat.ease(0,0.5,u) : CastBeat.ease(0.5,1,u)
            let lift = 4*portion*(1-portion)
            let offset = stride*(portion-u)
            let thigh = "thigh"+name, shoe = "foot"+name
            let pivot = V3(0.23*d,0.491,0.023)
            let ankle = V3(0.334*d,0.146,0.04)
            self[thigh].shift = V3(0.47*offset,0.072*lift,0.079*lift)
            self[thigh].turn.z = 1.39*offset
            self[shoe].shift = self[thigh].matrix(at: pivot).inverse
                .point(ankle+V3(offset,0.119*lift,0.092*lift))-ankle
            self[shoe].turn = V3(-0.266*lift,0.189*d,0.127*lift*d-1.39*offset)
        }
    }
}

extension CastProp {
    static func portrait(_ sockets: GaugeSockets, at t: Float, fill: Float, still: Bool) -> Self {
        var g = Ruler(rig: sockets,amount: fill)
        g.base = V3(0.968,0,0.722)
        g.floor = g.base
        g.size = 0.562
        g.bank = 0.66
        if !still { g.hit(t-1.29) }
        return g.companion(t)
    }
}
