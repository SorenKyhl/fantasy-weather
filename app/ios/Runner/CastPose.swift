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

    func matrix(at p: V3) -> CastMatrix {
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
                let deformation = part.matrix(at: node.pivot)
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
    static func object(_ bones: [CastMesh.Joint], fill: Float, at time: Float, still: Bool) -> Self {
        var pose = Self()
        let h = min(max(fill,0),1)
        pose.detail.x = h
        pose.accent.w = 1
        if let bottom = bones.first(where: { $0.name == "fill" }),
           let cap = bones.first(where: { $0.name == "level" }) {
            let length = cap.pivot.y-bottom.pivot.y
            pose["fill"].size = h > 0 ? V3(1,h,1) : .zero
            pose["level"].shift.y = length*(h-1)
            if h <= 0 { pose["level"].size = .zero }
            // Splash follows the meniscus and folds away at the rim.
            let room = min(1,min((1-h)*2.31,h*9))
            let fold = room*room*(3-2*room)
            let ripple: Float = still ? 1 : 0.936+0.064*cos(4.25*time)
            pose["splash"].size = V3(fold,ripple*fold,fold)
        }
        guard !still else { return pose }
        if bones.contains(where: { $0.name == "portrait" }) {
            pose.nod(at: time)
            return pose
        }
        for joint in bones {
            let key = joint.name
            if key == "wheel" {
                pose[key].turn.z = -.pi*time/12
            } else if key == "storm" {
                pose[key].shift = V3(0.019*sin(1.3*time),0.009*sin(1.57*time),0)
            } else if key == "ferry" {
                pose[key].shift = V3(0.056*sin(1.3*time),0.004*sin(3.14*time),0)
                pose[key].turn.z = 0.021*sin(2.7*time)
            } else if key == "tram" {
                pose[key].shift = V3(0.072*sin(1.34*time),0,0)
            } else if key == "streetcar" {
                let travel = 0.087*sin(1.34*time)
                pose[key].shift = V3(cos(34*radians)*travel,0,-sin(34*radians)*travel)
            } else if key == "palm" {
                pose[key].turn.z = 0.035*sin(1.65*time)
            } else if key == "bison" {
                pose[key].turn.z = 0.079*sin(1.64*time)
            } else if key == "sunset" {
                pose[key].shift.y = 0.016*sin(1.2*time)
            } else if key.hasPrefix("flake") {
                let a = 1.68*time+5*joint.pivot.y
                pose[key].turn.z = 0.115*sin(a)
                pose[key].shift.y = 0.021*cos(a)
            } else if key.hasPrefix("drip") {
                let a = 2.57*time+8*joint.pivot.x
                pose[key].shift.y = 0.019*sin(a)
                pose[key].size.y = 1+0.047*cos(a)
            } else if key == "sun" {
                pose[key].turn.z = 0.115*sin(1.4*time)
            }
        }
        return pose
    }

    /// Four seconds of breathing and a glance, with a small delayed
    /// response in the hair. The neck pivot leaves the base planted.
    private mutating func nod(at t: Float) {
        let a = t * (.pi / 2)
        let lean = sin(a), tip = sin(2*a)
        self["portrait"].turn = V3(0.018*tip,0.103*lean,0.029*tip)
        self["portrait"].shift.y = 0.009*(1-cos(a))
        self["crest"].turn.z = 0.041*sin(2*a-0.42)
        self["crest"].turn.x = 0.026*sin(a-0.53)
        self["umbrella"].turn.z = 0.024*sin(a-0.33)
        let time = t.truncatingRemainder(dividingBy: 4)
        // A smooth half-cosine closes the pupil for one brief instant.
        let blink = 0.5+0.5*cos(.pi*min(1,abs(time-1.4)/0.106))
        expression.x = blink
        let size = V3(1,1-0.91*blink,1-0.45*blink)
        self["blink0"].size = size
        self["blink1"].size = size
    }
}
