import simd
import Foundation

typealias CastMatrix = simd_float4x4

func castTranslation(_ t: V3) -> CastMatrix {
    var m = matrix_identity_float4x4
    m.columns.3 = V4(t,1)
    return m
}

struct CastTransform {
    var shift = V3.zero
    var turn = V3.zero
    var size = V3(repeating: 1)
    var axis: simd_quatf?

    var rotation: simd_quatf {
        if let axis { return axis }
        let x = simd_quatf(angle: turn.x, axis: V3(1,0,0))
        let y = simd_quatf(angle: turn.y, axis: V3(0,1,0))
        let z = simd_quatf(angle: turn.z, axis: V3(0,0,1))
        return z*y*x
    }

    func matrix(at p: V3, in basis: simd_float3x3? = nil) -> CastMatrix {
        if let basis {
            if turn == .zero, axis == nil, size == V3(repeating: 1), shift == .zero {
                return matrix_identity_float4x4
            }
            let local = simd_float3x3(rotation) * simd_float3x3(diagonal: size)
            let linear = basis * local * basis.transpose
            let delta = p + basis * shift - linear * p
            return CastMatrix(V4(linear[0],0),V4(linear[1],0),V4(linear[2],0),V4(delta,1))
        }
        let a = CastMatrix(rotation) * CastMatrix(diagonal: V4(size,1))
        return castTranslation(shift+p)*a*castTranslation(-p)
    }
}

/// Each joint rotates around its bind pivot, then inherits its parent's
/// deformation. The result already includes the inverse bind transform.
struct CastPose {
    var joints = [String:CastTransform]()
    var expression = V4.zero
    var detail = V4.zero
    var accent = V4.zero
    var rise: Float = 0        // screen points, welcome drop only
    var shadow: Float = 1
    var shadowWidth: Float = 1
    var light: Float = 0
    var studio: Float?
    var prop: CastProp?
    subscript(_ name: String) -> CastTransform {
        get { joints[name] ?? CastTransform() }
        set { joints[name] = newValue }
    }

    func matrices(_ joints: [CastMesh.Joint]) -> [CastMatrix] {
        var transforms = [CastMatrix]()
        transforms.reserveCapacity(joints.count)
        for node in joints {
            let part = self[node.name]
            if part.size == .zero {
                transforms.append(CastMatrix(diagonal: .zero))
            } else {
                let deformation = part.matrix(at: node.pivot, in: node.motionBasis)
                transforms.append(node.parent.map { transforms[$0]*deformation } ?? deformation)
            }
        }
        return transforms
    }

    static func wave(_ t: Float) -> Self {
        var pose = Self()
        let phase = Float.pi*t
        pose["body"].turn = V3(-0.04,0.13+0.08*cos(phase),0.128+0.045*sin(phase))
        pose["body"].shift.y = 0.03*sin(2*phase)
        pose["band"].turn.z = 0.025*cos(2*phase-0.4)
        pose["armR"].turn.z = 1.33+0.10*cos(4*phase)
        pose["wristR"].turn.z = 1.21+0.29*sin(4*phase)
        pose["handR"].turn.z = 0.62+0.28*sin(4*phase-0.72)
        pose["armL"].turn = V3(-0.12,0.34,0.29)
        pose["wristL"].turn.z = 1.25
        pose["handL"].turn.x = -0.87
        pose["footR"].turn.z = 0.04*sin(2*phase)
        return pose
    }
}

/// Place the feet at the point where the view ray meets the globe. The
/// model is in Earth radii and uses the globe's own perspective projection.
struct CastPlacement {
    let model: CastMatrix
    let focus, toEye: V3
    let unit: Float
    let foot: V2
    let height: Float

    init(in view: Projection, anchor: V2, height: Float) {
        foot = anchor
        self.height = height
        let v = (anchor-view.center)/view.focal
        let ray = normalize(view.forward+v.x*view.right-v.y*view.up)
        let front = max(0.0015,dot(-view.eye,ray))
        let contact = view.hit(anchor) ?? (view.eye + ray*front)
        let depth = max(0.0015,dot(contact-view.eye,view.forward))
        let axis = view.right
        let lift = view.up
        let z = -view.forward
        unit = 0.5*height*depth/view.focal
        focus = contact
        toEye = -ray
        model = CastMatrix(V4(axis*unit,0),V4(lift*unit,0),V4(z*unit,0),V4(contact,1))
    }
}


