import Foundation
import MetalKit
import simd

/// Owned exclusively by the asset queue. Compiling the optional program
/// and decoding packages never blocks the display loop in the game.
private final class CastLoader {
    let store: TextureStore
    private var library: MTLLibrary?
    private var shadow: MTLRenderPipelineState?
    init(store: TextureStore) { self.store = store }

    func load(_ name: CastModel) throws -> (CastFigure,MTLRenderPipelineState) {
        let gpu = store.device
        if library == nil {
            let text = try ["Earth","Cast"].map {
                String(decoding: try store.assets.load("shaders/\($0).metal"),as: UTF8.self)
            }.joined(separator: "\n")
            library = try gpu.makeLibrary(source: text,options: nil)
        }
        guard let library else { throw CastMesh.Failure.resources }
        if shadow == nil {
            let p = MTLRenderPipelineDescriptor()
            p.label = "Cast contact"
            p.vertexFunction = library.makeFunction(name: "contactVertex")
            p.fragmentFunction = library.makeFunction(name: "contactFragment")
            p.depthAttachmentPixelFormat = .depth32Float
            let blend = p.colorAttachments[0]!
            blend.pixelFormat = .rgba16Float
            blend.writeMask = [.red,.green,.blue]
            blend.isBlendingEnabled = true
            blend.sourceRGBBlendFactor = .zero
            blend.destinationRGBBlendFactor = .oneMinusSourceAlpha
            shadow = try gpu.makeRenderPipelineState(descriptor: p)
        }
        guard let shadow else { throw CastMesh.Failure.resources }
        let bytes = try store.assets.load("cast/\(name.rawValue).cast")
        let asset = try CastAsset(device: gpu,package: bytes)
        let model = try CastFigure(device: gpu,library: library,mesh: asset.mesh,asset: asset)
        return (model,shadow)
    }
}

/// Bind results to the screen that asked for them. The display loop owns
/// these tickets. An earlier completion cannot evict a later request.
struct CastLoads {
    private var pending = [CastModel:UUID]()

    mutating func begin(_ model: CastModel) -> UUID? {
        guard pending[model] == nil else { return nil }
        let ticket = UUID()
        pending[model] = ticket
        return ticket
    }

    mutating func accept(_ ticket: UUID, for model: CastModel) -> Bool {
        guard pending[model] == ticket else { return false }
        pending.removeValue(forKey: model)
        return true
    }
}

private final class CastActor {
    let slot: String
    let model: CastModel
    var anchor: CastAnchor
    var motion: CastAnimator
    var preview: CastPreview?
    private var from, target: Float
    private var began: Double
    var currentClip: CastClip { motion.clip }

    init(_ name: CastModel, slot: String, anchor: CastAnchor, clip: CastClip, fill: Float, now: Double) {
        self.slot = slot
        model = name
        self.anchor = anchor
        motion = CastAnimator(clip,at: now)
        from = fill
        target = fill
        began = now
    }

    func amount(_ now: Double, reduced: Bool) -> Float {
        if reduced { return target }
        return from+(target-from)*clamp(Float((now-began)/1.2))
    }

    func fill(_ value: Float, at now: Double, reduced: Bool) {
        from = amount(now,reduced: reduced)
        target = value
        began = now
    }
}

private struct CastDraw {
    var bounds, options: V4
    let figure: CastFigure
    let frame: CastFrame
    let bones: [CastMatrix]
}

/// All UIKit, Flutter and test launch paths feed the same command model.
/// Rendering uses the scheduled display time. No per-frame channel traffic.
final class CastStage {
    private let display: DisplayLoop
    private let loader: CastLoader
    private let worker = DispatchQueue(label: "Cast assets",qos: .userInitiated)
    private var residents: [CastModel:CastFigure] = [:]
    private var loading = CastLoads()
    private var fallback = Set<CastModel>()
    private var shadow: MTLRenderPipelineState?
    private var actors = [CastActor]()
    private var draws = [CastDraw]()
    private var stills = [CastStill]()
    private var reel: CastReel?
    private(set) var moving = false
    var visible: Bool { !draws.isEmpty }
    var reportStills: (([CastStill]) -> Void)?

