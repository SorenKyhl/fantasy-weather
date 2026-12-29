#if targetEnvironment(simulator)
import Foundation
import MetalKit
import simd
import SceneKit

/// The comparison runs only on the simulator. The temporary mesh and
/// baked frames are neither Flutter assets nor part of a signed release.
final class CastStudy {
    enum Route: String { case off, skin, vat, scene }
    private let figure: CastFigure?
    private let animation: VertexClips?
    private let scene: SceneLayer?
    private let time: Float?
    private var state = CastFrame(model: matrix_identity_float4x4)
    private var bones: [CastMatrix] = []
    var visible: Bool { figure != nil || scene != nil }

    init?(device: MTLDevice, library: MTLLibrary) throws {
        let env = ProcessInfo.processInfo.environment
        guard let route = Route(rawValue: env["GLOBE_CAST_ROUTE"] ?? "") else { return nil }
        time = Float(env["GLOBE_CAST_TIME"] ?? "")
        guard route != .off else {
            figure = nil
            animation = nil
            scene = nil
            print("Cast route off")
            return
        }
        let url = FileManager.default.urls(for: .cachesDirectory,in: .userDomainMask)[0]
            .appendingPathComponent("cast-study.glb")
        let data = try Data(contentsOf: url)
        let mesh = try CastMesh(glb: data)
        figure = route == .scene ? nil : try CastFigure(device: device, library: library,
                                                        mesh: mesh, baked: route == .vat)
        animation = route == .vat ? try VertexClips(device: device, mesh: mesh) : nil
        scene = route == .scene ? try SceneLayer(device: device,library: library,mesh: mesh) : nil
        print("Cast route \(route.rawValue), \(data.count) glb bytes, \(mesh.count) vertices, \(mesh.indices.count/6) triangles")
    }

    func prepare(_ command: MTLCommandBuffer, view: Projection, seconds: Float, sun: V3) {
        guard visible else { return }
        let t = time ?? seconds
        let short = min(view.size.x,view.size.y)
        let anchor = V2(view.size.x*0.49,view.size.y*0.5-short*0.445)
        let height = short*0.454
        let place = CastPlacement(in: view,anchor: anchor,height: height)
        state = CastFrame(model: place.model)
        state.mesh.z = t
        if let animation {
            state.bake = animation.samples(t)
        } else if let figure {
            bones = CastPose.wave(t).matrices(figure.joints)
        } else if let scene {
            scene.render(command,view: view,place: place,time: t,sun: sun)
        }
    }

    func encode(_ encoder: MTLRenderCommandEncoder) {
        animation?.bind(encoder)
        figure?.encode(encoder,frame: state,bones: bones)
        scene?.encode(encoder)
    }
}

/// Bake the exact same rig in memory, before the warm-up. At run time
/// both attributes come entirely from interpolated half-float texels.
private final class VertexClips {
    private let motion, normals: MTLTexture
    private static let slices = 48
    private static let width = 1024

    init(device: MTLDevice, mesh: CastMesh) throws {
        let width = Self.width
        let rows = (mesh.count+width-1)/width
        func texture() throws -> MTLTexture {
            let spec = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float,
                        width: width,height: rows,mipmapped: false)
            spec.textureType = .type2DArray
            spec.storageMode = .shared
            spec.arrayLength = VertexClips.slices
            spec.usage = .shaderRead
            guard let t = device.makeTexture(descriptor: spec) else { throw CastMesh.Failure.resources }
            return t
        }
        motion = try texture()
        normals = try texture()
        let bytes = width*8
        let area = MTLRegionMake2D(0,0,width,rows)
        func store(_ tex: MTLTexture, _ values: [SIMD4<Float16>], _ frame: Int) {
            values.withUnsafeBytes { data in
                tex.replace(region: area,mipmapLevel: 0,slice: frame,withBytes: data.baseAddress!,
                            bytesPerRow: bytes,bytesPerImage: bytes*rows)
            }
        }
        var p = [SIMD4<Float16>](repeating: .zero,count: width*rows)
        var n = p
        mesh.vertices.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            for index in 0..<Self.slices {
                let bones = CastPose.wave(Float(index)/24).matrices(mesh.joints)
                for i in 0..<mesh.count {
                    let at = i*CastMesh.stride
                    func vector(_ offset: Int, _ last: Float) -> V4 {
                        let v = raw.loadUnaligned(fromByteOffset: at+offset,as: V4.self)
                        return V4(v.x,v.y,v.z,last)
                    }
                    var xyz = V4.zero, axis = V4.zero
                    for j in 0..<4 where raw[at+36+j] > 0 {
                        let weight = Float(raw[at+36+j])/255
                        let matrix = bones[Int(raw[at+32+j])]
                        xyz += weight*(matrix*vector(0,1))
                        axis += weight*(matrix*vector(12,0))
                    }
                    p[i] = SIMD4<Float16>(xyz)
                    n[i] = SIMD4<Float16>(axis)
                }
                store(motion,p,index)
                store(normals,n,index)
            }
        }
        print("Cast VAT \(2*bytes*rows*Self.slices) bytes without padding")
    }

    func samples(_ t: Float) -> V4 {
        let frame = max(0,t*24).truncatingRemainder(dividingBy: Float(Self.slices))
        let i = Int(frame)
        return V4(Float(i),Float((i+1)%Self.slices),frame-Float(i),Float(Self.width))
    }

    func bind(_ encoder: MTLRenderCommandEncoder) {
        encoder.setVertexTexture(motion,index: 4)
        encoder.setVertexTexture(normals,index: 5)
    }
}