extension CastPose {
    /// Each gauge stores the span in its bind pivots. Stretch the liquid
    /// around its foot. Translate the separate meniscus without scaling it.
    static func object(_ bones: [CastMesh.Joint], fill: Float, at time: Float, still: Bool,
                       model: String = "", response: CastPulse = .rest) -> Self {
        var pose = Self()
        let h = min(max(fill,0),1)
        pose.detail.x = h
        pose.accent.w = 1
        if bones.contains(where: { $0.name == "cap" }) {
            for node in bones where node.name.hasPrefix("powder") { pose.show(node.name,0) }
        }
        if let bottom = bones.first(where: { $0.name == "fill" }),
           let cap = bones.first(where: { $0.name == "level" }) {
            let length = cap.pivot.y-bottom.pivot.y
            pose["fill"].size = h > 0 ? V3(1,h,1) : .zero
            pose["level"].shift.y = length*(h-1)
            if h <= 0 { pose["level"].size = .zero }
            // Splash follows the meniscus and folds away at the rim.
            let room = min(1,min((1-h)*2.31,h*9))
            let fold = room*room*(3-2*room)
            let ripple: Float = still ? 1 : min(1,0.876+0.091*cos(CastBeat.tau*time/1.25)+0.223*response.flex)
            pose["splash"].size = V3(fold,ripple*fold,fold)
        }
        guard !still else { return pose }
        if bones.contains(where: { $0.name == "portrait" }) {
            pose.glance(model,at: time)
            return pose
        }
        if model.hasSuffix("Gauge") || model == "lightning" {
            pose.instrument(bones,model: model,at: time,hit: response)
            return pose
        }
        if model.hasPrefix("city") {
            pose.city(bones, at: time)
        }
        return pose
    }

    // A six-second loop divides the display clock's 600-second wrap.
    // Keep the silhouette steady. Articulated details lead or lag the body.
    private mutating func city(_ bones: [CastMesh.Joint], at time: Float) {
        let a = CastBeat.tau*time.truncatingRemainder(dividingBy: 6)/6
        let lift = 0.5-0.5*cos(2*a)
        self["base"].turn = V3(0.024*sin(2*a),0.126*sin(a),0.017*sin(2*a))
        self["base"].shift.y = 0.043*lift
        shadow = 0.89-0.12*lift
        shadowWidth = 0.96-0.05*lift
        studio = 0.82*sin(a)
        for part in bones.dropFirst() {
            let key = part.name
            switch key {
            case "nod":
                self[key].turn.z = 0.088*pow(max(0,sin(a)),4)
            case "tail":
                self[key].turn.x = 0.36*sin(3*a)
            case "lookout":
                self[key].turn.y = 0.19*sin(a)
            case "crown", "sprig", "bloom":
                self[key].turn.z = 0.091*sin(2*a-0.42)+0.034*sin(a)
            case "tip0", "tip1":
                self[key].turn.z = 0.069*sin(3*a)*(key == "tip0" ? 1 : -1)
            case "badge":
                self[key].turn.z = 0.093*sin(2*a)
            case "key0", "key1", "key2":
                let index = Float(key.last?.wholeNumberValue ?? 0)
                let push = max(0,sin(3*a-index*1.74))
                self[key].shift.y = -0.084*push*push*push*push
            case "jet", "foam":
                self[key].size.y = 1+0.112*sin(3*a)
                self[key].turn.z = 0.032*sin(2*a)
            case "strum":
                self[key].turn.z = 0.148*sin(4*a)
            case "reel0", "reel1", "disc":
                self[key].turn.z = -a
            case "funnel":
                self[key].turn.y = -a
            case "claw0", "claw1":
                let right = key == "claw1"
                let lift = max(0,sin(2*a+(right ? .pi : 0)))
                self[key].turn.z = (right ? 0.152 : -0.152)*lift*lift
            case "flap0", "flap1":
                self[key].turn.z = (key == "flap1" ? 0.079 : -0.079)*sin(2*a)
            case "pom", "bell":
                self[key].turn.z = 0.17*sin(3*a)
                self[key].shift.y = 0.016*sin(4*a)
            case "lever":
                self[key].turn.x = 0.41*pow(max(0,sin(a)),4)
            case "hub0", "hub1", "hub2", "hub3":
                // Separate suspension on the two axles.
                self[key].shift.y = 0.023*sin(3*a+(part.pivot.x < 0 ? 0 : 0.72))
            case "mic":
                self[key].turn.x = 0.111*sin(2*a)
            case "basket":
                self[key].turn.z = 0.093*sin(a-0.7)
            case "flame":
                self[key].size.y = 1+0.058*sin(4*a)
                self[key].turn.z = 0.087*sin(3*a)
            case "pennant":
                self[key].turn.y = 0.19*sin(4*a)
            case "swing":
                self[key].turn.z = 0.109*sin(2*a)
            case "plow":
                self[key].turn.z = -0.133*lift
            case "lens":
                self[key].shift.z = 0.038*sin(2*a)
            case "shutter":
                self[key].shift.y = -0.071*pow(max(0,sin(2*a)),8)
            case "lantern":
                self[key].turn.y = a
            case "flag":
                self[key].turn.y = 0.13*sin(3*a)
                self[key].turn.z = 0.037*sin(2*a)
            case "ear0", "ear1":
                let twitch = pow(max(0,sin(a+(key == "ear1" ? 0.38 : 0))),8)
                self[key].turn.z = (key == "ear1" ? 0.19 : -0.19)*twitch
            case "nose":
                self[key].shift.y = 0.017*pow(max(0,sin(4*a)),4)
            case "pad":
                self[key].size = V3(repeating: 1+0.043*sin(2*a))
            case "plume", "pollen":
                self[key].turn.z = 0.118*sin(2*a)
            case "wing0", "wing1":
                self[key].turn.y = (key == "wing0" ? 0.361 : -0.361)*sin(4*a)
            case "rays", "crystal":
                self[key].turn.z = 0.162*sin(a)
            case "lift":
                self[key].shift.y = 0.243*pow(max(0,sin(a)),2)
            case "propeller":
                self[key].turn.y = 4*a
            case "fluke":
                self[key].turn.z = -0.249*sin(2*a)
            case "flipper0", "flipper1":
                self[key].turn.z = 0.218*sin(2*a-0.8)
            case "spray":
                self[key].size.y = 0.841+0.249*sin(2*a-1.1)
            case "beam", "rod":
                // The child cancels the beam's rotation. Its pivot rides
                // on the horsehead while the polished rod stays vertical.
                self[key].turn.z = (key == "beam" ? 0.16 : -0.16)*sin(2*a)
            case "husk0", "husk1":
                self[key].turn.z = (key == "husk1" ? 0.067 : -0.067)*sin(2*a-0.24)
            default: break
            }
        }
    }