    init(store: TextureStore, display: DisplayLoop) {
        self.display = display
        loader = CastLoader(store: store)
    }

    private func request(_ model: CastModel, retry: Bool = false) {
        guard residents[model] == nil, retry || !fallback.contains(model),
              let ticket = loading.begin(model) else { return }
        worker.async { [loader,display,weak self] in
            let result = Result { try autoreleasepool { try loader.load(model) } }
            display.post { [weak self] in
                guard let self, self.loading.accept(ticket,for: model) else { return }
                self.complete(model,result)
            }
        }
    }

    private func complete(_ model: CastModel, _ result: Result<(CastFigure,MTLRenderPipelineState),Error>) {
        switch result {
        case .success(let pair):
            residents[model] = pair.0
            shadow = pair.1
            // A recovery resumes the existing clock. Never replay a
            // completed landing just because we unloaded the mesh.
            if fallback.remove(model) == nil {
                let now = CACurrentMediaTime()
                for a in actors where a.model == model { a.motion.beginPlayback(at: now) }
            }
        case .failure(let error):
            fallback.insert(model)
            print("Cast fallback for \(model.rawValue) (\(error))")
        }
    }

    private func releaseModels() {
        loading = CastLoads()
        draws.removeAll()
        residents.removeAll()
    }

    func memoryWarning() {
        releaseModels()
        // Keep the stills on screen even during a retry. Restoring a
        // single actor must not remove the other actors' fallbacks.
        fallback = Set(CastModel.allCases)
    }

    @discardableResult
    func apply(_ command: CastCommand, now: Double, reduced: Bool) -> Bool {
        func find(_ key: String) -> CastActor? { actors.first { $0.slot == key } }
        switch command {
        case .prepare(let name):
            request(name,retry: true)
        case .preview(let enabled):
            // Empty slot names are reserved on the native side. Previewing
            // never overwrites a Flutter placement or a measured launch.
            guard reel == nil else { return false }
            if enabled {
                if find("") != nil { return true }
                guard actors.count < 16 else { return false }
                let a = CastActor(.mascot,slot: "",anchor: .hero,clip: .welcome,fill: 0,now: now)
                a.preview = CastPreview()
                actors.append(a)
                request(.mascot)
            } else {
                actors.removeAll { $0.preview != nil }
                if actors.isEmpty { releaseModels() }
            }
        case .place(let slot,let name,let anchor,let clip,let fill):
            if let a = find(slot), a.model == name {
                a.anchor = anchor
                if clip != a.currentClip { a.motion.play(clip,at: now,reduced: reduced) }
                a.fill(fill,at: now,reduced: reduced)
            } else {
                guard actors.count < 16 || find(slot) != nil else { return false }
                actors.removeAll { $0.slot == slot }
                actors.append(CastActor(name,slot: slot,anchor: anchor,clip: clip,fill: fill,now: now))
            }
            request(name)
        case .play(let slot,let clip):
            guard let a = find(slot) else { return false }
            a.motion.play(clip,at: now,reduced: reduced)
        case .score(let slot):
            guard let a = find(slot) else { return false }
            a.motion.score(at: now)
        case .fill(let slot,let value):
            guard let a = find(slot) else { return false }
            a.fill(value,at: now,reduced: reduced)
        case .clear(let slot):
            actors.removeAll { slot == nil || $0.slot == slot }
            if slot == nil {
                releaseModels()
                fallback.removeAll()
            }
        }
        return true
    }

    /// Instrumented launches can load synchronously before the first tick.
    /// Real displays use the asynchronous path above, including prewarming.
    func configure(_ env: [String:String]) {
        guard let demo = CastReel(env) else { return }
        reel = demo
        if demo.control { return }
        if demo.fault {
            fallback.insert(demo.model)
        } else {
            complete(demo.model,Result { try loader.load(demo.model) })
        }
        print("Cast \(demo.model.rawValue) \(residents[demo.model]?.triangles ?? 0) triangles")
    }

