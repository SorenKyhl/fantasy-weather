import Foundation
import simd

/// The prop origin is the planting socket. Other attachment points
/// are bind pivots authored in Blender, in the same units as the mesh.
struct GaugeSockets {
    let base, left, right, top, lean, butt, hub, start, end, cap: V3
    let grains: [V3]
    let bones: [CastMesh.Joint]

    init?(_ rig: [CastMesh.Joint]) {
        let p = Dictionary(uniqueKeysWithValues: rig.map { ($0.name,$0.pivot) })
        guard let base = p["base"], let left = p["hand_L"], let right = p["hand_R"],
              let top = p["top"], let lean = p["lean"], let hub = p["hub"],
              let butt = p["butt"], let start = p["fill"], let end = p["level"],
              let cap = p["cap"], p["bank"] != nil, end.y > start.y else { return nil }
        self.base = base
        self.left = left
        self.right = right
        self.top = top
        self.lean = lean
        self.hub = hub
        self.butt = butt
        self.start = start
        self.end = end
        self.cap = cap
        grains = (0..<11).compactMap { p["powder"+String($0)] }
        bones = rig
    }

    func reading(_ amount: Float) -> V3 { start+(end-start)*amount }
}

/// Joints and a transform for a second real mesh, separate from the
/// actor's skeleton. The contact shadow stays on the floor during a lift.
struct CastProp {
    var model: CastTransform
    var joints: [String:CastTransform]
    var value, glint, reflection, shadow: Float
    var floor: V3
    var size: Float
    var matrix: CastMatrix { model.matrix(at: .zero) }
    var pose: CastPose {
        var result = CastPose()
        result.joints = joints
        result.detail.x = value
        result.accent.w = 1
        result.light = glint
        result.accent.z = reflection
        return result
    }

    static func blend(_ a: Self?, _ b: Self?, _ u: Float) -> Self? {
        guard var x = a ?? b, var y = b ?? a else { return nil }
        // Keep the ruler outside the arc of a waving mitt until the
        // actor has stepped aside. Travel with the bank and its shadow.
        // A change of grip on an existing ruler never moves this origin.
        func parked(_ p: Self) -> Self {
            var q = p
            q.model.shift.x += 0.51
            q.floor.x += 0.51
            q.model.size = .zero
            q.shadow = 0
            return q
        }
        if a == nil { x = parked(x) }
        if b == nil { y = parked(y) }
        x.model = x.model.blended(to: y.model,u)
        guard x.model.size.x > 0.00001 else { return nil }
        x.joints = CastTransform.blend(x.joints,y.joints,u)
        x.value = clamp(x.value+u*(y.value-x.value))
        x.glint = clamp(x.glint+u*(y.glint-x.glint))
        x.reflection = clamp(x.reflection+u*(y.reflection-x.reflection))
        x.shadow = clamp(x.shadow+u*(y.shadow-x.shadow))
        x.size += u*(y.size-x.size)
        x.floor += u*(y.floor-x.floor)
        return x
    }
}

enum CastGrip: CaseIterable {
    case clasp, tap, flat
    var bend: Float {
        switch self { case .clasp: return 0.82; case .tap: return 0.97; case .flat: return 0.16 }
    }
    var pointing: Float? { self == .tap ? 0 : nil }
    var axis: V3 { self == .tap ? V3(0,1,0) : V3(0,0,1) }
}

/// Compute the supporting vertex of the real skinned mitt once, off the
/// display thread. The same vertex stays on the socket throughout a grip.
/// This accounts for the thumb and the curled fingers as well as the palm.
struct CastHands {
    let body: V3
    private var contacts: [CastGrip:[V3]] = [:]

    init?(_ mesh: CastMesh) {
        guard let center = mesh.joints.first(where: { $0.name == "body" }) else { return nil }
        body = center.pivot
        for grip in CastGrip.allCases {
            var pair = [V3]()
            for (index,side) in ["L","R"].enumerated() {
                guard let palm = mesh.joints.firstIndex(where: { $0.name == "hand"+side }) else { return nil }
                let d: Float = index == 0 ? -1 : 1
                let pivot = mesh.joints[palm].pivot
                var bind = CastPose()
                bind.arm(d,middle: pivot+V3(0,0.22,0.05),hand: pivot,turn: .zero,
                         grip: grip.bend,index: grip.pointing)
                let bones = bind.matrices(mesh.joints)
                // The fan and the snow catches also follow the palm,
                // but never determine where the skin touches a socket.
                let skin = Set(mesh.joints.indices.filter { j in
                    ["hand","index","fingers","thumb"].contains { mesh.joints[j].name == $0+side }
                })
                var hit = V3.zero
                mesh.vertices.withUnsafeBytes { (v: UnsafeRawBufferPointer) in
                    for k in stride(from: 0,to: v.count,by: CastMesh.stride) {
                        let j = Int(v[k+32])
                        guard skin.contains(j) else { continue }
                        var p = v.loadUnaligned(fromByteOffset: k,as: V4.self)
                        p.w = 1
                        let q = bones[j]*p
                        let point = V3(q.x,q.y,q.z)-pivot
                        if dot(point,grip.axis) > dot(hit,grip.axis) { hit = point }
                    }
                }
                guard dot(hit,grip.axis) > 0.05 else { return nil }
                pair.append(hit)
            }
            contacts[grip] = pair
        }
    }

