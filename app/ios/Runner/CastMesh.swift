import Foundation
import simd

/// The builder emits one glTF 2.0 triangle primitive, one translation-only
/// bind hierarchy, and up to four additive facial poses. Reject a different
/// layout before passing any of the file's offsets or indices to Metal.
struct CastMesh {
    enum Failure: Error { case header, layout, geometry, skin, morph, resources }

    struct Joint {
        let name: String
        let parent: Int?
        let pivot: V3
        // Optional authoring axes in mesh space. The glTF bind hierarchy
        // stays translation-only, including for the existing cast models.
        let motionBasis: simd_float3x3?
    }

    static let stride = 48
    let vertices, indices: Data
    let joints: [Joint]
    let shapes: [String]
    let deltas: Data
    let glassTriangles: Int
    var count: Int { vertices.count / Self.stride }

    private struct Document: Decodable {
        struct Asset: Decodable { let version: String }
        struct View: Decodable {
            let buffer, byteLength: Int
            let byteOffset, byteStride: Int?
        }
        struct Accessor: Decodable {
            let bufferView, count, componentType: Int
            let type: String
            let byteOffset: Int?
            let normalized: Bool?
        }
        struct Node: Decodable {
            struct Extras: Decodable { let motionBasis: [Float]? }
            let name: String?
            let children: [Int]?
            let translation: [Float]?
            let extras: Extras?
        }
        struct Skin: Decodable { let joints: [Int]; let inverseBindMatrices: Int }
        struct Mesh: Decodable {
            struct Extras: Decodable {
                let targetNames: [String]
                let glassTriangles: Int?
            }
            struct Part: Decodable {
                let attributes: [String:Int]
                let indices, material: Int
                let targets: [[String:Int]]?
            }
            let primitives: [Part]
            let extras: Extras?
        }
        let asset: Asset
        let bufferViews: [View]
        let accessors: [Accessor]
        let meshes: [Mesh]
        let nodes: [Node]
        let skins: [Skin]
    }