    func begin(at t: Double) {
        guard let reel else { return }
        reel.start = t+reel.delay
        if !reel.control {
            apply(.place("demo",reel.model,reel.anchor,reel.initial,0.74),now: reel.start,reduced: false)
        }
    }

    func sample(now: Double, view: Projection, hot: Bool, reduced: Bool) -> CastReading? {
        moving = false
        guard !actors.isEmpty || !stills.isEmpty || !draws.isEmpty || reel != nil else { return nil }
        draws.removeAll(keepingCapacity: true)
        let time = reel?.tick(now,stage: self,reduced: reduced) ?? now
        let quiet = reduced || reel?.reduced == true
        var flat = [CastStill]()
        var triangles = 0
        for a in actors {
            let anchor = a.preview?.anchor(in: view) ?? a.anchor, h = anchor.height
            guard let p = anchor.resolve(view) else { continue }
            if hot || fallback.contains(a.model) || reel?.flat == true {
                // The untrimmed Paper square includes ~18% transparent margin.
                let size = h*1.22
                let rect = CGRect(x: CGFloat(p.x-0.47*size),y: CGFloat(p.y-0.89*size),
                                  width: CGFloat(size),height: CGFloat(size))
                flat.append(CastStill(slot: a.slot,model: a.model,rect: rect))
                continue
            }
            guard let figure = residents[a.model] else { continue }
            a.preview?.advance(&a.motion,at: time,reduced: quiet)
            let pose = a.motion.pose(at: time,reduced: quiet)
            let angle = !quiet ? reel?.angle ?? 0 : 0
            var frame = CastFrame(model: anchor.model(view,foot: p,rise: pose.rise,angle: angle))
            frame.expression = pose.expression
            frame.mesh.z = quiet ? 0 : Float((time-(reel?.start ?? a.motion.started)).truncatingRemainder(dividingBy: 600))
            frame.mesh.w = a.motion.shine(at: time,reduced: quiet)
            frame.detail = pose.detail
            frame.detail.x = a.amount(time,reduced: quiet)
            frame.accent = pose.accent
            let shape = V4(p.x/view.size.x,p.y/view.size.y,0.49*h/view.size.x,0.074*h/view.size.y)
            let options = V4(pose.shadow,anchor.plane == .card ? 0 : 1,a.model == .mascot ? 1 : 0,0)
            draws.append(CastDraw(bounds: shape,options: options,figure: figure,frame: frame,
                                  bones: pose.matrices(figure.joints)))
            moving = !quiet
            triangles += figure.triangles
        }
        if flat != stills {
            stills = flat
            reportStills?(flat)
        }
        guard let reel else { return nil }
        moving = true // The off control must request the same rate.
        return CastReading(actor: reel.control ? "off" : reel.model.rawValue,
                           clip: reel.action,time: time-reel.start,count: draws.count,
                           triangles: triangles,stills: flat.count)
    }

    func encode(_ encoder: MTLRenderCommandEncoder, shadowDepth: MTLDepthStencilState,
                solidDepth: MTLDepthStencilState) {
        guard let shadow, !draws.isEmpty else { return }
        encoder.setDepthStencilState(shadowDepth)
        encoder.setRenderPipelineState(shadow)
        for var draw in draws {
            encoder.setVertexBytes(&draw.bounds,length: 16,index: 5)
            encoder.setFragmentBytes(&draw.options,length: 16,index: 5)
            encoder.drawPrimitives(type: .triangleStrip,vertexStart: 0,vertexCount: 4)
        }
        encoder.setDepthStencilState(solidDepth)
        for draw in draws { draw.figure.encode(encoder,frame: draw.frame,bones: draw.bones) }
    }
}