    private mutating func instrument(_ rig: [CastMesh.Joint], model: String,
                                     at t: Float, hit: CastPulse) {
        let loop: Float
        switch model {
        case "rainGauge": loop = 2.5
        case "heatGauge": loop = 3.75
        case "coldGauge": loop = 5
        case "lightning": loop = 3
        default: loop = 4
        }
        let phase = CastBeat.tau*t.truncatingRemainder(dividingBy: loop)/loop
        let kick = hit.flex
        studio = 0.82*sin(phase)+0.54*kick
        light = hit.glint
        accent.z = hit.reflection
        if model == "lightning" {
            // One broad pulse. Delay the response of the heavy drops.
            let pulse = CastBeat.hold(-0.129,0.028,0.064,0.42,hit.elapsed)*hit.amount
            self["base"].size = CastBeat.volume(1-0.027*kick)
            light = pulse
        }
        if model == "snowGauge" {
            self["cap"].shift.y = 0.038*kick
            self["cap"].turn.z = -0.077*kick
            self["cap"].size = CastBeat.volume(1+0.108*kick)
        }
        if model == "heatGauge" || model == "coldGauge" {
            // Radial flex leaves the liquid's top exactly on its graduation.
            let breadth = 1+0.069*kick
            self["level"].size *= V3(breadth,1,breadth)
        }
        for joint in rig {
            let key = joint.name
            let age = hit.elapsed-0.049*joint.pivot.x
            let lag = hit.amount*CastBeat.ring(age,0.841)
            if key.hasPrefix("flake") {
                let a = phase+5*joint.pivot.y
                self[key].turn.z = 0.151*sin(a)+0.31*lag
                self[key].shift = V3(0.021*sin(2*a),0.034*cos(a)+0.094*lag,0)
            } else if key.hasPrefix("drip") {
                let a = phase+7.7*joint.pivot.x
                self[key].shift.y = 0.024*sin(a)+0.009*cos(2*a)-0.101*lag
                self[key].size = CastBeat.volume(1+0.056*cos(a)+0.218*lag)
                self[key].turn.z = 0.069*sin(a-0.412)
            } else if key == "sun" {
                self[key].turn.z = 0.13*sin(phase)+0.18*lag
                self[key].size = V3(repeating: 1+0.024*sin(2*phase)+0.075*lag)
            }
        }
    }

