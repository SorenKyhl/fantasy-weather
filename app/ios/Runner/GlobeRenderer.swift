import MetalKit
import simd

private struct FrameUniforms {
    var screen, eye, forward, right, up, sun, surface, clouds, weather, post: V4
    var flash: V4 = .zero
    var geometry, optics: V4

    init(projection p: Projection, pose: Pose, look: Look, now: Date, seconds: Float) {
        func enabled(_ key: String, _ stage: Int = 1) -> Float {
            look.on(key, since: stage) ? 1 : 0
        }
        screen = V4(p.size.x, p.size.y, p.focal, seconds)
        eye = V4(p.eye, 0)
        forward = V4(p.forward, 0)
        right = V4(p.right, 6+pose.longitude*(6/Float.pi))
        up = V4(p.up, 3-pose.latitude*(6/Float.pi))
        sun = V4(sunDirection(at: now), enabled("goes", 4))
        surface = V4(enabled("terrain"), enabled("water"), enabled("night", 2), enabled("atmosphere", 3))
        clouds = V4(enabled("clouds", 4), enabled("shadows"), enabled("drift"), pose.zoom)
        weather = V4(enabled("radar", 5), enabled("lightning", 5), enabled("fresnel"), enabled("limb"))
        geometry = V4(p.center.x, p.center.y, enabled("parallax"), enabled("crests"))
        let controls = look.clean || look.mode == "capture" ? Float(0)
            : ramp(1.18,1.65,pose.zoom)*(1-ramp(0,0.17,simd_length(p.center/p.size-V2(repeating: 0.5))))
        optics = V4(enabled("rayleigh"), enabled("mie"), enabled("aerial"), controls)
        post = V4(enabled("bloom", 6), enabled("stars", 6), enabled("vignette", 6), enabled("tone"))
    }
}

final class GlobeRenderer {
    let store: TextureStore
    private let commands: MTLCommandQueue
    private let planet, finish, extract, blurX, blurY, marker, flow: MTLRenderPipelineState
    private let sampler: MTLSamplerState
    private let day, relief, depth, night, sunlight: MTLTexture
    let tiles: DetailTiles
    let weatherMaps: WeatherMaps
    private let variation: MTLTexture
    var cover, regional, radar: MTLTexture
    var wind: MTLTexture?
    var lightning: [V3]
    private var hdr, glow, scratch: MTLTexture?
    private let slots = DispatchSemaphore(value: 2)
    private var frameIndex = 0
    var gpuLoad: ((Double,Int) -> Void)?
    static let outputFormat = MTLPixelFormat.bgra8Unorm_srgb

