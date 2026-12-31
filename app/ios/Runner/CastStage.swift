import Foundation
import MetalKit
import simd

/// Owned exclusively by the asset queue. Compiling the optional program
/// and decoding packages never blocks the display loop in the game.
private final class CastLoader {
    let store: TextureStore
    private var library: MTLLibrary?
    private var shadow: MTLRenderPipelineState?
    let cues: CastCueLibrary
    private struct CachedPiece { weak var figure: CastFigure? }
    private var pieces = [String:CachedPiece]()

    init(store: TextureStore) {
        self.store = store
        cues = CastCueLibrary(assets: store.assets)
    }

    func load(_ name: CastModel) throws -> (CastFigure,MTLRenderPipelineState) {
        let pair = try load(stem: name.rawValue)
        guard name != .snowGauge || pair.0.sockets != nil,
              name != .mascot || pair.0.hands != nil else { throw CastMesh.Failure.skin }
        // Mirror matches share geometry. Each draw still supplies its own
        // skin matrices and facial expression.
        pieces[name.rawValue] = CachedPiece(figure: pair.0)
        return pair
    }

    func prepare(_ request: CastCueRequest, model: CastModel, joints: [CastMesh.Joint]) throws
        -> (CastTracks,CastFigure?) {
        let tracks = try cues.load(request,model: model,joints: joints)
        guard let part = tracks.companion else { return (tracks,nil) }
        let figure = try pieces[part.rig]?.figure ?? load(stem: part.rig).0
        try part.check(model: part.rig,bones: figure.joints)
        pieces[part.rig] = CachedPiece(figure: figure)
        return (tracks,figure)
    }

