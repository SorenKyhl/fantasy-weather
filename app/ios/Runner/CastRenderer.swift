import Foundation
import MetalKit
import simd

struct CastFrame {
    var model: CastMatrix
    var expression = V4.zero
    var mesh = V4.zero
    var bake = V4.zero
}

/// Immutable geometry. One skinned draw shares the planet's linear
/// color, depth test and post pass. No Flutter messages on display ticks.
final class CastFigure {
    let mesh: CastMesh
    private let pipeline: MTLRenderPipelineState
    private let vertices, indices: MTLBuffer
    private let morphs: MTLBuffer?

    init(device: MTLDevice, library: MTLLibrary, mesh: CastMesh, baked: Bool) throws {
        func buffer(_ data: Data) throws -> MTLBuffer {
            guard let b = data.withUnsafeBytes({ raw in
                raw.baseAddress.flatMap { device.makeBuffer(bytes: $0,length: data.count,options: .storageModeShared) }
            }) else { throw CastMesh.Failure.resources }
            return b
        }
        self.mesh = mesh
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
        descriptor.fragmentFunction = library.makeFunction(name: "castFragment")
        pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
    }

    func encode(_ encoder: MTLRenderCommandEncoder, frame: CastFrame, bones: [CastMatrix]) {
        var parameters = frame
        parameters.mesh.x = Float(mesh.count)
        parameters.mesh.y = Float(mesh.shapes.count)
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(vertices,offset: 0,index: 1)
        encoder.setVertexBytes(&parameters,length: MemoryLayout<CastFrame>.stride,index: 2)
        if !bones.isEmpty {
            encoder.setVertexBytes(bones,length: bones.count*MemoryLayout<CastMatrix>.stride,index: 3)
            encoder.setVertexBuffer(morphs ?? vertices,offset: 0,index: 4)
        }
        encoder.setFragmentBytes(&parameters,length: MemoryLayout<CastFrame>.stride,index: 5)
        encoder.drawIndexedPrimitives(type: .triangle,indexCount: mesh.indices.count/2,indexType: .uint16,
                                      indexBuffer: indices,indexBufferOffset: 0)
    }
}