    // All eight faces return to their original pose and tangent at 4 s.
    // Head accents are in seconds. The eye dart lands before the turn.
    private mutating func glance(_ model: String, at seconds: Float) {
        let t = seconds.truncatingRemainder(dividingBy: 4)
        let a = CastBeat.tau*t/4
        let start, turn, tilt, dip, duration, blink, weight: Float
        switch model {
        case "bearAvatar":    (start,turn,tilt,dip,duration,blink,weight) = (0.19,-0.24,0.118,0.076,0.85,1.36,0.69)
        case "boltAvatar":    (start,turn,tilt,dip,duration,blink,weight) = (0.33,0.29,-0.127,0.121,0.55,0.32,0.49)
        case "cactusAvatar":  (start,turn,tilt,dip,duration,blink,weight) = (0.53,-0.18,0.137,0.061,0.71,1.75,0.89)
        case "dropAvatar":    (start,turn,tilt,dip,duration,blink,weight) = (0.44,0.142,0.096,-0.113,0.63,1.59,0.63)
        case "penguinAvatar": (start,turn,tilt,dip,duration,blink,weight) = (0.21,0.24,0.083,0.143,0.52,1.21,0.53)
        case "snowmanAvatar": (start,turn,tilt,dip,duration,blink,weight) = (0.66,-0.24,0.091,0.083,0.92,1.88,0.74)
        case "sunAvatar":     (start,turn,tilt,dip,duration,blink,weight) = (0.49,0.21,-0.154,-0.086,0.78,2.29,0.62)
        case "yetiAvatar":    (start,turn,tilt,dip,duration,blink,weight) = (0.28,-0.227,-0.083,0.14,0.97,2.54,1.02)
        default:              (start,turn,tilt,dip,duration,blink,weight) = (0.44,0.196,0.091,0.072,0.85,1.40,0.81)
        }
        let eye = CastBeat.hold(start-0.165,start+0.021,1.88+start,2.127+start,t)
        let rise = CastBeat.spring(t-start,duration,waves: 1.259,drag: 6.54)
        let look = rise*(1-CastBeat.ease(start+1.947,start+2.91,t))
        let change = CastBeat.hold(2.43,2.86,2.97,3.93,t)
        let beat = start+0.813
        var nod = CastBeat.hold(beat-0.383*weight,beat,beat+0.082,beat+0.65*weight,t)
        if model == "penguinAvatar" || model == "boltAvatar" {
            nod += 0.71*CastBeat.hold(beat+0.347,beat+0.615,beat+0.668,beat+1.112,t)
        }
        let breath = sin(a-0.38)+0.251*sin(2*a)
        let settle = CastBeat.ring(t-beat-0.022,1.19*weight)
        let follow = CastBeat.ring(t-start-duration*0.23,weight*1.19)
        let late = CastBeat.ring(t-start-2.523,0.739)
        self["portrait"].turn = V3(0.025*sin(2*a)+dip*nod-0.036*settle,
                                   turn*(look-0.323*change)+0.027*sin(a),
                                   tilt*look+0.028*sin(2*a)-0.049*change)
        self["portrait"].shift.y = 0.017*(breath+0.54)-0.031*nod+0.019*settle
        self["portrait"].size = CastBeat.volume(1+0.011*breath-0.016*nod+0.009*settle)
        self["crest"].turn.z = 0.044*sin(2*a-0.47)-0.181*follow+0.104*late
        self["crest"].turn.x = 0.036*sin(a-0.51)+0.139*settle
        self["crest"].shift.y = -0.018*settle
        self["umbrella"].turn.z = 0.027*sin(a-0.37)-0.052*follow+0.047*settle
        self["umbrella"].turn.x = 0.031*sin(2*a-0.52)+0.049*late
        let lid = CastBeat.blink(t,at: blink,width: 0.124+0.079*weight)
        expression.x = lid
        for name in ["blink0","blink1"] {
            self[name].size = V3(1,1-0.917*lid,1-0.45*lid)
            self[name].shift = V3(0.076*turn*(eye-0.29*change),-0.034*dip*eye,0)
        }
        studio = 0.68*sin(a)+0.391*look
        light = (model == "sunAvatar" ? 0.354 : 0.064)*CastBeat.hold(start,start+0.241,start+0.312,start+0.65,t)
    }
}
