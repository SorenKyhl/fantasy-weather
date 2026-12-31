// macOS tool. Use the iOS skin, camera math, materials and bloom to
// render reproducible turntables without a recording of the user's screen.
import Foundation
import simd
import MetalKit

@main enum Studio {
    /// Match the color sampled at the corners of an opaque portrait.
    /// Undo the final Earth exposure, ACES curve and sRGB encoding here.
    static func backplate(_ hex: String?) -> MTLClearColor {
        guard let text = hex, text.count == 6, let color = UInt32(text,radix: 16)
        else { return MTLClearColorMake(0.002,0.004,0.012,0) }
        func channel(_ offset: Int) -> Double {
            let value = Double((color >> offset) & 255)/255
            let y = value <= 0.04045 ? value/12.92 : pow((value+0.055)/1.055,2.4)
            let a = 2.51-2.43*y, b = 0.03-0.59*y
            return (sqrt(b*b+4*a*0.14*y)-b)/(2*a*1.35)
        }
        return MTLClearColorMake(channel(16),channel(8),channel(0),0)
    }

    static func main() throws {
        let cli = CommandLine.arguments
        let env = ProcessInfo.processInfo.environment
        precondition(cli.count == 3)
        let background = backplate(env["GROUND"])
        let side = Int(env["SIZE"] ?? "1024")!
        let count = Int(env["FRAMES"] ?? "1")!
        let frameRate = Float(env["FPS"] ?? "30")!
        let spin = env["SPIN"] == "1"
        let start = Float(env["START"] ?? "0")!
        let pitch = Float(env["PITCH"] ?? "0")!*radians
        let reading = Float(env["FILL"] ?? "0.7")!
        let cycle = env["CYCLE"] == "1"
        let celebrate = cycle || env["GLIMMER"] == "1"
        let heading = Float(env["ANGLE"] ?? "0")!*radians
        let diameter = Float(env["SCALE"] ?? "0.396")!
        let position = Float(env["CENTER"] ?? "0.463")!
        let device = MTLCreateSystemDefaultDevice()!
        let queue = device.makeCommandQueue()!
        let source = try ["Earth","Cast"].map {
            try String(contentsOfFile: "assets/shaders/\($0).metal",encoding: .utf8)
        }.joined(separator: "\n")
        let shader = try device.makeLibrary(source: source,options: nil)
        let file = URL(fileURLWithPath: cli[1])
        let asset = try CastAsset(device: device,package: Data(contentsOf: file))
        let figure = try CastFigure(device: device,library: shader,mesh: asset.mesh,asset: asset)
        let actor = file.deletingPathExtension().lastPathComponent
        #if CAST_TAKES
        let take = try env["TAKE"].map { try CastTake(data: Data(contentsOf: URL(fileURLWithPath: $0))) }
        try take?.check(model: actor,bones: figure.joints)
        // Both skins are evaluated on one playhead, in exactly the same
        // space. Never fit the extra object to a second screen anchor.
        let companion = try env["PROP_TAKE"].map { try CastTake(data: Data(contentsOf: URL(fileURLWithPath: $0))) }
        var item: CastFigure?
        if let companion {
            guard let take, take.duration == companion.duration, take.still == companion.still,
                  take.loop == companion.loop, companion.impacts.isEmpty else { throw CastTake.Failure.invalidSheet }
            let other = file.deletingLastPathComponent().appendingPathComponent(companion.rig+".cast")
            let asset = try CastAsset(device: device,package: Data(contentsOf: other))
            try companion.check(model: companion.rig,bones: asset.mesh.joints)
            item = try CastFigure(device: device,library: shader,mesh: asset.mesh,asset: asset)
        }
        let reduced = env["STILL"] == "1"
        let stops = env["STOPS"]?.split(separator: ",").compactMap { Float($0) }
        precondition(stops == nil || stops?.count == count)
        if let report = env["SUMMARY_PATH"] {
            let summary: [String:Any] = ["model":actor, "triangles":figure.triangles,
                                        "vertices":asset.mesh.count, "joints":figure.joints.map(\.name)]
            try JSONSerialization.data(withJSONObject: summary,options: [.sortedKeys])
                .write(to: URL(fileURLWithPath: report))
        }
        #endif
        let clip = CastClip(rawValue: env["CLIP"] ?? "wave")!
        let study = env["STUDY"] == "1"
        let meter = env["RISE"] == "1"
        var player = CastAnimator(clip,at: 0)
        #if ORIGINAL
        var level = CastLevel(reading)
        #else
        player.model = actor
        var level = CastLevel(reading,model: actor)
        #endif
        if meter { level.rise(at: 0.24) }
        #if !ORIGINAL
        let action = env["ACTION"].flatMap(CastInteraction.init(rawValue:))
        var staff: CastFigure?
        if action != nil || clip == .gauge {
            let other = file.deletingLastPathComponent().appendingPathComponent("snowGauge.cast")
            let gauge = try CastAsset(device: device,package: Data(contentsOf: other))
            staff = try CastFigure(device: device,library: shader,mesh: gauge.mesh,asset: gauge)
            player.sockets = staff?.sockets
            player.hands = figure.hands
            if actor.hasSuffix("Avatar") { player.portrait = figure.joints }
            if let action { player.interact(action,at: 0,reduced: false); player.beginPlayback(at: 0) }
        }
        #endif
        func target(_ dim: Int, _ format: MTLPixelFormat, _ mode: MTLStorageMode = .private) -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format,width: dim,height: dim,
                                                            mipmapped: false)
            d.usage = [.shaderRead,.renderTarget]
            d.storageMode = mode
            return device.makeTexture(descriptor: d)!
        }
        // Single-sample coverage for opaque list art. Keep the alpha channel
        // in the HDR pass available for bloom, and resolve the silhouette only
        // after shading. A high-resolution plate supplies edge coverage.
        let coverage = env["OPAQUE_CUTOUT"] == "1"
        let checkFrame = env["TEST_BOUNDS"] == "1"
        let keepDepth = checkFrame || coverage
        let depth = target(side,.depth32Float,keepDepth ? .shared : .private)
        let scene = target(side,.rgba16Float)
        let mask = target(side/4,.rgba16Float)
        let blur = target(side/4,.rgba16Float)
        let output = target(side,.rgba8Unorm_srgb,.shared)
        let glow = target(1,.r8Unorm,.shared)
        var light: UInt8 = 0
        glow.replace(region: MTLRegionMake2D(0,0,1,1),mipmapLevel: 0,withBytes: &light,bytesPerRow: 1)
        let zSpec = MTLDepthStencilDescriptor()
        zSpec.isDepthWriteEnabled = true
        zSpec.depthCompareFunction = .lessEqual
        let test = device.makeDepthStencilState(descriptor: zSpec)!
        func pipeline(_ name: String, _ format: MTLPixelFormat) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = shader.makeFunction(name: "fullscreen")
            d.fragmentFunction = shader.makeFunction(name: name)
            d.colorAttachments[0].pixelFormat = format
            return try device.makeRenderPipelineState(descriptor: d)
        }
        let floorSpec = MTLDepthStencilDescriptor()
        floorSpec.isDepthWriteEnabled = false
        floorSpec.depthCompareFunction = .always
        let floorState = device.makeDepthStencilState(descriptor: floorSpec)!
        let contact = MTLRenderPipelineDescriptor()
        contact.vertexFunction = shader.makeFunction(name: "contactVertex")
        contact.fragmentFunction = shader.makeFunction(name: "contactFragment")
        contact.depthAttachmentPixelFormat = .depth32Float
        let blend = contact.colorAttachments[0]!
        blend.pixelFormat = .rgba16Float
        blend.isBlendingEnabled = true
        blend.writeMask = [.red,.green,.blue]
        blend.sourceRGBBlendFactor = .zero
        blend.destinationRGBBlendFactor = .oneMinusSourceAlpha
        let shadow = try device.makeRenderPipelineState(descriptor: contact)
        let extract = try pipeline("extractBloom",.rgba16Float)
        let horizontal = try pipeline("bloomX",.rgba16Float)
        let vertical = try pipeline("bloomY",.rgba16Float)
        let finish = try pipeline("finish",output.pixelFormat)
        // Column layout matches the 16 float4 fields in Earth.metal.
        let size = Float(side), distance: Float = 14
        var f = [V4](repeating: .zero,count: 16)
        f[0] = V4(size,size,size*diameter*distance,0)
        f[1] = V4(0,0.108,1+distance*0.1,0)
        f[2] = V4(0,0,-1,1)
        f[3].x = 1
        f[4].y = 1
        f[5] = V4(normalize(V3(-0.22,0.69,0.84)),1)
        f[9] = V4(1,0,0,1)
        let baseline = Float(env["FOOT"] ?? "0.891")!
        f[11] = V4(position*size,(baseline-1.08*diameter)*size,0,0)
        #if CAST_SCREEN
        var foot: V2?
        if let x = env["ANCHOR_X"], let y = env["ANCHOR_Y"] { foot = V2(Float(x)!,Float(y)!) }
        let camera = Camera(V2(Float(env["VIEW_W"]!)!,Float(env["VIEW_H"]!)!),
                            Float(env["ANCHOR_H"]!)!,CastModel(rawValue: actor)!,at:foot,
                            card:env["VIEW_CARD"] == "1")
        camera.apply(&f,side:size)
        #endif
        let sink: FileHandle
        if cli[2] == "-" {
            sink = .standardOutput
        } else {
            let url = URL(fileURLWithPath: cli[2])
            FileManager.default.createFile(atPath: url.path,contents: nil)
            sink = try FileHandle(forWritingTo: url)
            try sink.truncate(atOffset: 0)
        }
        var rgba = Data(count: side*side*4)
        for index in 0..<count {
            try autoreleasepool {
                #if CAST_TAKES
                let t = stops?[index] ?? (start+Float(index)/frameRate)
                #else
                let t = start+Float(index)/frameRate
                #endif
                let angle = heading+(spin ? 2*Float.pi*Float(index)/Float(count) : 0)
                let time = spin ? start : t
                let h = cycle ? 0.5-0.5*cos(2*Float.pi*Float(index)/Float(count)) : level.read(Double(time),reduced: false)
                #if ORIGINAL
                let paired = false
                #else
                let paired = staff != nil
                player.value = h
                #endif
                var pose: CastPose
                if actor == "mascot" || paired {
                    pose = player.pose(at: Double(time),reduced: false)
                } else {
                    #if ORIGINAL
                    pose = CastPose.object(figure.joints,fill: h,at: time,still: spin)
                    #else
                    pose = CastPose.object(figure.joints,fill: h,at: time,still: spin,model: actor,
                                           response: level.response(Double(time),reduced: spin))
                    #endif
                }
                #if CAST_TAKES
                if let take {
                    let idle = take.rig == "city" && !reduced ? pose : CastPose()
                    pose = take.sample(time,reduced: reduced,over: idle)
                }
                #endif
                let turn = CastMatrix(simd_quatf(angle: pitch,axis: V3(1,0,0)))
                    * CastMatrix(simd_quatf(angle: angle,axis: V3(0,1,0)))
                    * CastMatrix(diagonal: V4(0.1,0.1,0.1,1))
                var params = CastFrame(model: castTranslation(V3(0,0,1))*turn)
                #if CAST_SCREEN
                params.model = camera.modelTransform
                #endif
                params.expression = pose.expression
                params.mesh.z = t
                if celebrate { params.mesh.w = exp(-powf((t-2.12)/0.13,2)) }
                if study {
                    params.model.columns.3.y += pose.rise * 0.2 / 164
                    #if ORIGINAL
                    if meter { params.mesh.w = ramp(1.44,1.53,t)*(1-ramp(1.54,1.98,t)) }
                    #endif
                }
                #if !ORIGINAL
                params.mesh.z = pose.studio ?? t
                params.mesh.w = max(params.mesh.w,pose.light)
                #endif
                params.detail = pose.detail
                params.accent = pose.accent
                let command = queue.makeCommandBuffer()!
                func encode(_ tex: MTLTexture, geometry: Bool = false) -> MTLRenderCommandEncoder {
                    let pass = MTLRenderPassDescriptor()
                    pass.colorAttachments[0].texture = tex
                    pass.colorAttachments[0].loadAction = geometry ? .clear : .dontCare
                    pass.colorAttachments[0].clearColor = background
                    pass.colorAttachments[0].storeAction = .store
                    if geometry {
                        pass.depthAttachment.texture = depth
                        pass.depthAttachment.loadAction = .clear
                        pass.depthAttachment.clearDepth = 1
                        pass.depthAttachment.storeAction = keepDepth ? .store : .dontCare
                    }
                    let e = command.makeRenderCommandEncoder(descriptor: pass)!
                    e.setFragmentBytes(f,length: f.count*16,index: 0)
                    return e
                }
                let e = encode(scene,geometry: true)
                e.setVertexBytes(f,length: f.count*16,index: 0)
                e.setDepthStencilState(test)
                e.setFragmentTexture(glow,index: 3)
                func shade(_ floor: V3, _ width: Float, _ strength: Float, feet: Bool) {
                    let h = 2*diameter
                    var bounds = V4(position+diameter*floor.x,baseline-diameter*floor.y,h*width,h*0.074)
                    var options = V4(strength,0,feet ? 1 : 0,0)
                    e.setDepthStencilState(floorState)
                    e.setRenderPipelineState(shadow)
                    e.setVertexBytes(&bounds,length: 16,index: 5)
                    e.setFragmentBytes(&options,length: 16,index: 5)
                    e.drawPrimitives(type: .triangleStrip,vertexStart: 0,vertexCount: 4)
                }
                if study {
                    var radius = Float(env["SHADOW"] ?? "0.49")!
                    #if !ORIGINAL
                    radius *= pose.shadowWidth
                    if let prop = pose.prop { shade(prop.floor,0.488*prop.size,prop.shadow,feet: false) }
                    #endif
                    shade(pose["base"].shift*V3(1,0,1),radius,pose.shadow,feet: actor == "mascot")
                }
                e.setDepthStencilState(test)
                #if CAST_TAKES
                if let companion, let item {
                    let prop = companion.sample(time,reduced: reduced)
                    var frame = CastFrame(model: params.model)
                    frame.mesh.z = prop.studio ?? time
                    frame.mesh.w = prop.light
                    frame.expression = prop.expression
                    frame.detail = prop.detail
                    frame.accent = prop.accent
                    item.encode(e,frame: frame,bones: prop.matrices(item.joints))
                }
                #endif
                #if !ORIGINAL
                if let staff, let prop = pose.prop {
                    let parts = prop.pose
                    var frame = CastFrame(model: params.model*prop.matrix)
                    frame.mesh.z = params.mesh.z
                    frame.mesh.w = prop.glint
                    frame.detail = parts.detail
                    frame.accent = parts.accent
                    staff.encode(e,frame: frame,bones: parts.matrices(staff.joints))
                }
                #endif
                figure.encode(e,frame: params,bones: pose.matrices(figure.joints))
                e.endEncoding()
                for (src,dst,program) in [(scene,mask,extract),(mask,blur,horizontal),
                                          (blur,mask,vertical),(scene,output,finish)] {
                    let pass = encode(dst)
                    pass.setRenderPipelineState(program)
                    pass.setFragmentTexture(src,index: 0)
                    if dst === output { pass.setFragmentTexture(mask,index: 1) }
                    pass.drawPrimitives(type: .triangle,vertexStart: 0,vertexCount: 3)
                    pass.endEncoding()
                }
                command.commit()
                command.waitUntilCompleted()
                if let error = command.error { throw error }
                rgba.withUnsafeMutableBytes {
                    output.getBytes($0.baseAddress!,bytesPerRow: side*4,from: MTLRegionMake2D(0,0,side,side),
                                    mipmapLevel: 0)
                }
                if keepDepth {
                    var z = [Float](repeating: 1,count: side*side)
                    depth.getBytes(&z,bytesPerRow: side*4,from: MTLRegionMake2D(0,0,side,side),mipmapLevel: 0)
                    if checkFrame {
                        let edge = (0..<side).contains { i in
                            z[i] < 1 || z[side*(side-1)+i] < 1 || z[side*i] < 1 || z[side*(i+1)-1] < 1
                        }
                        if edge || !z.contains(where: { $0 < 1 }) {
                            let message = "\(actor) \(t)s angle \(angle): empty or cropped Metal frame\n"
                            FileHandle.standardError.write(Data(message.utf8))
                            throw CocoaError(.fileReadCorruptFile)
                        }
                    }
                    if coverage {
                        rgba.withUnsafeMutableBytes { ptr in
                            let pixels = ptr.bindMemory(to: UInt32.self)
                            for i in z.indices {
                                pixels[i] = z[i] < 1 ? pixels[i] | 0xff000000 : 0
                            }
                        }
                    }
                }
                try sink.write(contentsOf: rgba)
            }
        }
        try sink.close()
    }
}
