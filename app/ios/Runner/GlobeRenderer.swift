import MetalKit
import simd

private struct FrameUniforms {
    var screen, eye, forward, right, up, sun, surface, clouds, weather, post: V4
    var flash: V4 = .zero
    var geometry: V4
    var quality: V4 = .zero
    var comparison: V4 = .zero
    var optics, layers: V4

    init(projection p: Projection, pose: Pose, look: Look, now: Date, seconds: Float) {
        func enabled(_ key: String, _ stage: Int = 1) -> Float {
            look.on(key, since: stage) ? 1 : 0
        }
        screen = V4(p.size.x, p.size.y, p.focal, seconds)
        eye = V4(p.eye, enabled("cityBars")*min(0.17,0.22*min(p.size.x,p.size.y)/p.size.y))
        forward = V4(p.forward, 0)
        right = V4(p.right, 6+pose.longitude*(6/Float.pi))
        up = V4(p.up, 3-pose.latitude*(6/Float.pi))
        sun = V4(sunDirection(at: now), enabled("goes", 4))
        surface = V4(enabled("terrain"), enabled("water"), enabled("night", 2), enabled("atmosphere", 3))
        clouds = V4(enabled("clouds", 4), enabled("shadows"), enabled("drift"), pose.zoom)
        weather = V4(enabled("radar", 5), enabled("lightning", 5), enabled("fresnel"), enabled("limb"))
        geometry = V4(p.center.x, p.center.y, enabled("parallax"), enabled("crests"))
        layers = V4(enabled("fineClouds"), enabled("twilight"), enabled("sunset"), 0)
        let controls = look.clean || look.mode == "capture" ? Float(0)
            : ramp(1.18,1.65,pose.zoom)*(1-ramp(0,0.17,simd_length(p.center/p.size-V2(repeating: 0.5))))
        optics = V4(enabled("rayleigh"), enabled("mie"), enabled("aerial"), controls)
        post = V4(enabled("bloom", 6), enabled("stars", 6), enabled("vignette", 6), enabled("tone"))
    }
}

final class GlobeRenderer {
    let store: TextureStore
    var health: RenderHealth { store.health }
    let cast: CastStage
    let duelInk: DuelInk
    private struct Ink {
        let marker, lettering, previousView: MTLRenderPipelineState
    }
    private let ink, maskedInk: Ink
    private let clearCastDepth: MTLRenderPipelineState
    private let commands: MTLCommandQueue
    private let planet, finish, extract, blurX, blurY, flow: MTLRenderPipelineState
    private let globeDepth, windDepth, solid, reference, skyPipeline: MTLRenderPipelineState
    private let landscapePipeline, transitionPipeline: MTLRenderPipelineState
    private let prepareScenery, scenery, sceneryDepth: MTLRenderPipelineState
    private let welcomeSky, welcomeSkyDepth, welcomeMarks, welcomeMarksDepth: MTLRenderPipelineState
    private let weatherPatch, drops, splashes, frost, lightningBolt: MTLRenderPipelineState
    private let cloudLight, level: MTLRenderPipelineState
    private var savedPicture: MTLTexture?
    private var savedOpacity: Float = 0
    private let stormCloud, cloudAtlas: MTLTexture
    private let cloudPass = MTLRenderPassDescriptor()
    // 72 × 64 bytes exceeds Metal's 4 KiB inline constant limit. Each
    // in-flight command buffer owns a slot shared by both rendering passes.
    private static let airOffset = CityWeather.capacity * MemoryLayout<BarInstance>.stride
    private let instances: [MTLBuffer]
    private var instanceSlot = 0
    private var skyTargets: [MTLTexture] = []
    private var lastScenery: FrameUniforms?
    private var refresh = SceneryRefresh()
    private var sceneryRows = 0
    private let recordDepth, testDepth, readDepth: MTLDepthStencilState
    private var sceneDepth: MTLTexture?
    private let sampler: MTLSamplerState
    private let day, relief, depth, night, sunlight: MTLTexture
    let tiles: DetailTiles
    let stream: SurfaceStream
    let weatherMaps: WeatherMaps
    private let variation, cloudRelief: MTLTexture
    var cover: MTLTexture { didSet { lastScenery = nil } }
    var regional: MTLTexture { didSet { lastScenery = nil } }
    var radar: MTLTexture
    var wind: MTLTexture?
    var lightning: [V3]
    private var hdr, glow, scratch: MTLTexture?
    private let slots = DispatchSemaphore(value: 2)
    private let gpuWindow = GPUWindow()
    func drainCosts() -> GlobeGPUCosts { gpuWindow.drain() }
    var gpuLoad: ((Double,Int) -> Void)?
    #if targetEnvironment(simulator)
    private var announcedCapture = false
    private var castStudy: CastStudy?
    #endif

    var castTrial: Bool {
        #if targetEnvironment(simulator)
        return castStudy != nil
        #else
        return false
        #endif
    }
    static let outputFormat = MTLPixelFormat.bgra8Unorm_srgb