    init(device: MTLDevice, assets: Assets, display: DisplayLoop) throws {
        guard let queue = device.makeCommandQueue(), let uploads = device.makeCommandQueue()
        else { throw EarthError.gpu("queue") }
        commands = queue
        store = TextureStore(device: device, queue: uploads, assets: assets)
        let code = try assets.load("shaders/Earth.metal")
        let library = try device.makeLibrary(source: String(decoding: code, as: UTF8.self), options: nil)
        func pipeline(_ fragment: String, _ format: MTLPixelFormat, vertex: String = "fullscreen") throws -> MTLRenderPipelineState {
            let spec = MTLRenderPipelineDescriptor()
            spec.label = fragment
            spec.vertexFunction = library.makeFunction(name: vertex)
            if vertex != "fullscreen", let blend = spec.colorAttachments[0] {
                blend.isBlendingEnabled = true
                if vertex == "windVertex" {
                    // Preserve the planet's emission mask for the bloom pass.
                    blend.writeMask = [.red, .green, .blue]
                }
                blend.sourceRGBBlendFactor = .one
                blend.destinationRGBBlendFactor = .oneMinusSourceAlpha
                blend.sourceAlphaBlendFactor = .one
                blend.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            spec.fragmentFunction = library.makeFunction(name: fragment)
            spec.colorAttachments[0].pixelFormat = format
            return try device.makeRenderPipelineState(descriptor: spec)
        }
        planet = try pipeline("planet", .rgba16Float)
        finish = try pipeline("finish", Self.outputFormat)
        flow = try pipeline("windFragment", .rgba16Float, vertex: "windVertex")
        marker = try pipeline("cityFragment", Self.outputFormat, vertex: "cityVertex")
        extract = try pipeline("extractBloom", .rgba16Float)
        blurX = try pipeline("bloomX", .rgba16Float)
        blurY = try pipeline("bloomY", .rgba16Float)
        sunlight = try Self.makeSunlightTable(library: library, queue: uploads)
        let spec = MTLSamplerDescriptor()
        spec.sAddressMode = .repeat
        spec.tAddressMode = .clampToEdge
        spec.minFilter = .linear
        spec.magFilter = .linear
        spec.mipFilter = .linear
        spec.maxAnisotropy = 4
        guard let sampler = device.makeSamplerState(descriptor: spec)
        else { throw EarthError.gpu("sampler") }
        self.sampler = sampler
        day = try store.load("day", .rgba8Unorm_srgb)
        tiles = DetailTiles(store: store, fallback: day, display: display)
        relief = try store.load("relief", .rgba8Unorm)
        depth = try store.load("depth", .r8Unorm)
        night = try store.load("night", .r8Unorm)
        variation = try store.load("variation", .r8Unorm)
        weatherMaps = try WeatherMaps(store: store, library: library)
        cover = try weatherMaps.clouds(assets.load("weather/infrared.jpg"))
        regional = try weatherMaps.clouds(assets.load("weather/goes.jpg"), regional: true)
        radar = try weatherMaps.radar(assets.load("weather/radar.png"))
        lightning = try weatherMaps.lightning(assets.load("weather/lightning.png"))
    }

    private static func makeSunlightTable(library: MTLLibrary, queue: MTLCommandQueue) throws -> MTLTexture {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float,
            width: 384, height: 96, mipmapped: false)
        desc.storageMode = .private
        desc.usage = [.shaderRead, .shaderWrite]
        guard let table = queue.device.makeTexture(descriptor: desc),
              let fn = library.makeFunction(name: "sunlight"),
              let cmd = queue.makeCommandBuffer(), let encoder = cmd.makeComputeCommandEncoder()
        else { throw EarthError.gpu("sunlight") }
        table.label = "Sun transmittance"
        let compute = try queue.device.makeComputePipelineState(function: fn)
        encoder.setComputePipelineState(compute)
        encoder.setTexture(table, index: 0)
        encoder.dispatchThreadgroups(.init(width: 48, height: 12, depth: 1),
                                     threadsPerThreadgroup: .init(width: 8, height: 8, depth: 1))
        encoder.endEncoding()
        cmd.commit()
        cmd.waitUntilCompleted()
        if let error = cmd.error { throw error }
        return table
    }