/// A cropped transparent SceneKit layer. Give it the same eye, a shifted
/// principal point and the same bones. Its separate depth must be converted
/// to the planet's infinite-far convention at composite time.
private final class SceneLayer {
    let scene = SCNScene()
    let renderer: SCNRenderer
    let viewNode = SCNNode()
    let rig = SCNNode()
    let bones: [SCNNode]
    let mesh: CastMesh
    let key = SCNNode(), fill = SCNNode(), sun = SCNNode()
    let color, depth: MTLTexture
    let compose: MTLRenderPipelineState
    var bounds = V4.zero
    private static let side = 824

    init(device: MTLDevice, library: MTLLibrary, mesh: CastMesh) throws {
        renderer = SCNRenderer(device: device, options: nil)
        self.mesh = mesh
        bones = mesh.joints.map { _ in SCNNode() }
        func texture(_ format: MTLPixelFormat) throws -> MTLTexture {
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format,width: SceneLayer.side,
                        height: SceneLayer.side,mipmapped: false)
            desc.usage = [.renderTarget,.shaderRead]
            desc.storageMode = .private
            guard let t = device.makeTexture(descriptor: desc) else { throw CastMesh.Failure.resources }
            return t
        }
        color = try texture(.rgba16Float)
        depth = try texture(.depth32Float)
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = library.makeFunction(name: "castLayerVertex")
        desc.fragmentFunction = library.makeFunction(name: "castLayerFragment")
        desc.colorAttachments[0].pixelFormat = .rgba16Float
        desc.depthAttachmentPixelFormat = .depth32Float
        compose = try device.makeRenderPipelineState(descriptor: desc)

        let root = scene.rootNode
        viewNode.camera = SCNCamera()
        root.addChildNode(viewNode)
        root.addChildNode(rig)
        renderer.scene = scene
        renderer.pointOfView = viewNode
        renderer.autoenablesDefaultLighting = false
        renderer.usesReverseZ = false
        scene.background.contents = UIColor.clear
        let ambient = SCNNode()
        for (node,type,intensity) in [(ambient,SCNLight.LightType.ambient,298),(key,.directional,1630),
                                      (fill,.directional,630),(sun,.directional,380)] {
            let light = SCNLight()
            light.type = type
            light.intensity = CGFloat(intensity)
            node.light = light
            root.addChildNode(node)
        }