    init(device: MTLDevice, assets: Assets, display: DisplayLoop) throws {
        guard let queue = device.makeCommandQueue()
        else { throw EarthError.gpu("queue") }
        // One ordered stream for frame, mip and weather work. Only the
        // decoding workers wait for an upload to finish.
        queue.label = "Earth"
        commands = queue
        let length = Self.airOffset + CityWeather.capacity * MemoryLayout<WeatherInstance>.stride
        instances = try (0..<2).map { _ in
            guard let buffer = device.makeBuffer(length: length,options: .storageModeShared)
            else { throw EarthError.gpu("city instances") }
            return buffer
        }
        store = TextureStore(device: device, queue: queue, assets: assets)
        cast = CastStage(store: store,display: display)
        duelInk = DuelInk(device: device,assets: assets,display: display)
        var source = try ["Earth", "CityBars", "CityWeather", "Welcome"].map {
            String(decoding: try assets.load("shaders/\($0).metal"), as: UTF8.self)
        }.joined(separator: "\n")
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["GLOBE_CAST_ROUTE"] != nil {
            source += "\n#define CAST_STUDY 1\n"
            source += String(decoding: try assets.load("shaders/Cast.metal"),as: UTF8.self)
        }
        #endif
        let library = try device.makeLibrary(source: source, options: nil)
        #if targetEnvironment(simulator)
        castStudy = try CastStudy(device: device,library: library)
        #endif
        func pipeline(_ fragment: String, _ format: MTLPixelFormat, vertex: String = "fullscreen",
                      geometry: Bool = false, landscape: Bool = false, fading: Bool = false,
                      prepare: Bool = false, behindCast: Bool? = nil) throws -> MTLRenderPipelineState {
            let spec = MTLRenderPipelineDescriptor()
            spec.label = fading ? "Ground transition" : (landscape ? "Distant landscape" : fragment)
            spec.vertexFunction = library.makeFunction(name: vertex)
            if geometry { spec.depthAttachmentPixelFormat = .depth32Float }
            if vertex != "fullscreen" || fragment == "previousView" || fragment == "welcomeFront",
               vertex != "cloudRayVertex", fragment != "barSolid", let blend = spec.colorAttachments[0] {
                blend.isBlendingEnabled = true
                if vertex != "cityVertex" && vertex != "boltVertex" {
                    // Preserve the planet's emission mask for the bloom pass.
                    blend.writeMask = [.red, .green, .blue]
                }
                blend.sourceRGBBlendFactor = .one
                blend.destinationRGBBlendFactor = .oneMinusSourceAlpha
                blend.sourceAlphaBlendFactor = .one
                blend.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            if var masked = behindCast {
                let options = MTLFunctionConstantValues()
                options.setConstantValue(&masked,type: .bool,index: 4)
                spec.fragmentFunction = try library.makeFunction(name: fragment,constantValues: options)
            } else if fragment == "planet" || fragment == "skyPass" || fragment == "scenery" {
                let options = MTLFunctionConstantValues()
                if fragment != "skyPass" {
                    var enabled = geometry
                    options.setConstantValue(&enabled, type: .bool, index: 0)
                    if fragment == "planet" {
                        var prelight = prepare
                        options.setConstantValue(&prelight,type: .bool,index: 3)
                    }
                } else {
                    var ground = landscape, deck = fading
                    options.setConstantValue(&ground, type: .bool, index: 1)
                    options.setConstantValue(&deck, type: .bool, index: 2)
                }
                spec.fragmentFunction = try library.makeFunction(name: fragment, constantValues: options)
            } else {
                spec.fragmentFunction = library.makeFunction(name: fragment)
            }
            if fragment == "skyPass" {
                spec.colorAttachments[1].pixelFormat = .rgba16Float
                spec.colorAttachments[2].pixelFormat = .rgba8Unorm
                if fading { spec.colorAttachments[3].pixelFormat = .rgba16Float }
            }
            if prepare { spec.colorAttachments[1].pixelFormat = .rgba8Unorm }
            spec.colorAttachments[0].pixelFormat = format
            return try device.makeRenderPipelineState(descriptor: spec)
        }
        skyPipeline = try pipeline("skyPass", .rgba16Float)
        landscapePipeline = try pipeline("skyPass", .rgba16Float, landscape: true)
        transitionPipeline = try pipeline("skyPass", .rgba16Float, landscape: true, fading: true)
        prepareScenery = try pipeline("planet",.rgba16Float,prepare: true)
        scenery = try pipeline("scenery",.rgba16Float)
        sceneryDepth = try pipeline("scenery",.rgba16Float,geometry: true)
        welcomeSky = try pipeline("welcomeFront",.rgba16Float)
        welcomeSkyDepth = try pipeline("welcomeFront",.rgba16Float,geometry: true)
        welcomeMarks = try pipeline("welcomeMark",.rgba16Float,vertex: "welcomeSeed")
        welcomeMarksDepth = try pipeline("welcomeMark",.rgba16Float,vertex: "welcomeSeed",geometry: true)
        planet = try pipeline("planet", .rgba16Float)
        globeDepth = try pipeline("planet", .rgba16Float, geometry: true)
        windDepth = try pipeline("windFragment", .rgba16Float, vertex: "windVertex", geometry: true)
        solid = try pipeline("barSolid", .rgba16Float, vertex: "barVertex", geometry: true)
        reference = try pipeline("barReference", .rgba16Float, vertex: "barVertex", geometry: true)
        func overlays(masked: Bool) throws -> Ink {
            try Ink(marker: pipeline("cityFragment",Self.outputFormat,vertex: "cityVertex",behindCast: masked),
                    lettering: pipeline("duelTextFragment",Self.outputFormat,vertex: "duelTextVertex",behindCast: masked),
                    previousView: pipeline("previousView",Self.outputFormat,behindCast: masked))
        }
        ink = try overlays(masked: false)
        maskedInk = try overlays(masked: true)
        let reset = MTLRenderPipelineDescriptor()
        reset.label = "Foreground cast depth"
        reset.vertexFunction = library.makeFunction(name: "clearCastDepth")
        reset.colorAttachments[0].pixelFormat = .rgba16Float
        reset.colorAttachments[0].writeMask = []
        reset.depthAttachmentPixelFormat = .depth32Float
        clearCastDepth = try device.makeRenderPipelineState(descriptor: reset)
        level = try pipeline("levelFragment", .rgba16Float, vertex: "levelVertex", geometry: true)
        weatherPatch = try pipeline("patchFragment", .rgba16Float, vertex: "patchVertex", geometry: true)
        drops = try pipeline("dropFragment", .rgba16Float, vertex: "dropVertex", geometry: true)
        splashes = try pipeline("splashFragment", .rgba16Float, vertex: "splashVertex", geometry: true)
        frost = try pipeline("frostFragment", .rgba16Float, vertex: "frostVertex", geometry: true)
        lightningBolt = try pipeline("boltFragment", .rgba16Float, vertex: "boltVertex", geometry: true)
        stormCloud = try Self.makeStormCloud(library: library, store: store)
        cloudLight = try pipeline("cloudRayFragment", .rgba16Float, vertex: "cloudRayVertex")
        let atlas = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float,
            width: 512, height: 384, mipmapped: false)
        atlas.usage = [.renderTarget,.shaderRead]
        atlas.storageMode = .private
        guard let light = device.makeTexture(descriptor: atlas) else { throw EarthError.gpu("city light") }
        light.label = "Cloud radiance"
        cloudAtlas = light
        cloudPass.colorAttachments[0].texture = light
        cloudPass.colorAttachments[0].loadAction = .dontCare
        cloudPass.colorAttachments[0].storeAction = .store
        func depthState(_ compare: MTLCompareFunction, write: Bool) throws -> MTLDepthStencilState {
            let spec = MTLDepthStencilDescriptor()
            spec.depthCompareFunction = compare
            spec.isDepthWriteEnabled = write
            guard let state = device.makeDepthStencilState(descriptor: spec)
            else { throw EarthError.gpu("depth") }
            return state
        }
        recordDepth = try depthState(.always, write: true)
        testDepth = try depthState(.lessEqual, write: true)
        readDepth = try depthState(.lessEqual, write: false)
        finish = try pipeline("finish", Self.outputFormat)
        flow = try pipeline("windFragment", .rgba16Float, vertex: "windVertex")
        extract = try pipeline("extractBloom", .rgba16Float)
        blurX = try pipeline("bloomX", .rgba16Float)
        blurY = try pipeline("bloomY", .rgba16Float)
        sunlight = try Self.makeSunlightTable(library: library, store: store)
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
        day = try store.astc("day", format: .astc_4x4_srgb)
        tiles = DetailTiles(store: store, fallback: day, display: display)
        stream = try SurfaceStream(store: store, display: display)
        relief = try store.astc("relief", format: .astc_4x4_ldr)
        depth = try store.load("depth", .r8Unorm)
        night = try store.load("night", .r8Unorm)
        variation = try store.load("variation", .r8Unorm)
        cloudRelief = try store.load("cloud-relief", .r8Unorm)
        weatherMaps = try WeatherMaps(store: store, library: library)
        cover = try weatherMaps.clouds(assets.load("weather/infrared.jpg"))
        regional = try weatherMaps.clouds(assets.load("weather/goes.jpg"), regional: true)
        radar = try weatherMaps.radar(assets.load("weather/radar.png"))
        lightning = try weatherMaps.lightning(assets.load("weather/lightning.png"))
    }