    private func resize(_ width: Int, _ height: Int) {
        guard hdr?.width != width || hdr?.height != height else { return }
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float,
            width: width, height: height, mipmapped: false)
        desc.storageMode = .private
        desc.usage = [.renderTarget, .shaderRead]
        hdr = store.device.makeTexture(descriptor: desc)
        hdr?.label = "Linear Earth"
        desc.width = (width+3)/4
        desc.height = (height+3)/4
        glow = store.device.makeTexture(descriptor: desc)
        scratch = store.device.makeTexture(descriptor: desc)
        glow?.label = "Bloom"
        scratch?.label = "Horizontal blur"
    }

    func draw(to layer: CAMetalLayer, drawable: CAMetalDrawable?, rate: Int, look: Look,
              camera: GlobeCamera, now: Date, seconds: Float, markers: [Marker], sample: FrameSample?) {
        guard slots.wait(timeout: .now()) == .success else { return }
        sample?.drawableRequest = CACurrentMediaTime()
        guard let output = drawable ?? layer.nextDrawable() else { slots.signal(); return }
        sample?.drawableReady = CACurrentMediaTime()
        guard let cmd = commands.makeCommandBuffer() else { slots.signal(); return }
        let w = output.texture.width, h = output.texture.height
        resize(w,h)
        guard let hdr else { slots.signal(); return }
        let pose = camera.pose
        let p = Projection(pose: pose, size: V2(Float(w), Float(h)), tilt: camera.tilt,
                           offset: camera.offset, tiltWeight: camera.tiltWeight)
        var frame = FrameUniforms(projection: p, pose: pose, look: look, now: now, seconds: seconds)

        tiles.update(pose: pose, enabled: look.on("detail"))
        frame.flash = WeatherMaps.flash(lightning, seconds: seconds)
        func pass(_ target: MTLTexture, _ pipeline: MTLRenderPipelineState,
                  _ textures: [MTLTexture]) {
            let d = MTLRenderPassDescriptor()
            d.colorAttachments[0].texture = target
            d.colorAttachments[0].loadAction = .dontCare
            d.colorAttachments[0].storeAction = .store
            guard let encoder = cmd.makeRenderCommandEncoder(descriptor: d) else { return }
            encoder.label = pipeline.label
            encoder.setRenderPipelineState(pipeline)
            encoder.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
            encoder.setFragmentSamplerState(sampler, index: 0)
            encoder.setFragmentTextures(textures, range: 0..<textures.count)
            if pipeline === planet {
                tiles.encode(encoder)
                encoder.setFragmentTexture(regional, index: 14)
            }
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            if pipeline === planet && look.on("wind", since: 5), let wind {
                encoder.setRenderPipelineState(flow)
                encoder.setVertexTexture(wind, index: 0)
                encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
                // The shader fades the new seeds in as their footprint grows.
                let seeds = Int(min(42000, 6400 * pose.zoom + 512))
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4,
                                       instanceCount: seeds)
            }
            if pipeline === finish && !markers.isEmpty {
                let sx = Float(w)/camera.size.x, sy = Float(h)/camera.size.y
                let points = markers.prefix(64).map { m in
                    V4(m.center.x*sx,m.center.y*sy,sx,m.selected ? 1 : 0)
                }
                encoder.setRenderPipelineState(marker)
                encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
                encoder.setVertexBytes(points, length: MemoryLayout<V4>.stride*points.count, index: 1)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4,
                                       instanceCount: points.count)
            }
            encoder.endEncoding()
        }
        pass(hdr, planet, [day, relief, depth, night, sunlight, cover, variation, radar])
        if frame.post.x > 0, let glow, let scratch {
            pass(glow, extract, [hdr])
            pass(scratch, blurX, [glow])
            pass(glow, blurY, [scratch])
            pass(output.texture, finish, [hdr, glow])
        } else {
            frame.post.x = 0
            pass(output.texture, finish, [hdr, hdr])
        }
        #if !targetEnvironment(simulator)
        if let sample {
            output.addPresentedHandler { drawable in
                let time = drawable.presentedTime
                DispatchQueue.main.async { sample.presented = time }
            }
        }
        #endif
        cmd.present(output)
        frameIndex &+= 1
        let feedback = frameIndex.isMultiple(of: 8) ? gpuLoad : nil
        cmd.addCompletedHandler { [slots] buffer in
            slots.signal()
            if let error = buffer.error { print("Earth frame failed: \(error)"); return }
            guard sample != nil || feedback != nil else { return }
            let milliseconds = (buffer.gpuEndTime-buffer.gpuStartTime)*1000
            guard milliseconds > 0 else { return }
            if let sample { DispatchQueue.main.async { sample.gpuMS = milliseconds } }
            feedback?(milliseconds,rate)
        }
        sample?.encoded = CACurrentMediaTime()
        cmd.commit()
        sample?.submitted = CACurrentMediaTime()
    }
}