        func source(_ semantic: SCNGeometrySource.Semantic, _ offset: Int) -> SCNGeometrySource {
            SCNGeometrySource(data: mesh.vertices,semantic: semantic,vectorCount: mesh.count,
                usesFloatComponents: true,componentsPerVector: 3,bytesPerComponent: 4,
                dataOffset: offset,dataStride: CastMesh.stride)
        }
        func attribute(_ semantic: SCNGeometrySource.Semantic, _ offset: Int) -> SCNGeometrySource {
            var floats = [Float]()
            floats.reserveCapacity(mesh.count*4)
            mesh.vertices.withUnsafeBytes { (p: UnsafeRawBufferPointer) in
                for i in 0..<mesh.count {
                    for k in 0..<4 { floats.append(Float(p[i*CastMesh.stride+offset+k])/255) }
                }
            }
            return SCNGeometrySource(data: floats.withUnsafeBytes { Data($0) },semantic: semantic,
                vectorCount: mesh.count,usesFloatComponents: true,componentsPerVector: 4,
                bytesPerComponent: 4,dataOffset: 0,dataStride: 16)
        }
        let part = SCNGeometryElement(data: mesh.indices,primitiveType: .triangles,
                primitiveCount: mesh.indices.count/6,bytesPerIndex: 2)
        let geo = SCNGeometry(sources: [source(.vertex,0),source(.normal,12),attribute(.color,40)],elements: [part])
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = UIColor.white
        material.roughness.contents = 0.32
        material.metalness.contents = 0
        material.isDoubleSided = true
        geo.materials = [material]
        var joints = [UInt16]()
        mesh.vertices.withUnsafeBytes { (p: UnsafeRawBufferPointer) in
            for i in 0..<mesh.count {
                for k in 0..<4 { joints.append(UInt16(p[i*CastMesh.stride+32+k])) }
            }
        }
        let ids = SCNGeometrySource(data: joints.withUnsafeBytes { Data($0) },semantic: .boneIndices,
                        vectorCount: mesh.count,usesFloatComponents: false,componentsPerVector: 4,
                        bytesPerComponent: 2,dataOffset: 0,dataStride: 8)
        let inverse = mesh.joints.map { NSValue(scnMatrix4: SCNMatrix4(castTranslation(-$0.pivot))) }
        let skeleton = SCNNode()
        rig.addChildNode(skeleton)
        for (i,bone) in bones.enumerated() {
            bone.name = mesh.joints[i].name
            bone.simdPosition = mesh.joints[i].pivot
            skeleton.addChildNode(bone)
        }
        let model = SCNNode(geometry: geo)
        model.skinner = SCNSkinner(baseGeometry: geo,bones: bones,boneInverseBindTransforms: inverse,
                                    boneWeights: attribute(.boneWeights,36),boneIndices: ids)
        model.skinner?.skeleton = skeleton
        rig.addChildNode(model)
        print("Cast SceneKit layer \(12*Self.side*Self.side) bytes without padding for color and depth")
    }

    func render(_ cmd: MTLCommandBuffer, view: Projection, place: CastPlacement, time: Float, sun source: V3) {
        let side = Float(Self.side)
        let foot = place.foot
        let delta = foot-V2(side/2,side/2+place.height/2)
        let offset = V2(delta.x.rounded(),delta.y.rounded())
        let center = (view.center-offset)/side
        let focal = 2*view.focal/side
        bounds = V4(offset.x,offset.y,side,side)
        let near: Float = 0.1, far: Float = 9
        let projection = CastMatrix(V4(focal,0,0,0),V4(0,focal,0,0),
            V4(1-2*center.x,2*center.y-1,-(far+near)/(far-near),-1),V4(0,0,-2*near*far/(far-near),0))
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        viewNode.simdTransform = CastMatrix(V4(view.right,0),V4(view.up,0),V4(-view.forward,0),V4(view.eye,1))
        viewNode.camera?.projectionTransform = SCNMatrix4(projection)
        for (node,axis) in [(key,-0.45*view.right+0.76*view.up-0.78*view.forward),
                            (fill,0.89*view.right+0.36*view.up-0.42*view.forward),(sun,source)] {
            node.simdPosition = axis
            node.simdLook(at: .zero)
        }
        rig.simdTransform = place.model
        let transforms = CastPose.wave(time).matrices(mesh.joints)
        for i in bones.indices {
            bones[i].simdTransform = transforms[i]*castTranslation(mesh.joints[i].pivot)
        }
        SCNTransaction.commit()
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = color
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0,0,0,0)
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .store
        let rect = CGRect(x: 0,y: 0,width: Self.side,height: Self.side)
        renderer.render(atTime: Double(time),viewport: rect,commandBuffer: cmd,passDescriptor: pass)
    }

    func encode(_ encoder: MTLRenderCommandEncoder) {
        encoder.setRenderPipelineState(compose)
        encoder.setVertexBytes(&bounds,length: 16,index: 5)
        encoder.setFragmentTexture(color,index: 0)
        encoder.setFragmentTexture(depth,index: 1)
        encoder.drawPrimitives(type: .triangleStrip,vertexStart: 0,vertexCount: 4)
    }
}
#endif
