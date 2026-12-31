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
        guard name != .snowGauge || model.sockets != nil,
              name != .mascot || model.hands != nil else { throw CastMesh.Failure.skin }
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
    var level: CastLevel
    var currentClip: CastClip { motion.clip }
    var pending: CastInteraction?
    var waitedForGauge = false
    var paired: Bool {
        pending != nil || motion.action != nil || (model == .mascot && currentClip == .gauge)
    }

    func bind(_ figure: CastFigure, gauge: CastFigure?, at now: Double, reduced: Bool) {
        if model.rawValue.hasSuffix("Avatar") { motion.portrait = figure.joints }
        motion.hands = figure.hands
        if gauge == nil && paired {
            waitedForGauge = true
        } else if waitedForGauge {
            // A placement can win the race with prewarming. Snapshot the
            // currently visible pose before binding the newly arrived rig.
            if currentClip == .gauge && motion.action == nil && pending == nil {
                motion.play(.gauge,at: now,reduced: reduced)
            }
            waitedForGauge = false
        }
        motion.sockets = gauge?.sockets
        motion.value = level.read(now,reduced: reduced)
        if motion.sockets != nil, let pending {
            motion.interact(pending,at: now,reduced: reduced)
            self.pending = nil
            if preview != nil { motion.beginPlayback(at: now) }
        }
    }

    init(_ name: CastModel, slot: String, anchor: CastAnchor, clip: CastClip, fill: Float, now: Double) {
        self.slot = slot
        model = name
        self.anchor = anchor
        motion = CastAnimator(clip,at: now)
        motion.model = name.rawValue
        level = CastLevel(fill,model: name.rawValue)
    }

    func beginPlayback(at now: Double) {
        motion.beginPlayback(at: now)
        if preview?.moves.isEmpty == true && model != .mascot {
            level.rise(at: now+0.2)
        }
    }
}

private struct CastDraw {
    var bounds, options: V4
    let foreground: Bool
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
    var hasForeground: Bool { draws.contains(where: \.foreground) }
    var reportStills: (([CastStill]) -> Void)?

    /// Flutter lays out variable-width city pills on either side of a
    /// reported roof. Reserve their rows for the whole motion, including
    /// loading and the still fallback, so a jump never flickers a label.
    /// Metal markers, bars and duel lettering use the exact mesh instead.
    func reservedLabelRows(in view: Projection) -> [ClosedRange<Float>] {
        actors.compactMap { actor in
            let anchor = actor.preview?.anchor(in: view,for: actor.model) ?? actor.anchor
            guard !anchor.allowCityOverlap, let foot = anchor.resolve(view) else { return nil }
            let h = anchor.height
            guard foot.x >= -1.5*h, foot.x <= view.size.x+1.5*h else { return nil }
            // Include the 40 pt welcome drop and the higher landing confetti.
            let rise = actor.model == .mascot ? max(1.25*h+40,1.6*h) : 1.25*h
            return (foot.y-rise)...(foot.y+0.25*h)
        }
    }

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
                for a in actors where a.model == model { a.beginPlayback(at: now) }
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