    func contact(_ grip: CastGrip, _ direction: Float) -> V3 {
        contacts[grip]![direction < 0 ? 0 : 1]
    }
}

extension CastMatrix {
    func point(_ p: V3) -> V3 {
        let q = self*V4(p,1)
        return V3(q.x,q.y,q.z)
    }

    func vector(_ p: V3) -> V3 {
        let q = self*V4(p,0)
        return V3(q.x,q.y,q.z)
    }
}

extension CastPose {
    /// Inverse kinematics in the torso's non-uniformly scaled frame.
    /// The contact normal transforms as a covector. Tangent alignment
    /// controls the wrist roll. A moving pole bends the sleeve outwards.
    mutating func reach(_ side: Float, hands: CastHands, grip: CastGrip,
                        point: V3, normal: V3, tangent: V3, weight: Float,
                        clearance: Float = 0, elbow: Float = 0, scale: Float = 1) {
        guard weight > 0 else { return }
        let name = side < 0 ? "L" : "R"
        let parent = self["base"].matrix(at: .zero)*self["body"].matrix(at: hands.body)
        let local = parent.inverse
        let inward = normalize(parent.transpose.vector(-normal))
        let crosswise = normalize(cross(local.vector(tangent),inward))
        let up = cross(inward,crosswise)
        let orientation = grip == .tap
            ? simd_quatf(simd_float3x3(crosswise,inward,-up))
            : simd_quatf(simd_float3x3(crosswise,up,inward))
        let offset = orientation.act(hands.contact(grip,side)*scale)
        let socket = local.point(point+normal*clearance)
        let end = socket-offset
        let joint = "hand"+name
        let original = self[joint]
        let shoulder = V3(0.54*side,0.866,0.094)
        let bind = V3(0.54*side,0.414,0.094)
        let lift = 4*weight*(1-weight)
        // Approach each face from its free half space. A raised elbow
        // travels *above* the cap, a pointing finger comes around the
        // front, and the far grip threads behind the ruler.
        let path, pole: V3
        if grip == .flat {
            path = V3(-0.028,0.493,0.386)
            pole = V3(-0.174,0.227+elbow,0.109)
        } else if grip == .tap {
            path = V3(-0.052,-0.04,0.139)
            pole = V3(-0.033,elbow-0.053,0.086)
        } else if abs(normal.z) > 0.8 {
            path = V3(0.03,0.082,-0.316)
            pole = V3(-0.031,-0.062+elbow,-0.095)
        } else if normal.x*side > 0.8 {
            path = V3(0.245*side,0.038,-0.489)
            pole = V3(0.24*side,elbow-0.16,-0.306)
        } else {
            path = V3(-0.102,0.065,0.078)
            pole = normal*0.042+V3(0,elbow-0.107,0.051)
        }
        let palm = bind+original.shift+weight*(end-bind-original.shift)+local.vector(path*lift)
        // Blend the elbow target before constructing the curve, never
        // the seven solved joint rotations. Switching the shorter arc at
        // 180° would twist a sleeve and leave a gap behind the wrist.
        let oldMid = self["arm"+name+"3"].shift + (shoulder+bind)*0.5
        let oldPole = oldMid-(shoulder+bind+original.shift)*0.5
        let middle = (shoulder+palm)*0.5 + oldPole*(1-weight)+local.vector(pole)*weight
        let parts = ["fingers"+name,"index"+name,"thumb"+name]
        let saved = parts.map { self[$0] }
        arm(side,middle: middle,hand: palm,turn: .zero,grip: grip.bend,index: grip.pointing)
        self[joint].axis = simd_slerp(original.rotation,orientation,weight)
        self[joint].size = original.size+(V3(repeating: scale)-original.size)*weight
        if weight < 1 {
            for (key,before) in zip(parts,saved) {
                self[key] = before.blended(to: self[key],weight)
            }
        }
    }
}
