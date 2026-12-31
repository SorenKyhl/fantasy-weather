// The silhouettes are centred in a two-unit square. Wide toys sit above
// zero. Compute support on the original mesh, so a heel, hoof or rolling
// die keeps its own floor. All of this runs only in the authoring pass.
import Foundation
import simd

struct ToyFloor {
    let bones: [CastMesh.Joint]
    let solids: [[V4]]
    let rest: Float

    init(_ mesh: CastMesh) {
        bones = mesh.joints
        var points = [[V4]](repeating: [], count: bones.count)
        var low = Float.infinity
        mesh.vertices.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            for i in stride(from: 0,to: bytes.count,by: CastMesh.stride) {
                precondition(bytes[i+36] == 255, "City joints must be rigid")
                var p = bytes.loadUnaligned(fromByteOffset: i,as: V4.self)
                p.w = 1
                points[Int(bytes[i+32])].append(p)
                low = min(low,p.y)
            }
        }
        solids = points
        rest = low
    }

    func bottom(_ p: CastPose) -> Float {
        let m = p.matrices(bones)
        var low = Float.infinity
        for i in m.indices {
            let row = m[i].transpose.columns.1
            for v in solids[i] { low = min(low,dot(row,v)) }
        }
        return low
    }

    func plant(_ pose: CastPose, over foot: V3, lift: Float) -> CastPose {
        var p = pose
        let joint = p["base"]
        let carry = joint.rotation.act(joint.size*foot)
        p["base"].shift.x += foot.x-carry.x
        p["base"].shift.z += foot.z-carry.z
        p["base"].shift.y = 0
        p["base"].shift.y = rest-bottom(p)+lift
        return p
    }
}