    /// Transfer scene state only. Old requests, meshes and pipelines
    /// belong to the retired queue. A landing must not start a second time.
    func resume(from old: CastStage) {
        actors = old.actors
        reel = old.reel
        stills = old.stills
        old.actors = []
        old.reel = nil
        var needed = Set(actors.map(\.model))
        if actors.contains(where: { $0.paired || ($0.preview != nil && $0.model == .mascot) }) {
            needed.insert(.snowGauge)
        }
        fallback = needed
        for model in needed { request(model,retry: true) }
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
        case .previewGauge(let move,let reading):
            guard reel == nil, actors.count < 16 || find("") != nil else { return false }
            let moves = move.map { [$0] } ?? CastInteraction.allCases.filter { $0 != .nudge }
            let name: CastModel = move == .nudge ? .yetiAvatar : .mascot
            let a = CastActor(name,slot: "",anchor: .hero,clip: .wave,fill: move == .hug ? 1 : reading,now: now)
            a.preview = CastPreview(moves: moves,reading: reading)
            a.pending = moves.first
            actors.removeAll { $0.preview != nil }
            actors.append(a)
            request(name)
            request(.snowGauge)
        case .preview(let enabled,let name,let reading):
            // Empty slot names are reserved on the native side. Previewing
            // never overwrites a Flutter placement or a measured launch.
            guard reel == nil else { return false }
            if enabled {
                guard actors.count < 16 || find("") != nil else { return false }
                actors.removeAll { $0.preview != nil }
                let a = CastActor(name,slot: "",anchor: .hero,clip: .welcome,fill: reading,now: now)
                a.preview = CastPreview()
                a.beginPlayback(at: now)
                actors.append(a)
                request(name)
                if name == .mascot { request(.snowGauge) }
            } else {
                actors.removeAll { $0.preview != nil }
                if actors.isEmpty { releaseModels() }
            }
        case .place(let slot,let name,let anchor,let clip,let fill):
            if let a = find(slot), a.model == name {
                a.anchor = anchor
                // Layout changes must not restart an active interaction.
                if name == .mascot && clip != a.currentClip {
                    a.pending = nil
                    a.motion.play(clip,at: now,reduced: reduced)
                }
                a.level.set(fill,at: now,reduced: reduced)
            } else {
                guard actors.count < 16 || find(slot) != nil else { return false }
                actors.removeAll { $0.slot == slot }
                actors.append(CastActor(name,slot: slot,anchor: anchor,clip: clip,fill: fill,now: now))
            }
            request(name)
            if name == .mascot && clip == .gauge { request(.snowGauge) }
        case .interact(let slot,let action,let reading):
            guard let a = find(slot),
                  action == .nudge ? a.model.rawValue.hasSuffix("Avatar") : a.model == .mascot else { return false }
            if let value = reading ?? (action == .hug ? 1 : nil) {
                a.level.set(value,at: now,reduced: reduced)
            }
            request(.snowGauge)
            a.pending = action
            if let figure = residents[a.model] {
                a.bind(figure,gauge: residents[.snowGauge],at: now,reduced: reduced)
            }
        case .play(let slot,let clip):
            guard let a = find(slot), a.model == .mascot else { return false }
            a.pending = nil
            if clip == .gauge { request(.snowGauge) }
            a.motion.play(clip,at: now,reduced: reduced)
        case .score(let slot):
            guard let a = find(slot) else { return false }
            a.motion.score(at: now)
        case .fill(let slot,let value):
            guard let a = find(slot) else { return false }
            a.level.set(value,at: now,reduced: reduced)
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
            if demo.needsProp {
                complete(.snowGauge,Result { try loader.load(.snowGauge) })
            }
        }
        print("Cast \(demo.model.rawValue) \(residents[demo.model]?.triangles ?? 0) triangles")
    }

    func begin(at t: Double) {
        guard let reel else { return }
        reel.start = t+reel.delay
        if !reel.control {
            apply(.place("demo",reel.model,reel.anchor,reel.initial,reel.fill),now: reel.start,reduced: false)
            if let move = reel.move {
                apply(.interact("demo",move,reel.fill),now: reel.start,reduced: reel.reduced)
                actors.first { $0.slot == "demo" }?.motion.beginPlayback(at: reel.start)
            }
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
            let anchor = a.preview?.anchor(in: view,for: a.model) ?? a.anchor, h = anchor.height
            guard let p = anchor.resolve(view) else { continue }
            if hot || fallback.contains(a.model) || reel?.flat == true ||
                (a.paired && fallback.contains(.snowGauge)) {
                let center = a.paired ? p-V2(0.215*h,0) : p
                let rect = a.model.fit.rect(at: center,height: h)
                flat.append(CastStill(slot: a.slot,model: a.model,rect: rect))
                if a.paired {
                    let rect = CastModel.snowGauge.fit.rect(at: p+V2(0.46*h,0),height: h*0.62)
                    flat.append(CastStill(slot: a.slot+"\u{0}prop",model: .snowGauge,rect: rect))
                }
                continue
            }
            guard let figure = residents[a.model] else { continue }
            let gauge = residents[.snowGauge]
            a.bind(figure,gauge: gauge,at: time,reduced: quiet)
            if a.pending != nil && a.preview != nil { continue }
            if let preview = a.preview, a.model == .mascot || a.motion.action != nil {
                let before = a.motion.action
                preview.advance(&a.motion,at: time,reduced: quiet)
                if before != a.motion.action {
                    a.level.set(a.motion.action == .hug ? 1 : preview.reading,at: time,reduced: quiet)
                }
            }
            let reading = a.motion.value
            let elapsed = max(0,time-(reel?.start ?? a.motion.started))
            let clock = quiet ? 0 : Float(elapsed.truncatingRemainder(dividingBy: 600))
            let pose = a.model == .mascot || a.motion.action != nil
                ? a.motion.pose(at: time,reduced: quiet)
                : CastPose.object(figure.joints,fill: reading,at: clock,still: quiet,model: a.model.rawValue,
                                  response: a.level.response(time,reduced: quiet))
            let angle = !quiet ? reel?.angle ?? 0 : 0
            let fit = a.model.fit
            var frame = CastFrame(model: anchor.model(view,foot: p,rise: pose.rise,angle: angle,pitch: fit.pitch))
            frame.expression = pose.expression
            frame.mesh.z = quiet ? 0 : pose.studio ?? clock
            let event = quiet ? 0 : a.motion.shine(at: time,reduced: false)
            frame.mesh.w = quiet ? 0 : max(pose.light,event)
            frame.detail = pose.detail
            frame.detail.x = reading
            frame.accent = pose.accent
            if event > pose.light { frame.accent.z = a.motion.reflection(at: time) }
            let plane: Float = anchor.plane == .card ? 0 : 1
            if let prop = pose.prop, let gauge {
                let paired = prop.pose
                var tool = CastFrame(model: frame.model*prop.matrix)
                tool.mesh.z = frame.mesh.z
                tool.mesh.w = quiet ? 0 : max(event,prop.glint)
                tool.detail = paired.detail
                tool.accent = paired.accent
                if event > prop.glint { tool.accent.z = a.motion.reflection(at: time) }
                let foot = p+V2(prop.floor.x,-prop.floor.y)*h*0.5
                let radius = CastModel.snowGauge.fit.shadow*prop.size*h
                let contact = V4(foot.x/view.size.x,foot.y/view.size.y,radius/view.size.x,0.074*h*prop.size/view.size.y)
                draws.append(CastDraw(bounds: contact,options: V4(prop.shadow,plane,0,0),
                                      foreground: !anchor.allowCityOverlap,
                                      figure: gauge,frame: tool,bones: paired.matrices(gauge.joints)))
                triangles += gauge.triangles
            }
            let center = p+V2(pose["base"].shift.x*h*0.5,0)
            let shape = V4(center.x/view.size.x,center.y/view.size.y,fit.shadow*h*pose.shadowWidth/view.size.x,0.074*h/view.size.y)
            let options = V4(pose.shadow,plane,a.model == .mascot ? 1 : 0,0)
            draws.append(CastDraw(bounds: shape,options: options,foreground: !anchor.allowCityOverlap,
                                  figure: figure,frame: frame,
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

    /// All shadows belong to the ground. Only opt-in actors share its
    /// occlusion with the columns. Keep a prop and its hands in one group.
    func encodeScene(_ encoder: MTLRenderCommandEncoder, shadowDepth: MTLDepthStencilState,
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
        for draw in draws where !draw.foreground {
            draw.figure.encode(encoder,frame: draw.frame,bones: draw.bones)
        }
    }

    func encodeForeground(_ encoder: MTLRenderCommandEncoder) {
        for draw in draws where draw.foreground {
            draw.figure.encode(encoder,frame: draw.frame,bones: draw.bones)
        }
    }
}