    init(glb: Data) throws {
        let bytes = glb.count
        guard bytes >= 28, bytes <= 24*1024*1024 else { throw Failure.header }
        func word(_ start: Int) -> Int {
            glb.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset: start,as: UInt32.self)) }
        }
        let jsonEnd = 20+word(12)
        let start = jsonEnd+8
        guard word(0) == 0x46546c67, word(4) == 2, word(8) == bytes, word(16) == 0x4e4f534a,
              jsonEnd%4 == 0, start <= bytes, word(jsonEnd+4) == 0x004e4942, word(jsonEnd) == bytes-start
        else { throw Failure.header }
        let doc = try JSONDecoder().decode(Document.self,from: glb.subdata(in: 20..<jsonEnd))
        guard doc.asset.version == "2.0", doc.meshes.count == 1, let mesh = doc.meshes.first,
              mesh.primitives.count == 1, let part = mesh.primitives.first, part.material == 0,
              doc.skins.count == 1, let skin = doc.skins.first,
              (1...60).contains(skin.joints.count), skin.joints == Array(0..<skin.joints.count),
              doc.nodes.count == skin.joints.count+1 else { throw Failure.layout }
        func take(_ index: Int?, _ component: Int, _ type: String, _ stride: Int,
                  _ count: ClosedRange<Int>, offset: Int = 0, normalized: Bool = false) throws -> Range<Int> {
            guard let index, doc.accessors.indices.contains(index) else { throw Failure.layout }
            let a = doc.accessors[index]
            guard count.contains(a.count), a.componentType == component, a.type == type,
                  a.byteOffset ?? 0 == offset, a.normalized ?? false == normalized,
                  doc.bufferViews.indices.contains(a.bufferView) else { throw Failure.layout }
            let v = doc.bufferViews[a.bufferView]
            let base = v.byteOffset ?? 0
            guard v.buffer == 0, base >= 0, base%4 == 0, base <= bytes-start,
                  v.byteStride ?? stride == stride, v.byteLength == stride*a.count,
                  v.byteLength <= bytes-start-base else { throw Failure.layout }
            return (start+base)..<(start+base+v.byteLength)
        }
        let positions = try take(part.attributes["POSITION"],5126,"VEC3",Self.stride,3...65535)
        let n = positions.count/Self.stride
        let layout = [("NORMAL",12),("TEXCOORD_0",24),("JOINTS_0",32),
                      ("WEIGHTS_0",36),("COLOR_0",40),("_SURFACE",44)]
        for (name,offset) in layout {
            let range = try take(part.attributes[name],offset < 32 ? 5126 : 5121,
                                 offset == 12 ? "VEC3" : offset == 24 ? "VEC2" : "VEC4",
                                 Self.stride,n...n,offset: offset,normalized: offset == 36 || offset == 40)
            guard range == positions else { throw Failure.layout }
        }
        let elements = try take(part.indices,5123,"SCALAR",2,3...90000)
        let glass = mesh.extras?.glassTriangles ?? 0
        guard glass >= 0, glass < elements.count/6 else { throw Failure.geometry }
        glassTriangles = glass
        let jointCount = skin.joints.count
        try glb.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            guard elements.count%6 == 0 else { throw Failure.geometry }
            for index in Swift.stride(from: elements.lowerBound, to: elements.upperBound, by: 2) {
                let i = Int(raw.loadUnaligned(fromByteOffset: index,as: UInt16.self))
                guard i < n else { throw Failure.geometry }
                let transparent = raw[positions.lowerBound+Self.stride*i+46] == 27
                guard transparent == (index >= elements.upperBound-glass*6) else { throw Failure.geometry }
            }
            for base in Swift.stride(from: positions.lowerBound, to: positions.upperBound, by: Self.stride) {
                var total = 0
                for k in 0..<4 {
                    guard Int(raw[base+32+k]) < jointCount else { throw Failure.skin }
                    total += Int(raw[base+36+k])
                }
                guard total == 255 else { throw Failure.skin }
            }
        }
        vertices = glb.subdata(in: positions)
        indices = glb.subdata(in: elements)

        let matrices = try take(skin.inverseBindMatrices,5126,"MAT4",64,jointCount...jointCount)
        var parents = [Int?](repeating: nil,count: jointCount)
        var bones: [Joint] = []
        for i in skin.joints {
            let node = doc.nodes[i]
            guard let name = node.name, !bones.contains(where: { $0.name == name }),
                  let t = node.translation, t.count == 3, t.allSatisfy({ $0.isFinite }),
                  i == 0 || parents[i] != nil else { throw Failure.skin }
            for child in node.children ?? [] {
                guard child > i, child < jointCount, parents[child] == nil else { throw Failure.skin }
                parents[child] = i
            }
            let pivot = V3(t[0],t[1],t[2]) + (parents[i].map { bones[$0].pivot } ?? .zero)
            let bind = glb.withUnsafeBytes {
                $0.loadUnaligned(fromByteOffset: matrices.lowerBound + i*64 + 48, as: V4.self)
            }
            guard simd_distance(bind,V4(-pivot,1)) < 0.00001 else { throw Failure.skin }
            var basis: simd_float3x3?
            if let b = node.extras?.motionBasis {
                guard b.count == 9, b.allSatisfy({ $0.isFinite }) else { throw Failure.skin }
                let x = V3(b[0],b[1],b[2]), y = V3(b[3],b[4],b[5]), z = V3(b[6],b[7],b[8])
                guard abs(length_squared(x)-1) < 0.00001, abs(length_squared(y)-1) < 0.00001,
                      abs(dot(x,y)) < 0.00001, distance(cross(x,y),z) < 0.00001
                else { throw Failure.skin }
                basis = simd_float3x3(columns: (x,y,z))
            }
            bones.append(Joint(name: name,parent: parents[i],pivot: pivot,motionBasis: basis))
        }
        joints = bones
        let targets = part.targets ?? []
        let names = mesh.extras?.targetNames ?? []
        guard names.count <= 4, names.count == targets.count, Set(names).count == names.count
        else { throw Failure.morph }
        var data = Data()
        for target in targets {
            let range = try take(target["POSITION"],5126,"VEC3",12,n...n)
            data.append(glb.subdata(in: range))
        }
        shapes = names
        deltas = data
    }
}