    private func load(stem: String) throws -> (CastFigure,MTLRenderPipelineState) {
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
        let bytes = try store.assets.load("cast/\(stem).cast")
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

/// The command receipt and the first complete phrase have different
/// clocks. Only a decoded take can supply a cue name. A caller's free-form
/// slot or an unknown asset key must never enter the log.
struct CastAction {
    let action: String
    let model: CastModel?
    let began: Double
    var clip: CastClip?
    var move: CastInteraction?

    func due(at time:Double, motion:CastAnimator, playback:CastPlayback?, quiet:Bool) -> Bool {
        if quiet { return true }
        if let playback {
            return playback.elapsed(at:time)*600+1e-6 >= Double(playback.tracks.primary.duration)
        }
        if action == "preview" || action == "previewGauge" { return true }
        if let move = motion.action { return time-motion.started >= Double(move.duration) }
        return model != .mascot || time-motion.started >= Double(motion.clip.period)
    }

    func event(_ phase:String, at now:Double, verified:CastPlayback? = nil) -> [String:Any] {
        var values:[String:Any] = ["action":action,"model":model?.rawValue ?? "unknown","phase":phase]
        values["clip"] = clip?.rawValue
        values["move"] = move?.rawValue
        values["cue"] = verified?.tracks.primary.name
        if phase == "cancel" || phase == "finish" { values["duration_ms"] = GlobeGesture.ms(now-began) }
        return values
    }
}

private final class CastActor {
    var activity: CastAction?

    // An animated actor completes on its first submitted final pose. Loops
    // complete once per invocation. During a deferred load or a held pose,
    // neither the circuit clock nor a repeated frame can finish the action.
    func complete(at time: Double, quiet: Bool) -> Bool {
        guard let activity, !awaitingTake, pending == nil, !waitedForGauge else { return false }
        return activity.due(at:time,motion:motion,playback:playback,quiet:quiet)
    }

    let slot: String
    let model: CastModel
    var anchor: CastAnchor
    var motion: CastAnimator
    var preview: CastPreview?
    var level: CastLevel
    var currentClip: CastClip { motion.clip }
    var pending: CastInteraction?
    var waitedForGauge = false
    var cue: CastCueRequest?
    var ticket: UUID?
    var awaitingTake = false
    var playback: CastPlayback?
    var companion: CastFigure?
    var lastPose: CastPose?
    var lastCompanionPose: CastPose?
    private var outgoing: CastPose?
    private var switchedAt: Double?

    func transition() {
        outgoing = lastPose
        switchedAt = nil
    }

    func blend(_ next: CastPose, at time: Double, reduced: Bool) -> CastPose {
        var result = next
        if let source = outgoing, !reduced {
            let start = switchedAt ?? time
            switchedAt = start
            // All authored impacts follow this short transition. Do not
            // stretch a take or offset its companion to blend an interruption.
            let dt = Float(time-start)
            if dt < 0.08 {
                result = source.mix(next,CastBeat.ease(0,0.08,max(0,dt)))
            } else { outgoing = nil }
        } else { outgoing = nil }
        lastPose = result
        return result
    }

    func cancelCue() {
        if playback != nil { transition() }
        cue = nil
        awaitingTake = false
        playback = nil
        companion = nil
        lastCompanionPose = nil
        ticket = nil
    }

    var paired: Bool {
        guard cue == nil else { return false }
        return pending != nil || motion.action != nil || (model == .mascot && currentClip == .gauge)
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
    private var demoTracks: (CastTracks,CastFigure?)?
    private(set) var moving = false
    var visible: Bool { !draws.isEmpty }
    var hasForeground: Bool { draws.contains(where: \.foreground) }
    var reportStills: (([CastStill]) -> Void)?
    var reportHit: (([String:Any]) -> Void)?
    var reportAction: (([String:Any]) -> Void)?
    private var finishes = [(CastActor,Double)]()

    private func finish(_ actor: CastActor, at time: Double) {
        guard let action = actor.activity else { return }
        actor.activity = nil
        reportAction?(action.event("finish",at:time,verified:actor.playback))
    }
    private var contacts = [(CastPlayback,Double,Bool)]()

    func committed() {
        for (playback,now,reduced) in contacts {
            playback.committed(at: now,reduced: reduced) { hit in
                if !playback.slot.isEmpty { reportHit?(hit) }
            }
        }
        contacts.removeAll(keepingCapacity: true)
        for (actor,time) in finishes { finish(actor,at:time) }
        finishes.removeAll(keepingCapacity:true)
    }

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

    /// The existing cast is transparent to game input. Classify taps on
    /// visible city plates or models without introducing a new touch layer.
    func toy(at point: V2, in view: Projection) -> String? {
        for actor in actors.reversed() where actor.model.isCity {
            guard residents[actor.model] != nil && !actor.awaitingTake ||
                    stills.contains(where: { $0.slot == actor.slot && $0.model == actor.model }) else { continue }
            let anchor = actor.preview?.anchor(in:view,for:actor.model) ?? actor.anchor
            guard let foot = anchor.resolve(view) else { continue }
            let rect = actor.model.fit.rect(at:foot,height:anchor.height)
            if rect.contains(CGPoint(x:CGFloat(point.x),y:CGFloat(point.y))) {
                return actor.model.cityID
            }
        }
        return nil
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
            for actor in actors where actor.model == model && actor.cue != nil {
                bindCue(actor)
            }
        case .failure(let error):
            fallback.insert(model)
            print("Cast fallback for \(model.rawValue) (\(error))")
        }
    }

    /// Wait for the primary rig and its optional companion, then start
    /// both on the same display tick. A superseded worker cannot restart
    /// a cleared or replaced slot, or deliver its impact.
    private func cue(_ request: CastCueRequest, on actor: CastActor, restart: Bool) {
        if restart || actor.cue != request {
            actor.ticket = nil
            actor.cue = request
            actor.awaitingTake = true
            // Hold BOTH poses while loading the next beat. Drop the old
            // clock immediately so an interrupted take cannot emit a hit.
            actor.playback = nil
        } else if actor.playback != nil || actor.ticket != nil { return }
        bindCue(actor)
    }

    private func bindCue(_ actor: CastActor) {
        guard let request = actor.cue, let figure = residents[actor.model],
              actor.ticket == nil,
              actor.awaitingTake || actor.playback?.tracks.companion != nil else { return }
        let ticket = UUID()
        actor.ticket = ticket
        let joints = figure.joints, model = actor.model
        worker.async { [loader,display,weak actor,weak self] in
            let result = Result { try autoreleasepool {
                try loader.prepare(request,model: model,joints: joints)
            } }
            display.post { [weak self,weak actor] in
                guard let self, let actor, actor.ticket == ticket,
                      self.actors.contains(where: { $0 === actor }) else { return }
                actor.ticket = nil
                switch result {
                case .success(let (tracks,piece)):
                    // Recovery replaces only the GPU piece. Keep the CPU
                    // playhead and its consumed contacts through a reset.
                    if actor.awaitingTake {
                        actor.transition()
                        actor.playback = CastPlayback(tracks,slot: actor.slot)
                        actor.awaitingTake = false
                    }
                    if actor.companion !== piece { actor.lastCompanionPose = nil }
                    actor.companion = piece
                case .failure:
                    // An older bundle may have only the ordinary clip.
                    actor.cancelCue()
                    if !actor.motion.celebrated {
                        actor.motion.beginPlayback(at: CACurrentMediaTime())
                    }
                }
            }
        }
    }

    private func releaseModels() {
        contacts.removeAll()
        finishes.removeAll()
        for a in actors {
            a.ticket = nil
            a.companion = nil
            a.lastCompanionPose = nil
        }
        worker.async { [loader] in loader.cues.trim() }
        loading = CastLoads()
        draws.removeAll()
        residents.removeAll()
    }

    /// Transfer scene state only. Old requests, meshes and pipelines
    /// belong to the retired queue. A landing must not start a second time.
    func resume(from old: CastStage) {
        old.releaseModels()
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
        guard let reportAction, reel == nil else { return perform(command,now:now,reduced:reduced) }
        func find(_ key:String) -> CastActor? { actors.first { $0.slot == key } }
        var slot: String?
        var timed = false
        var keepsMotion = false
        let record: CastAction
        switch command {
        case .place(let key,let model,let anchor,let clip,let fill,let take):
            slot = key
            timed = true
            if let old = find(key), old.model == model, old.cue == take,
               model != .mascot || old.currentClip == clip {
                // Flutter may follow a moving widget on every frame. Apply
                // its latest bounds without reporting another action. The
                // first placement still owns its eventual finish or cancel.
                if old.level.target == fill, old.anchor.plane == anchor.plane,
                   old.anchor.allowCityOverlap == anchor.allowCityOverlap {
                    return perform(command,now:now,reduced:reduced)
                }
                // A changed reading or display policy deserves an
                // acknowledgement while the original take keeps playing.
                keepsMotion = true
            }
            record = CastAction(action:"place",model:model,began:now,clip:model == .mascot ? clip : nil)
        case .play(let key,let clip,_):
            slot = key
            timed = true
            let model = find(key)?.model
            record = CastAction(action:"play",model:model,began:now,clip:model == .mascot ? clip : nil)
        case .interact(let key,let move,_):
            slot = key
            timed = true
            record = CastAction(action:"interact",model:find(key)?.model,began:now,move:move)
        case .clear(let key):
            slot = key
            record = CastAction(action:"clear",model:key.flatMap { find($0)?.model },began:now)
        case .score(let key):
            record = CastAction(action:"score",model:find(key)?.model,began:now)
        case .fill(let key,_):
            record = CastAction(action:"fill",model:find(key)?.model,began:now)
        case .prepare(let model):
            record = CastAction(action:"prepare",model:model,began:now)
        case .preview(let enabled,let model,_):
            slot = ""
            timed = enabled
            record = CastAction(action:enabled ? "preview" : "clear",model:enabled ? model : find("")?.model,began:now)
        case .previewGauge(let move,_):
            slot = ""
            timed = true
            record = CastAction(action:"previewGauge",model:move == .nudge ? .yetiAvatar : .mascot,began:now,move:move)
        }
        let old = slot.flatMap(find)
        let previousTake = old?.playback
        let clearing = record.action == "clear" && slot == nil ? actors : []
        guard perform(command,now:now,reduced:reduced) else {
            reportAction(record.event("reject",at:now))
            return false
        }
        func cancel(_ actor: CastActor, _ take:CastPlayback?) {
            if let current = actor.activity {
                reportAction(current.event("cancel",at:now,verified:take))
                actor.activity = nil
            }
        }
        for actor in clearing { cancel(actor,actor.playback) }
        if !keepsMotion, let old { cancel(old,previousTake) }
        if timed { reportAction(record.event("start",at:now)) }
        if timed && !keepsMotion, let slot, let actor = find(slot) {
            actor.activity = record
        } else {
            // Acknowledgements of one-off commands. Prepare requests I/O,
            // fill and score set their targets, clear removes the actor.
            reportAction(record.event("finish",at:now,verified:keepsMotion ? old?.playback : nil))
        }
        return true
    }

    private func perform(_ command: CastCommand, now: Double, reduced: Bool) -> Bool {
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
                if let key = name.reveal, let request = CastCueRequest(["cue":key]) {
                    cue(request,on:a,restart:true)
                }
            } else {
                actors.removeAll { $0.preview != nil }
                if actors.isEmpty { releaseModels() }
            }
        case .place(let slot,let name,let anchor,let clip,let fill,let take):
            if let a = find(slot), a.model == name {
                a.anchor = anchor
                // Layout changes must not restart an active interaction.
                if take == nil && a.cue != nil { a.cancelCue() }
                if take != nil { a.pending = nil }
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
            if let take, let actor = find(slot) {
                cue(take,on: actor,restart: false)
            }
            if name == .mascot && clip == .gauge { request(.snowGauge) }
        case .interact(let slot,let action,let reading):
            guard let a = find(slot),
                  action == .nudge ? a.model.rawValue.hasSuffix("Avatar") : a.model == .mascot else { return false }
            if let value = reading ?? (action == .hug ? 1 : nil) {
                a.level.set(value,at: now,reduced: reduced)
            }
            a.cancelCue()
            request(.snowGauge)
            a.pending = action
            if let figure = residents[a.model] {
                a.bind(figure,gauge: residents[.snowGauge],at: now,reduced: reduced)
            }
        case .play(let slot,let clip,let take):
            guard let a = find(slot), a.model == .mascot || take != nil else { return false }
            a.pending = nil
            if let take { cue(take,on: a,restart: true) } else { a.cancelCue() }
            if a.model == .mascot && clip == .gauge { request(.snowGauge) }
            if a.model == .mascot || a.motion.action != nil {
                a.motion.play(clip,at: now,reduced: reduced)
            }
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
            if let cue = demo.cue, let model = residents[demo.model] {
                demoTracks = try? loader.prepare(cue,model: demo.model,joints: model.joints)
            }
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
            if let cue = reel.cue, let (tracks,piece) = demoTracks,
               let actor = actors.first(where: { $0.slot == "demo" }) {
                actor.cue = cue
                actor.companion = piece
                actor.playback = CastPlayback(tracks,slot: actor.slot)
                actor.playback?.begin(at: reel.start)
                demoTracks = nil
            } else if let move = reel.move {
                apply(.interact("demo",move,reel.fill),now: reel.start,reduced: reel.reduced)
                actors.first { $0.slot == "demo" }?.motion.beginPlayback(at: reel.start)
            }
        }
    }

    func sample(now: Double, view: Projection, hot: Bool, reduced: Bool) -> CastReading? {
        moving = false
        finishes.removeAll(keepingCapacity:true)
        contacts.removeAll(keepingCapacity: true)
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
                // The host will receive the still without a Metal cast pass.
                finish(a,at:time)
                if a.paired {
                    let rect = CastModel.snowGauge.fit.rect(at: p+V2(0.46*h,0),height: h*0.62)
                    flat.append(CastStill(slot: a.slot+"\u{0}prop",model: .snowGauge,rect: rect))
                }
                continue
            }
            guard let figure = residents[a.model] else { continue }
            guard !a.awaitingTake || a.lastPose != nil,
                  a.playback?.tracks.companion == nil || a.companion != nil else { continue }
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
            func object() -> CastPose {
                CastPose.object(figure.joints,fill: reading,at: clock,still: quiet,model: a.model.rawValue,
                                response: a.level.response(time,reduced: quiet))
            }
            let take = a.playback
            take?.begin(at: time)
            if a.complete(at:time,quiet:quiet) { finishes.append((a,time)) }
            let pair = take?.sample(at: time,quiet: quiet,city: object())
            let pose: CastPose
            if a.awaitingTake, let held = a.lastPose {
                pose = held
            } else {
                let target = pair?.0 ?? (a.model == .mascot || a.motion.action != nil
                    ? a.motion.pose(at: time,reduced: quiet) : object())
                pose = a.blend(target,at: time,reduced: quiet)
            }
            if let take, take.hasContacts { contacts.append((take,time,quiet)) }
            let angle = !quiet ? reel?.angle ?? 0 : 0
            let fit = a.model.fit
            var frame = CastFrame(model: anchor.model(view,foot: p,rise: pose.rise,angle: angle,pitch: fit.pitch))
            frame.expression = pose.expression
            frame.mesh.z = quiet && take == nil ? 0 : pose.studio ?? clock
            let event = quiet ? 0 : a.motion.shine(at: time,reduced: false)
            frame.mesh.w = quiet ? 0 : max(pose.light,event)
            frame.detail = pose.detail
            // Authored meter takes can key the fill itself.
            if take == nil && !a.awaitingTake { frame.detail.x = reading }
            frame.accent = pose.accent
            if event > pose.light { frame.accent.z = a.motion.reflection(at: time) }
            let plane: Float = anchor.plane == .card ? 0 : 1
            if !a.awaitingTake { a.lastCompanionPose = pair?.1 }
            if let paired = a.lastCompanionPose, let piece = a.companion {
                // Authored in the hero's space. Do not re-fit, duplicate
                // the contact shadow or apply a second camera transform.
                var tool = CastFrame(model: frame.model)
                tool.mesh.z = paired.studio ?? clock
                tool.mesh.w = paired.light
                tool.expression = paired.expression
                tool.detail = paired.detail
                tool.accent = paired.accent
                draws.append(CastDraw(bounds: .zero,options: .zero,foreground: !anchor.allowCityOverlap,
                                      figure: piece,frame: tool,bones: paired.matrices(piece.joints)))
                triangles += piece.triangles
            } else if let prop = pose.prop, let gauge {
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
            moving = moving || (!quiet && (a.model.isCity || take?.moving(at: time) != false || event > 0))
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
        for var draw in draws where draw.bounds.z > 0 {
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