    // A reusable 576 KiB scalar field. Creation and shader compilation
    // are on the asset worker before the display clock starts.
    private static func makeStormCloud(library: MTLLibrary, store: TextureStore) throws -> MTLTexture {
        let queue = store.queue
        let spec = MTLTextureDescriptor()
        spec.textureType = .type3D
        spec.pixelFormat = .r8Unorm
        spec.width = 128
        spec.height = 96
        spec.depth = 48
        spec.usage = [.shaderRead,.shaderWrite]
        spec.storageMode = .private
        guard let volume = queue.device.makeTexture(descriptor: spec),
              let kernel = library.makeFunction(name: "buildCloud"),
              let cmd = RenderHealth.command(on: queue,stage: "storm"),let work = cmd.makeComputeCommandEncoder()
        else { throw EarthError.gpu("local cloud") }
        volume.label = "Local cloud density"
        let pipeline = try queue.device.makeComputePipelineState(function: kernel)
        work.setComputePipelineState(pipeline)
        work.setTexture(volume,index: 0)
        work.dispatchThreadgroups(.init(width: 16,height: 12,depth: 12),
                                  threadsPerThreadgroup: .init(width: 8,height: 8,depth: 4))
        work.endEncoding()
        try store.health.finish(cmd,stage: "storm")
        return volume
    }

