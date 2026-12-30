import Foundation
import MetalKit
import simd

struct CastFrame {
    var model: CastMatrix
    var expression = V4.zero
    var mesh = V4.zero
    var bake = V4.zero
    var detail = V4.zero // fill, heat, snow, rain
    var accent = V4.zero // gaze x and y, score clock, reserved
}

/// Immutable geometry. Share the planet's linear color, depth and post
/// pass. Only a transparent outer shell needs a second draw.
final class CastFigure {
    // Only the bind hierarchy survives on the CPU. Geometry and facial
    // deltas live in shared Metal buffers once the package leaves scope.
    let joints: [CastMesh.Joint]
    let triangles: Int
    let hands: CastHands?
    let sockets: GaugeSockets?
    private let count, shapeCount: Int
    private let pipeline: MTLRenderPipelineState
    private let glass: MTLRenderPipelineState?
    private let opaqueCount: Int
    private let vertices, indices: MTLBuffer
    private let morphs: MTLBuffer?
    private let albedo, surface: MTLTexture?

    init(device: MTLDevice, library: MTLLibrary, mesh: CastMesh, baked: Bool = false,
         asset: CastAsset? = nil) throws {
        func buffer(_ data: Data) throws -> MTLBuffer {
            guard let b = data.withUnsafeBytes({ raw in
                raw.baseAddress.flatMap { device.makeBuffer(bytes: $0,length: data.count,options: .storageModeShared) }
            }) else { throw CastMesh.Failure.resources }
            return b
        }
        joints = mesh.joints
        hands = CastHands(mesh)
        sockets = GaugeSockets(joints)
        triangles = mesh.indices.count/6
        count = mesh.count
        shapeCount = mesh.shapes.count
        albedo = asset?.albedo
        surface = asset?.surface
        vertices = try buffer(mesh.vertices)
        indices = try buffer(mesh.indices)
        morphs = mesh.deltas.isEmpty ? nil : try buffer(mesh.deltas)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = baked ? "Baked cast" : "Skinned cast"
        descriptor.colorAttachments[0].pixelFormat = .rgba16Float
        descriptor.depthAttachmentPixelFormat = .depth32Float
        let options = MTLFunctionConstantValues()
        var vat = baked
        options.setConstantValue(&vat,type: .bool,index: 8)
        descriptor.vertexFunction = try library.makeFunction(name: "castVertex",constantValues: options)
        descriptor.fragmentFunction = library.makeFunction(name: asset == nil ? "castFragment" : "vinylFragment")
        pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        opaqueCount = (triangles-mesh.glassTriangles)*3
        if mesh.glassTriangles > 0 {
            let layer = descriptor.colorAttachments[0]!
            layer.isBlendingEnabled = true
            layer.writeMask = [.red,.green,.blue] // keep emission underneath
            layer.sourceRGBBlendFactor = .sourceAlpha
            layer.destinationRGBBlendFactor = .oneMinusSourceAlpha
            descriptor.label = "Cast clear shell"
            glass = try device.makeRenderPipelineState(descriptor: descriptor)
        } else {
            glass = nil
        }
    }

    func encode(_ encoder: MTLRenderCommandEncoder, frame: CastFrame, bones: [CastMatrix]) {
        var parameters = frame
        parameters.mesh.x = Float(count)
        parameters.mesh.y = Float(shapeCount)
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(vertices,offset: 0,index: 1)
        encoder.setVertexBytes(&parameters,length: MemoryLayout<CastFrame>.stride,index: 2)
        if !bones.isEmpty {
            encoder.setVertexBytes(bones,length: bones.count*MemoryLayout<CastMatrix>.stride,index: 3)
            encoder.setVertexBuffer(morphs ?? vertices,offset: 0,index: 4)
        }
        if let albedo, let surface {
            encoder.setFragmentTexture(albedo,index: 9)
            encoder.setFragmentTexture(surface,index: 10)
        }
        encoder.setFragmentBytes(&parameters,length: MemoryLayout<CastFrame>.stride,index: 5)
        encoder.drawIndexedPrimitives(type: .triangle,indexCount: opaqueCount,indexType: .uint16,
                                      indexBuffer: indices,indexBufferOffset: 0)
        if let glass {
            encoder.setRenderPipelineState(glass)
            encoder.drawIndexedPrimitives(type: .triangle,indexCount: triangles*3-opaqueCount,
                                          indexType: .uint16,indexBuffer: indices,indexBufferOffset: opaqueCount*2)
        }
    }
}