    private static func makeSunlightTable(library: MTLLibrary, store: TextureStore) throws -> MTLTexture {
        let queue = store.queue
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float,
            width: 384, height: 96, mipmapped: false)
        desc.storageMode = .private
        desc.usage = [.shaderRead, .shaderWrite]
        guard let table = queue.device.makeTexture(descriptor: desc),
              let fn = library.makeFunction(name: "sunlight"),
              let cmd = RenderHealth.command(on: queue,stage: "sunlight"), let encoder = cmd.makeComputeCommandEncoder()
        else { throw EarthError.gpu("sunlight") }
        table.label = "Sun transmittance"
        let compute = try queue.device.makeComputePipelineState(function: fn)
        encoder.setComputePipelineState(compute)
        encoder.setTexture(table, index: 0)
        encoder.dispatchThreadgroups(.init(width: 48, height: 12, depth: 1),
                                     threadsPerThreadgroup: .init(width: 8, height: 8, depth: 1))
        encoder.endEncoding()
        try store.health.finish(cmd,stage: "sunlight")
        return table
    }

    private func resize(_ width: Int, _ height: Int) {
        guard hdr?.width != width || hdr?.height != height else { return }
        sceneDepth = nil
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

    // Only the stationary distant lighting grid can update in bands.
    // Radar, lightning, bars and local weather still update at display
    // rate. A different camera, layer mix or map invalidates the grid.
    private func reusable(_ f: FrameUniforms) -> Bool {
        guard let old = lastScenery, f.clouds.w <= 6, f.quality.w == 1,
              old.quality == f.quality else { return false }
        return f.eye == old.eye && f.forward == old.forward && f.right == old.right && f.up == old.up
            && f.geometry == old.geometry && f.surface == old.surface && f.clouds == old.clouds
            && f.layers == old.layers && f.optics == old.optics && f.sun.w == old.sun.w
    }

    // Allocate the fourth target only for the brief ground transition.
    // The two steady reduced modes share the same three allocations.
    // Failure at any point leaves inline shading at native resolution.
    private func distantPass(_ cmd: MTLCommandBuffer, frame: inout FrameUniforms, size: CGSize,
                             quality: AdaptiveQuality, shared: Bool, viewport: Float) -> Bool {
        sceneryRows = 0
        let moving = shared && viewport < 1 && quality.blend == 1
        let distant = moving || quality.groundBlend > 0
        let fading = !moving && distant && quality.groundBlend < 1
        // A matched game surface can still relight the static scene
        // in bands, and uses the same allocations throughout a move.
        let matched = shared && (moving || quality.groundBlend == 1)
        guard quality.blend > 0, (distant || frame.surface.w > 0 || frame.clouds.x > 0),
              matched || Float(size.width) < frame.screen.x else {
            if !skyTargets.isEmpty { skyTargets = [] }
            lastScenery = nil
            return false
        }
        let width = Int(size.width), height = Int(size.height)
        if skyTargets.first?.width != width || skyTargets.first?.height != height {
            skyTargets = []
            lastScenery = nil
        }
        let count = fading ? 4 : 3
        if skyTargets.count > count { skyTargets.removeLast() }
        while skyTargets.count < count {
            let i = skyTargets.count
            let spec = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: i == 2 ? .rgba8Unorm : .rgba16Float,
                width: width, height: height, mipmapped: false)
            spec.storageMode = .private
            spec.usage = [.renderTarget, .shaderRead]
            guard let texture = store.device.makeTexture(descriptor: spec) else {
                skyTargets = []
                lastScenery = nil
                return false
            }
            texture.label = ["Light", "Scattering and cover", "Transmission and height", "Cloud light and shadow"][i]
            skyTargets.append(texture)
        }
        let scale = moving ? viewport : 1
        let columns = max(1,Int((Float(width)*scale).rounded()))
        let rows = max(1,Int((Float(height)*scale).rounded()))
        frame.quality = V4(Float(columns),Float(rows),quality.blend,moving ? 1 : quality.groundBlend)
        // Reuse two of the existing targets during motion. Project all
        // light on the same ray instead of sampling three intermediate
        // textures again on every native pixel under the sliding glass.
        let matching = shared && !moving && reusable(frame)
        guard let band = refresh.rows(at: Double(frame.screen.w),height: rows,matching: matching)
        else { return true }
        let pass = MTLRenderPassDescriptor()
        pass.renderTargetWidth = columns
        pass.renderTargetHeight = rows
        for i in 0..<(moving ? 2 : skyTargets.count) {
            pass.colorAttachments[i].texture = skyTargets[moving && i == 1 ? 2 : i]
            pass.colorAttachments[i].loadAction = band.count == rows ? .dontCare : .load
            pass.colorAttachments[i].storeAction = .store
        }
        guard let encoder = cmd.makeRenderCommandEncoder(descriptor: pass) else {
            frame.quality = .zero
            lastScenery = nil
            return false
        }
        encoder.setViewport(MTLViewport(originX: 0,originY: 0,width: Double(columns),height: Double(rows),
                                        znear: 0,zfar: 1))
        encoder.setScissorRect(MTLScissorRect(x: 0,y: band.lowerBound,width: columns,height: band.count))
        let pipeline = moving ? prepareScenery :
            (fading ? transitionPipeline : (distant ? landscapePipeline : skyPipeline))
        encoder.label = distant ? "scenery" : "atmosphere"
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&frame,length: MemoryLayout<FrameUniforms>.stride,index: 0)
        encoder.setFragmentSamplerState(sampler,index: 0)
        encoder.setFragmentTextures([day,relief,depth,night,sunlight,cover,variation],range: 0..<7)
        if moving {
            encoder.setFragmentTexture(radar,index: 7)
            for i in 16...19 { encoder.setFragmentTexture(day,index: i) }
        }
        encoder.setFragmentTexture(regional,index: 14)
        encoder.setFragmentTexture(cloudRelief,index: 20)
        if distant {
            tiles.encode(encoder)
            stream.encode(encoder)
        }
        encoder.drawPrimitives(type: .triangle,vertexStart: 0,vertexCount: 3)
        encoder.endEncoding()
        sceneryRows = band.count
        lastScenery = shared && !moving ? frame : nil
        return false
    }

    // One 256 × 192 quadrant per rising or fading cloud. Reuse the
    // target and descriptor. Every valid tile is completely overwritten.
    private func cloudRays(_ cmd: MTLCommandBuffer, _ local: CityWeather, instances: MTLBuffer,
                           indices: inout SIMD4<Int32>, frame: inout FrameUniforms) {
        guard local.cloudCount > 0 else { return }
        guard let encoder = cmd.makeRenderCommandEncoder(descriptor: cloudPass) else {
            indices = SIMD4(repeating: -1)
            return
        }
        encoder.label = "weather"
        encoder.setRenderPipelineState(cloudLight)
        encoder.setVertexBytes(&frame,length: MemoryLayout<FrameUniforms>.stride,index: 0)
        encoder.setVertexBuffer(instances,offset: 0,index: 1)
        encoder.setVertexBuffer(instances,offset: Self.airOffset,index: 2)
        encoder.setVertexBytes(&indices,length: MemoryLayout<SIMD4<Int32>>.stride,index: 3)
        encoder.setFragmentBytes(&frame,length: MemoryLayout<FrameUniforms>.stride,index: 0)
        encoder.setFragmentBuffer(instances,offset: 0,index: 2)
        encoder.setFragmentBuffer(instances,offset: Self.airOffset,index: 3)
        encoder.setFragmentSamplerState(sampler,index: 0)
        encoder.setFragmentTexture(stormCloud,index: 0)
        encoder.setFragmentTexture(night,index: 3)
        encoder.setFragmentTexture(cover,index: 5)
        encoder.setFragmentTexture(regional,index: 14)
        encoder.drawPrimitives(type: .triangleStrip,vertexStart: 0,vertexCount: 4,instanceCount: local.cloudCount)
        encoder.endEncoding()
    }

    private func depthTarget(_ width: Int, _ height: Int, readable: Bool) -> MTLTexture? {
        if let sceneDepth, !readable || sceneDepth.usage.contains(.shaderRead) { return sceneDepth }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float,
                                                         width: width, height: height, mipmapped: false)
        // Only store depth when a foreground silhouette and an annotation
        // share the screen. Normal gameplay keeps depth on the GPU tile.
        #if targetEnvironment(simulator)
        d.storageMode = .private
        #else
        d.storageMode = readable ? .private : .memoryless
        #endif
        d.usage = readable ? [.renderTarget,.shaderRead] : .renderTarget
        guard let depth = store.device.makeTexture(descriptor: d) else {
            // Memory pressure can still leave enough space on the tile.
            return readable ? depthTarget(width,height,readable: false) : nil
        }
        depth.label = "Earth, clouds and city columns"
        sceneDepth = depth
        return depth
    }

    @discardableResult
    func draw(to layer: CAMetalLayer, drawable: CAMetalDrawable?, rate: Int, look: Look,
              quality: AdaptiveQuality, view: Projection, pose: Pose, now: Date, seconds: Float,
              markers: [Marker], bars: [CityBar], arc: DuelLine?, labels: DuelLabelFrame?, segment: V4,
              comparison: Float, dissolve: DuelDissolve,
              local: CityWeather, sample: FrameSample?, probe: FrameProbe?, shared: Bool, viewport: Float,
              measuring: Bool = false, welcome: WelcomeMood.Frame? = nil) -> GlobeSubmission? {
        guard slots.wait(timeout: .now()) == .success else { return nil }
        sample?.drawableRequest = CACurrentMediaTime()
        guard let output = drawable ?? layer.nextDrawable() else { slots.signal(); return nil }
        sample?.drawableReady = CACurrentMediaTime()
        guard let cmd = RenderHealth.command(on: commands,stage: "frame") else {
            slots.signal()
            health.failed(RenderFault("allocation","frame"))
            return nil
        }
        let w = output.texture.width, h = output.texture.height
        resize(w,h)
        guard let hdr else {
            slots.signal()
            health.failed(RenderFault("allocation","surface"))
            return nil
        }
        let p = view.scaled(to: V2(Float(w),Float(h)))
        var frame = FrameUniforms(projection: p, pose: pose, look: look, now: now, seconds: seconds)
        // Screen-space light kernels were designed at 3 pixels per point.
        // Track the real drawable density independently of cloud quality.
        frame.forward.w = min(1, Float(w)/(3*view.size.x))
        frame.comparison.x = comparison
        frame.optics.w *= 1-comparison

        tiles.update(pose: pose, enabled: look.on("detail"))
        let light = V3(frame.sun.x,frame.sun.y,frame.sun.z)
        let startNetwork = look.mode != "metro" || (sample != nil && sample?.phase != "bundle")
        stream.update(MapPyramid(view: p,sun: light,night: frame.surface.z > 0,zoom: pose.zoom),
                      enabled: startNetwork && look.on("network") && look.on("detail"),
                      distant: quality.groundBlend,command: cmd)
        frame.flash = WeatherMaps.flash(lightning, seconds: seconds)
        if local.flash.w > 0 {
            frame.flash = local.flash
            frame.weather.y = 1
            frame.layers.w = CityBars.displayUnit(pose.zoom)
        }
        #if targetEnvironment(simulator)
        castStudy?.prepare(cmd,view: p,seconds: seconds,sun: light)
        let drawCast = castStudy?.visible == true || cast.visible
        #else
        let drawCast = cast.visible
        #endif
        let foreground = cast.hasForeground
        // Reuse the readable target across marker visibility changes while
        // panning. Release it when the last foreground actor leaves.
        if !foreground && sceneDepth?.usage.contains(.shaderRead) == true { sceneDepth = nil }
        let needsMask = foreground && (!markers.isEmpty || labels != nil || savedPicture != nil)
        let zBuffer = bars.isEmpty && !drawCast ? nil : depthTarget(w,h,readable: needsMask)
        let mask = needsMask && zBuffer?.usage.contains(.shaderRead) == true
        let overlay = mask ? maskedInk : ink
        let points = CGSize(width: CGFloat(view.size.x),height: CGFloat(view.size.y))
        let skySize = AdaptiveQuality.pixels(points,drawable: CGSize(width: w,height: h))
        var indices = local.cloudIndices
        let barCount = min(bars.count,CityWeather.capacity)
        let buffer = instances[instanceSlot]
        instanceSlot = (instanceSlot + 1) % instances.count
        if barCount > 0 {
            let models = buffer.contents().bindMemory(to: BarInstance.self,capacity: CityWeather.capacity)
            for i in 0..<barCount { models[i] = bars[i].model }
            local.cells.withUnsafeBytes { bytes in
                (buffer.contents() + Self.airOffset).copyMemory(from: bytes.baseAddress!,
                    byteCount: barCount * MemoryLayout<WeatherInstance>.stride)
            }
        }
        let reused = distantPass(cmd,frame: &frame,size: skySize,quality: quality,shared: shared,viewport: viewport)
        let prepared = shared && viewport < 1 && frame.quality.z == 1 && frame.quality.w == 1
        let native = frame
        let raster = GameScenery.coverage(prepared ? viewport : 1,drawable: p.size,density: p.size.x/view.size.x)
        if prepared {
            // Render the HDR color, weather and depth in the same rectangle.
            // Post restores the exact native projection for stars and markers.
            let scene = p.scaled(to: raster)
            frame.screen = V4(raster.x,raster.y,scene.focal,seconds)
            frame.geometry.x = scene.center.x
            frame.geometry.y = scene.center.y
            frame.forward.w *= scene.focal/p.focal
        }
        if zBuffer != nil && local.hasWeather {
            cloudRays(cmd,local,instances: buffer,indices: &indices,frame: &frame)
        }
        if let sample, sample.conditions != nil {
            let sky = frame.quality.z > 0
                ? CGSize(width: CGFloat(frame.quality.x),height: CGFloat(frame.quality.y)) : CGSize(width: w,height: h)
            sample.quality = QualityReading(mode: look.quality,weight: frame.quality.z,
                width: w,height: h,skyWidth: Int(sky.width),skyHeight: Int(sky.height),
                ground: frame.quality.w,zoom: pose.zoom,reused: reused,rows: sceneryRows,
                rasterWidth: Int(raster.x),rasterHeight: Int(raster.y))
        }
        if let sample, look.mode == "metro" || look.mode == "replay" || (look.mode.isEmpty && sample.conditions != nil) {
            let earth = [day,relief,depth,night,sunlight,variation,cloudRelief].reduce(0) { $0+$1.allocatedSize }
            let weather = cover.allocatedSize+regional.allocatedSize+radar.allocatedSize+(wind?.allocatedSize ?? 0)
                + stormCloud.allocatedSize+cloudAtlas.allocatedSize
            let targets = hdr.allocatedSize+(glow?.allocatedSize ?? 0)+(scratch?.allocatedSize ?? 0)
                + skyTargets.reduce(0) { $0+$1.allocatedSize } + (sceneDepth?.allocatedSize ?? 0)
            sample.surface = SurfaceReading(lens: pose.zoom,pages: stream.count,uploads: stream.uploaded,
                downloads: stream.downloads,hits: stream.diskHits,unavailable: stream.errors,earth: earth,
                local: tiles.textureBytes,weather: weather,atlas: stream.allocated,staging: stream.staging,
                targets: targets,device: store.device.currentAllocatedSize)
        }
        // Under Reduce Motion a second row can be selected during the
        // dissolve. Capture the composed frame with its previous opacity.
        let prior = savedPicture
        let opacity: Float
        switch dissolve {
        case .none: opacity = 0
        case .blend(let alpha): opacity = alpha
        case .save: opacity = savedOpacity
        }
        var incomplete = false
        func pass(_ target: MTLTexture, _ pipeline: MTLRenderPipelineState,
                  _ textures: [MTLTexture]) {
            let d = MTLRenderPassDescriptor()
            let earth = pipeline === planet
            let geometry = earth && zBuffer != nil
            if earth && prepared {
                d.renderTargetWidth = Int(raster.x)
                d.renderTargetHeight = Int(raster.y)
            }
            if geometry {
                d.depthAttachment.texture = zBuffer
                // Every pixel gets a depth from the full-screen triangle.
                d.depthAttachment.loadAction = .dontCare
                d.depthAttachment.storeAction = mask ? .store : .dontCare
            }
            d.colorAttachments[0].texture = target
            d.colorAttachments[0].loadAction = .dontCare
            d.colorAttachments[0].storeAction = .store
            let stage: String
            if earth { stage = foreground ? "surface_cast" : "surface" }
            else if pipeline !== finish { stage = "bloom" }
            else if mask { stage = "masked_markers" }
            else { stage = markers.isEmpty ? "composite" : "markers" }
            guard let encoder = cmd.makeRenderCommandEncoder(descriptor: d) else {
                incomplete = true
                health.failed(RenderFault("encoder",stage))
                return
            }
            encoder.label = stage
            if earth && prepared {
                encoder.setViewport(MTLViewport(originX: 0,originY: 0,width: Double(raster.x),height: Double(raster.y),
                                                znear: 0,zfar: 1))
                encoder.setRenderPipelineState(geometry ? sceneryDepth : scenery)
            } else {
                encoder.setRenderPipelineState(geometry ? globeDepth : pipeline)
            }
            if geometry { encoder.setDepthStencilState(recordDepth) }
            encoder.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
            encoder.setFragmentSamplerState(sampler, index: 0)
            encoder.setFragmentTextures(textures, range: 0..<textures.count)
            if earth && prepared {
                encoder.setFragmentTexture(skyTargets[0],index: 0)
                encoder.setFragmentTexture(skyTargets[2],index: 1)
            } else if earth {
                tiles.encode(encoder)
                stream.encode(encoder)
                encoder.setFragmentTexture(regional, index: 14)
                encoder.setFragmentTexture(cloudRelief, index: 20)
                // Unused slots are valid even under Metal API validation.
                let count = frame.quality.z > 0 ? skyTargets.count : 0
                for i in 0..<4 {
                    encoder.setFragmentTexture(i < count ? skyTargets[i] : day,index: 16+i)
                }
            }
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            // Blend on the current tile before any character or label is drawn.
            // No second image, render pass or edits to the cached landscape.
            if earth, var mood = welcome {
                if geometry { encoder.setDepthStencilState(readDepth) }
                let bytes = MemoryLayout<WelcomeMood.Frame>.stride
                encoder.setRenderPipelineState(geometry ? welcomeSkyDepth : welcomeSky)
                encoder.setFragmentBytes(&mood,length: bytes,index: 1)
                if prepared { encoder.setFragmentTexture(relief,index: 1) }
                encoder.setFragmentTexture(cloudRelief,index: 20)
                encoder.drawPrimitives(type: .triangle,vertexStart: 0,vertexCount: 3)
                if mood.weights.x + mood.weights.y + mood.weights.w > 0 {
                    encoder.setRenderPipelineState(geometry ? welcomeMarksDepth : welcomeMarks)
                    encoder.setVertexBytes(&frame,length: MemoryLayout<FrameUniforms>.stride,index: 0)
                    encoder.setVertexBytes(&mood,length: bytes,index: 1)
                    encoder.drawPrimitives(type: .triangleStrip,vertexStart: 0,vertexCount: 4,instanceCount: 480)
                }
            }
            if earth && look.on("wind", since: 5), let wind {
                // Wind vertices are already projected at z = 0. Let them pass
                // the test but preserve the Earth's depth for the bars below.
                // A nil depth state is invalid on a depth-enabled encoder.
                if geometry { encoder.setDepthStencilState(readDepth) }
                encoder.setRenderPipelineState(geometry ? windDepth : flow)
                encoder.setVertexTexture(wind, index: 0)
                encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
                // The shader fades the new seeds in as their footprint grows.
                let seeds = Int(min(42000, 6400 * pose.zoom + 512))
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4,
                                       instanceCount: seeds)
            }
            if geometry && drawCast {
                encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
                encoder.setFragmentTexture(night,index: 3)
                #if targetEnvironment(simulator)
                if let castStudy {
                    encoder.setDepthStencilState(testDepth)
                    castStudy.encode(encoder)
                }
                #endif
                cast.encodeScene(encoder,shadowDepth: readDepth,solidDepth: testDepth)
            }
            if geometry && barCount > 0 {
                let count = barCount
                encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
                encoder.setVertexBuffer(buffer,offset: 0,index: 1)
                encoder.setFragmentBuffer(buffer,offset: 0,index: 2)
                encoder.setFragmentBuffer(buffer,offset: Self.airOffset,index: 3)
                var cut = segment
                encoder.setFragmentBytes(&cut,length: MemoryLayout<V4>.stride,index: 4)
                encoder.setRenderPipelineState(solid)
                encoder.setDepthStencilState(testDepth)
                // Eight walls and eight triangles on the roof.
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 72,
                                       instanceCount: count)
                if local.hasWeather {
                    encoder.setVertexBuffer(buffer,offset: Self.airOffset,index: 2)
                    if local.cells.prefix(count).contains(where: { $0.flow.z*$0.levels.y > 0 && $0.style.y == 1 }) {
                        encoder.setRenderPipelineState(frost)
                        encoder.drawPrimitives(type: .triangle,vertexStart: 0,vertexCount: 32*4*6,instanceCount: count)
                    }
                }
                encoder.setRenderPipelineState(reference)
                encoder.setDepthStencilState(readDepth)
                // Four hollow sides, a normal tick and the ground contact.
                encoder.drawPrimitives(type: .triangle, vertexStart: 72, vertexCount: 36,
                                       instanceCount: count)
                if var line = arc, line.style.x > 0 {
                    encoder.setRenderPipelineState(level)
                    encoder.setVertexBytes(&line,length: MemoryLayout<DuelLine>.stride,index: 4)
                    let ghost = line.summit.w > line.extensionBase.w
                    encoder.drawPrimitives(type: .triangleStrip,vertexStart: 0,vertexCount: 194,
                                           instanceCount: ghost ? 2 : 1)
                }
                if local.hasWeather {
                    if prepared { encoder.setFragmentTexture(regional,index: 14) }
                    encoder.setRenderPipelineState(weatherPatch)
                    encoder.setVertexBytes(&indices,length: MemoryLayout<SIMD4<Int32>>.stride,index: 3)
                    encoder.setFragmentTexture(cloudAtlas,index: 0)
                    encoder.drawPrimitives(type: .triangleStrip,vertexStart: 0,vertexCount: 4,instanceCount: count)
                    encoder.setVertexTexture(night,index: 3)
                    for i in 0..<count {
                        let cell = local.cells[i]
                        let base = i << 11
                        if cell.dropCount > 0 {
                            encoder.setRenderPipelineState(drops)
                            encoder.drawPrimitives(type: .triangleStrip,vertexStart: 0,vertexCount: 4,
                                                   instanceCount: cell.dropCount,baseInstance: base)
                            if cell.style.y == 1 && cell.levels.x > 0 {
                                encoder.setRenderPipelineState(splashes)
                                encoder.drawPrimitives(type: .triangleStrip,vertexStart: 0,vertexCount: 4,
                                                       instanceCount: 4*min(64,cell.dropCount),baseInstance: base)
                            }
                        }
                        if cell.style.y == 1 && cell.clock.y > 0 {
                            encoder.setRenderPipelineState(lightningBolt)
                            encoder.drawPrimitives(type: .triangleStrip,vertexStart: 0,vertexCount: 4,
                                                   instanceCount: 28+6*11,baseInstance: base)
                        }
                    }
                }
            }
            if geometry && foreground {
                // Preserve the linear scene color. Only depth starts over,
                // so a bar cannot cut through the actor, but the actor can
                // still occlude itself and its prop. Lighting and post stay
                // in the same HDR pass as the Earth.
                encoder.setDepthStencilState(recordDepth)
                encoder.setRenderPipelineState(clearCastDepth)
                encoder.drawPrimitives(type: .triangle,vertexStart: 0,vertexCount: 3)
                encoder.setDepthStencilState(testDepth)
                encoder.setVertexBytes(&frame,length: MemoryLayout<FrameUniforms>.stride,index: 0)
                encoder.setFragmentTexture(night,index: 3)
                cast.encodeForeground(encoder)
            }
            // Under allocation pressure omit annotations for this frame
            // rather than ever binding a memoryless texture for sampling.
            let annotate = pipeline === finish && (!needsMask || mask)
            if annotate && mask { encoder.setFragmentTexture(zBuffer,index: 2) }
            if annotate && !markers.isEmpty {
                let sx = Float(w)/view.size.x, sy = Float(h)/view.size.y
                let points = markers.prefix(CityWeather.capacity).map { m in
                    let team: Float = m.roster == .mine ? 0 : m.roster == .opponent ? 2 : 4
                    let flags: Float = team + (m.selected ? 1 : 0)
                    return V4(m.center.x*sx,m.center.y*sy,sx*m.scale,flags)
                }
                encoder.setRenderPipelineState(overlay.marker)
                encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
                encoder.setVertexBytes(points, length: MemoryLayout<V4>.stride*points.count, index: 1)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4,
                                       instanceCount: points.count)
            }
            if annotate, let labels {
                duelInk.encode(encoder,pipeline: overlay.lettering,labels: labels,pixels: V2(Float(w),Float(h)))
            }
            if annotate, opacity > 0, let prior, prior.width == w && prior.height == h {
                var opacity = opacity
                encoder.setRenderPipelineState(overlay.previousView)
                encoder.setFragmentBytes(&opacity,length: MemoryLayout<Float>.stride,index: 1)
                encoder.setFragmentTexture(prior,index: 0)
                encoder.drawPrimitives(type: .triangle,vertexStart: 0,vertexCount: 3)
            }
            encoder.endEncoding()
        }
        pass(hdr, planet, [day, relief, depth, night, sunlight, cover, variation, radar])
        if prepared {
            frame = native
            frame.comparison.y = raster.x
            frame.comparison.z = raster.y
        }
        if frame.post.x > 0, let glow, let scratch {
            pass(glow, extract, [hdr])
            pass(scratch, blurX, [glow])
            pass(glow, blurY, [scratch])
        } else { frame.post.x = 0 }
        let images = [hdr,glow ?? hdr]
        switch dissolve {
        case .none:
            savedPicture = nil
            savedOpacity = 0
        case .save:
            let spec = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.outputFormat,
                width: w,height: h,mipmapped: false)
            spec.storageMode = .private
            spec.usage = [.renderTarget,.shaderRead]
            savedPicture = store.device.makeTexture(descriptor: spec)
            if let savedPicture { pass(savedPicture,finish,images) }
            savedOpacity = 1
        case .blend: savedOpacity = opacity
        }
        pass(output.texture,finish,images)
        guard !incomplete else { slots.signal(); return nil }
        #if targetEnvironment(simulator)
        if look.mode == "capture", !announcedCapture, tiles.captureSettled, stream.settled {
            print("Earth detail \(stream.count) pages, \(stream.downloads) fetched, \(stream.diskHits) cached, \(stream.errors) unavailable")
            if let example = look.weatherStudy.example {
                print("Weather still \(look.weatherStudy.variant.label) \(example.rawValue) \(local.rendered) cells, \(local.drops) particles, \(local.flash.w) flash")
            }
            announcedCapture = true
            cmd.addCompletedHandler { buffer in
                if buffer.status == .completed { print("Earth capture settled") }
            }
        }
        #else
        if let sample {
            output.addPresentedHandler { drawable in
                let time = drawable.presentedTime
                DispatchQueue.main.async { sample.presented = time }
            }
        }
        #endif
        if let sample, let probe, let endpoint = probe.endpoint(for: quality),
           let picture = QualityCapture(endpoint.rawValue,source: output.texture,command: cmd) {
            probe.captured(endpoint)
            let key = endpoint.rawValue
            cmd.addCompletedHandler { command in
                guard command.status == .completed else { return }
                DispatchQueue.main.async {
                    sample.photo = picture
                    sample.quality?.capture = key
                }
            }
        }
        cmd.present(output)
        let feedback = gpuLoad
        cmd.addCompletedHandler { [slots, gpuWindow, health] buffer in
            slots.signal()
            guard buffer.status == .completed, buffer.error == nil else {
                health.failed(RenderFault(buffer,stage: "frame"))
                return
            }
            health.completed()
            guard sample != nil || feedback != nil else { return }
            let milliseconds = (buffer.gpuEndTime-buffer.gpuStartTime)*1000
            guard milliseconds > 0 else { return }
            if let sample { DispatchQueue.main.async { sample.gpuMS = milliseconds } }
            if let cost = gpuWindow.add(milliseconds,hz:rate,active:measuring) { feedback?(cost,rate) }
        }
        sample?.encoded = CACurrentMediaTime()
        cmd.commit()
        sample?.submitted = CACurrentMediaTime()
        // Delivery follows a real submission. A missed drawable or a
        // skipped frame leaves every pending contact on its actor.
        if drawCast && zBuffer != nil { cast.committed() }
        return GlobeSubmission(density:Float(w)/max(1,view.size.x),
            weather:zBuffer != nil && barCount > 0 && local.hasWeather ? local.visible : GlobeWeatherVisible())
    }
}
