import Flutter
import MetalKit

/// The display thread owns all mutable scene state. Map decoding runs on
/// workers and publishes complete textures between two draws.
final class GlobeScene {
    private let display: DisplayLoop
    private let layer: CAMetalLayer
    private var maximumHz = 60
    private var visible = false
    private var drawable = CGSize.zero
    var reducedMotion = false {
        didSet { duel?.reduced = reducedMotion || !look.on("flight") }
    }
    var emit: ((String, Any?) -> Void)?
    var haptic: ((CGFloat?) -> Void)?
    var diagnostic: ((String?) -> Void)?
    private var quality: AdaptiveQuality
    private var scenery = GameScenery()
    var gameSurface: ((Bool) -> Void)?
    private var cities: [CityPoint]
    private let draft: [Int]
    private var week: BarWeek?
    private(set) var mood = WelcomeMood()
    var bottomInset: CGFloat { week?.bottomInset ?? 0 }
    private var lineup: [Int] { week?.ids ?? draft }
    private var bars = CityBars()
    private var lastBarFrame: Double?
    private var local: CityWeather
    private var sources: CityWeatherSources
    private var navigation = GlobeNavigation()
    private var duel: DuelSession?
    private var lastView: Projection?
    private var lastRoll: Float = 0
    private var lastArc: DuelLine?
    private var lastLabels: DuelLabelFrame?
    private var lastSegment: V4 = .zero
    private var lastDots: Float = 1
    private var velocity = DuelVelocity()
    private var anchorEvents = AnchorEvents()
    private var attached = false
    private var firstFrame = FirstGlobeFrame()
    #if targetEnvironment(simulator)
    private let traceLabels = ProcessInfo.processInfo.environment["GLOBE_TRACE_LABELS"] == "1"
    private let traceTelemetry = ProcessInfo.processInfo.environment["GLOBE_TRACE_TELEMETRY"] == "1"
    #endif
    private var visibleBars: [CityBar] = []
    private var selected: Int?
    private var weatherStart = Double.infinity
    private var weatherPhase = ""
    private var weatherSecond = -1
    private var focused = false
    private var sheetActive = false {
        didSet {
            if sheetActive != oldValue { telemetry("sheet_active",["active":sheetActive]) }
        }
    }
    private var gesture = GlobeGesture()
    private var flight: GlobeFlight?
    private var duelSource = "button"
    private var nearRadar: Bool
    private var previousTouch, tapOrigin, lastTap: TouchSample?
    private var camera: GlobeCamera
    private var renderer: GlobeRenderer?
    private var look: Look
    private var started = CACurrentMediaTime()
    private var interaction = InteractionClock()
    private var active = true
    private var pacing: FramePacing
    private var wasInteracting = false
    private var budget = GlobeBudget()
    private var loadFailures = GlobeLoadFailures()
    private var lastResolution: GlobeResolution?
    private var lastWeather = GlobeWeatherVisible()
    private var probe: FrameProbe?
    private var report: FlutterResult?
    private var waitingForCool: Double?
    private var nominalSince: Double?
    private var startupError: FlutterError?
    private let assetWorker = DispatchQueue(label: "weather.images", qos: .utility)

    init(cities: [CityPoint], display: DisplayLoop, layer: CAMetalLayer, look: Look,
         pacing: FramePacing = FramePacing()) {
        self.pacing = pacing
        self.look = look
        quality = AdaptiveQuality(look.quality, zoom: look.pose.zoom)
        self.cities = cities
        draft = Array(cities.indices)
        local = CityWeather(cities: cities,study: look.weatherStudy)
        sources = CityWeatherSources(cities: cities)
        self.display = display
        self.layer = layer
        camera = GlobeCamera(pose: look.pose, at: CACurrentMediaTime())
        nearRadar = look.pose.nearRadar(retaining: false)
    }

    var castStills: (([CastStill]) -> Void)?

    // Dev launch only. Simulate loss of a completion or clock without
    // submitting invalid GPU work or exposing a public channel command.
    private var rehearsal = RecoveryStudy()
    private var assets: Assets?
    private var heldCast: CastStage?
    private var recovery = RecoveryBudget()
    private var pendingReset: RenderFault?
    private var recoveringSince: Double?
    private var attempt = 0
    private var rebuilding = false
    private var exhausted = false
    private let rebuildWorker = DispatchQueue(label: "earth.rebuild",qos: .userInitiated)

    // One compressed copy per successful observation. Redo only GPU work
    // after a reset, without another download or advancing the weather clock.
    private struct Observation {
        let revision: Int
        let data: Data
        let stamp: Double?
        let readyRadar: Bool
    }
    private var observations: [String:Observation] = [:]
    private var lastUpload: [String:Int] = [:]
    private var pendingMaps: [String:(Observation,FlutterResult)] = [:]

    // Keep names literal at the call site for tool/globe_events.dart.
    private func telemetry(_ name: StaticString, _ properties: [String:Any]) {
        let packet: [String:Any] = ["event":"client.globe.\(name)","properties":properties]
        #if targetEnvironment(simulator)
        if traceTelemetry, JSONSerialization.isValidJSONObject(packet),
           let trace = try? JSONSerialization.data(withJSONObject:packet,options:[.sortedKeys]) {
            print("Earth event "+String(decoding:trace,as:UTF8.self))
        }
        #endif
        emit?("telemetry",packet)
    }

    func load(device: MTLDevice?, assets: Assets) {
        guard let device else { failure("Metal is unavailable"); return }
        self.assets = assets
        display.checkHealth = { [weak self] in
            guard let self, self.waitingForCool == nil,
                  !self.look.weatherStudy.isFixture || self.attached else { return }
            self.renderer?.health.check(simulated: self.display.simulatedStall)
        }
        do {
            let engine = try GlobeRenderer(device: device, assets: assets, display: display)
            engine.cast.configure(ProcessInfo.processInfo.environment)
            started = CACurrentMediaTime()
            connect(engine)
        } catch let problem as RenderFault {
            invalidate(problem)
        } catch {
            failure(String(describing: error))
        }
    }

    private func loadFailed(_ source:GlobeLoadFailures.Source, _ reason:GlobeLoadReason) {
        if let row = loadFailures.observe(source,reason,at:CACurrentMediaTime()) {
            telemetry("load_failed",row)
        }
    }

    private func flushLoads(at now:Double) {
        guard loadFailures.pending else { return }
        for row in loadFailures.flush(at:now) { telemetry("load_failed",row) }
    }

    private func notifyFirstFrame() {
        guard firstFrame.take(attached: attached,visible: active && visible) else { return }
        renderer?.onPresentation = nil
        emit?("firstFrame",nil)
    }

    private func connect(_ engine: GlobeRenderer) {
        renderer = engine
        firstFrame.newRenderer()
        #if !targetEnvironment(simulator)
        if !firstFrame.sent {
            engine.onPresentation = { [weak self,weak engine,display] time in
                display.post {
                    guard let self, let engine, self.renderer === engine else { return }
                    self.firstFrame.presented(at:time)
                    self.notifyFirstFrame()
                }
            }
        }
        #endif
        engine.stream.loadFailed = { [weak self,weak engine] source,reason in
            guard let self, let engine, self.renderer === engine else { return }
            self.loadFailed(source,reason)
        }
        engine.tiles.loadFailed = engine.stream.loadFailed
        engine.cast.reportStills = castStills
        engine.cast.reportAction = { [weak self] in self?.telemetry("cast",$0) }
        engine.cast.reportHit = { [weak self] in self?.emit?("castHit",$0) }
        if let heldCast {
            engine.cast.resume(from: heldCast)
            self.heldCast = nil
        }
        engine.duelInk.prepare(duel?.words)
        interaction.wake(at: CACurrentMediaTime())
        engine.gpuLoad = { [weak self, weak engine, display] ms, frequency in
            display.post {
                guard let self, let engine, self.renderer === engine, frequency == display.rate else { return }
                self.pacing.observe(milliseconds: ms, requestedHz: frequency, at: CACurrentMediaTime())
                self.probe?.recordWarmup(ms, hz: frequency, at: CACurrentMediaTime())
            }
        }
        let generation = attempt
        engine.health.observe(error: { [weak self, weak engine, display] problem in
            display.post {
                guard let self, let engine, self.renderer === engine else { return }
                self.invalidate(problem)
            }
        },firstFrame: { [weak self, weak engine, display] in
            display.post {
                guard let self, let engine, self.renderer === engine else { return }
                self.firstFrame.gpuCompleted()
                self.notifyFirstFrame()
                guard let since = self.recoveringSince else { return }
                let ms = Int((CACurrentMediaTime()-since)*1000)
                self.recoveringSince = nil
                let simulated = self.pendingReset?.simulated ?? false
                self.pendingReset = nil
                self.exhausted = false
                self.telemetry("renderer_recovered",["attempt":generation,"duration_ms":ms,"simulated":simulated])
                print("Earth recovered after \(ms) ms, generation \(generation)")
                self.restoreMaps(on: engine)
            }
        })
        reconcile()
    }

    private func reconcile() {
        let run = visible && active
        if run && pendingReset != nil && renderer == nil && !rebuilding && !exhausted {
            rebuild()
        }
        renderer?.health.active(run && waitingForCool == nil)
        if !run || renderer == nil {
            firstFrame.hide()
            wasInteracting = false
            pacing.clearHeadroom()
            budget.pause()
            flushLoads(at:.infinity)
        }
        display.pause(!run || renderer == nil)
    }

    private func invalidate(_ problem: RenderFault) {
        let now = CACurrentMediaTime()
        recoveringSince = recoveringSince ?? now
        pendingReset = problem
        var properties = problem.properties
        properties["attempt"] = recovery.next(at: now)
        properties["roster_size"] = week?.ids.count ?? -1
        properties["bars"] = visibleBars.count
        properties["foreground_cast"] = renderer?.cast.hasForeground == true
        properties["motion"] = camera.moving
        properties["active"] = active
        properties["thermal"] = pacing.heat.rawValue
        telemetry("gpu_reset",properties)
        print("Earth reset \(problem.reason) \(problem.stage) code \(problem.code) simulated \(problem.simulated)")
        display.retireClock()
        if let engine = renderer {
            heldCast = engine.cast
            engine.cast.memoryWarning()
            engine.stream.releaseForMemoryPressure()
            engine.tiles.releaseForMemoryPressure()
        }
        renderer = nil
        reconcile()
    }

    private func rebuild() {
        guard let assets, let problem = pendingReset else { return }
        guard let next = recovery.take(at: CACurrentMediaTime()) else {
            exhausted = true
            telemetry("renderer_failed",problem.properties)
            for item in pendingMaps.values {
                item.1(FlutterError(code:"map",message:"Renderer unavailable",details:nil))
            }
            pendingMaps.removeAll()
            print("Earth paused until next foreground after two rebuilds")
            return
        }
        rebuilding = true
        attempt = next
        // Keep Flutter, UIKit, input handling and the display run loop
        // responsive. No sync wait on work submitted to the lost queue.
        rebuildWorker.async { [weak self,display,layer] in
            let result = Result { () throws -> GlobeRenderer in
                guard let device = MTLCreateSystemDefaultDevice() else {
                    throw RenderFault("device","rebuild")
                }
                return try autoreleasepool {
                    try GlobeRenderer(device: device,assets: assets,display: display)
                }
            }
            DispatchQueue.main.async {
                guard self != nil else { return }
                // Break the old drawable pool even on hardware that returns
                // the same physical MTLDevice object after the GPU reset.
                if case .success(let engine) = result {
                    layer.device = nil
                    layer.device = engine.store.device
                }
                display.post { [weak self] in
                    guard let self else { return }
                    self.rebuilding = false
                    switch result {
                    case .success(let engine):
                        display.renewClock(layer)
                        self.anchorEvents.request()
                        self.connect(engine)
                    case .failure(let error):
                        self.invalidate(error as? RenderFault ?? RenderFault("initialization","rebuild"))
                    }
                }
            }
        }
    }

    func resize(_ size: V2, pixels: CGSize, maximum: Int, visible: Bool) {
        if camera.size != size {
            camera.size = size
            navigation.layout(&camera)
            camera.delayRotation(at: CACurrentMediaTime())
            anchorEvents.request()
        }
        maximumHz = maximum
        drawable = pixels
        self.visible = visible
        reconcile()
    }

    private var configuration: [String: Any] {
        ["mode": look.mode,
         "firstFrameEvent": true,
         "nearRadar": nearRadar,
         "weatherFixture": look.weatherStudy.isFixture,
         "quality": look.quality.rawValue,
         "rosters": CityPoint.rosters(cities,week: week),
         "metric": bars.metric.rawValue,
         "period": bars.period.rawValue,
         "name": Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "",
         "effects": Array(look.flags)]
    }

    private func configureCamera() {
        camera.tilt = look.on("tilt")
        camera.reducedMotion = reducedMotion
        camera.inertia = look.on("inertia")
        camera.flights = look.on("flight")
        camera.elasticity = look.on("elastic")
        camera.rotation = duel == nil && look.on("rotation") && selected == nil && look.mode != "capture"
            && look.frame == nil && camera.targetOffset == .zero && probe == nil
    }

    private func markers(view: Projection? = nil, weight: Float = 1) -> [Marker] {
        guard look.on("cities") && look.mode != "capture" && !look.clean else { return [] }
        guard weight > 0.01 else { return [] }
        let p = view ?? camera.projection
        let time = lastBarFrame ?? 0
        let blending = week != nil && !bars.settled(at: time,reduced: reducedMotion)
        return (blending ? bars.fadingDots : lineup).compactMap { id in
            let city = cities[id]
            let scale: Float
            if week != nil {
                scale = bars.dotScale(id,at: time,reduced: reducedMotion)
                guard scale > 0.02 else { return nil }
            } else {
                guard !bars.represents(id), !visibleBars.contains(where: { $0.id == id }) else { return nil }
                scale = 1
            }
            guard let center = p.project(city.target.normal) else { return nil }
            return Marker(center: center,id: id,selected: selected == id,
                          roster: week?.rows[id]?.ring ?? city.roster,scale: scale*weight)
        }
    }

    private func updateAnchors(_ view: Projection, time: Double) {
        let ready = bars.settled(at: time,reduced: reducedMotion)
        guard attached, look.mode != "capture",
              let event = anchorEvents.update(cameraMoving: duel != nil || camera.labelsMoving || (week != nil && !ready),
                                               barsSettled: ready) else { return }
        switch event {
        case .moving:
            emit?("moving", nil)
            #if targetEnvironment(simulator)
            if traceLabels { print("Label event moving") }
            #endif
        case .anchors:
            let points = CityAnchor.project(cities,view: view,bars: visibleBars,
                                            markers: look.on("cities") && !look.clean,ids: lineup,
                                            reservedRows: renderer?.cast.reservedLabelRows(in: view) ?? [])
            emit?("anchors",points.map(\.payload))
            #if targetEnvironment(simulator)
            if traceLabels {
                let visible = points.filter(\.visible)
                print("Label event anchors \(points.count) total, \(visible.map(\.index)) visible")
            }
            #endif
        }
    }

    private func select(_ id: Int?, feedback: Bool = true) {
        guard selected != id else { return }
        selected = id
        focused = false
        if let id {
            if feedback && look.on("haptics") { haptic?(0.65) }
            print("Selected \(cities[id].name)")
        }
        emit?("city", CityPoint.selection(id,cities: cities,week: week))
    }

    func input(_ sample: TouchSample, _ phase: UITouch.Phase, received: Double, scripted: Bool = false) {
        let before = probe?.manual == true && phase != .moved ? CameraReading(camera) : nil
        let ending = sample.count == 0 || phase == .cancelled
        var touchHit = GlobeHit()
        var tap = false, double = false
        if !scripted {
            if phase == .began || gesture.active != nil {
                gesture.begin(sample,previous:previousTouch,reading:viewReading,duel:duel != nil)
            }
            if phase == .began && previousTouch == nil {
                endFlight(cancelled:true,at:received)
            }
        }
        defer {
            if let before {
                probe?.handoff = CameraEvent(label: "contact\(sample.count)", before: before, after: CameraReading(camera))
            }
            if !scripted {
                if ending, let contact = gesture.active {
                    let cancelled = phase == .cancelled
                    let released = !cancelled && !tap && !double && !contact.pinchExit
                    let coast = released && (duel?.coasting ?? camera.coasting)
                    let until = !contact.duel && tap ? lastTap.map { $0.time+0.34 } : nil
                    reportGestures(gesture.finish(at:sample.time,end:viewReading,cancelled:cancelled,
                                                   coast:coast,hit:touchHit,tap:tap,double:double,until:until))
                }
                display.input(held: sample.count > 0 && phase != .cancelled, moved: phase == .moved)
            }
        }
        interaction.wake(at: received)
        if phase == .began {
            if !scripted && (probe?.manual == false || waitingForCool != nil) {
                if probe?.study == true { previousTouch = nil; tapOrigin = nil }
                cancelProbe()
            }
            refreshRate(interacting: true)
        }
        configureCamera()
        if let duel {
            let dismiss = duel.input(sample,previous: previousTouch,cancelled: phase == .cancelled)
            if !scripted {
                gesture.resistance(duel.resisting)
                if ending, phase != .cancelled, let contact = gesture.active, let last = previousTouch,
                   contact.fingers == 1, !contact.tilted, length_squared(contact.translation) <= 49,
                   sample.time-contact.began < 0.36 {
                    tap = true
                    touchHit = hit(at:last.point)
                }
            }
            previousTouch = sample.count > 0 && phase != .cancelled ? sample : nil
            if dismiss {
                if look.on("haptics") { haptic?(0.48) }
                if !scripted { gesture.exit() }
                clearFocus(source:"pinch")
            }
            return
        }
        // A reduced-motion return can complete before the pinch is over.
        // Its remaining contact still belongs to the original gesture.
        if !scripted, gesture.active?.pinchExit == true {
            previousTouch = nil
            return
        }
        if phase == .cancelled {
            camera.end(at: sample.time, cancelled: true)
            previousTouch = nil
            tapOrigin = nil
            lastTap = nil
            return
        }
        guard let old = previousTouch else {
            if sample.count>0 {
                camera.begin(at: sample.time)
                if sample.count == 2 { camera.beginPinch(at: sample.time) }
                previousTouch = sample
                tapOrigin = sample.count == 1 ? sample : nil
                if look.on("haptics") { haptic?(nil) }
            }
            return
        }
        if old.count == 2 && sample.count != 2 {
            camera.endPinch(at: sample.time)
        } else if old.count != 2 && sample.count == 2 {
            camera.beginPinch(at: sample.time)
        }
        if sample.count == 0 {
            camera.end(at: sample.time)
            if let initial = tapOrigin, sample.time-initial.time < 0.36 {
                let point = old.point
                if let last = lastTap, sample.time-last.time < 0.34,
                   simd_distance(point,last.point) < 28 {
                    double = true
                    touchHit = hit(at:point)
                    if camera.doubleTap(point, at: sample.time), !scripted {
                        beginFlight("double_tap",at:received)
                    }
                    anchorEvents.request()
                    lastTap = nil
                } else {
                    tap = true
                    if look.clean {
                        touchHit = GlobeHit(target:.controls)
                        look.clean = false
                        anchorEvents.request()
                        emit?("showControls", nil)
                    } else {
                        touchHit = hit(at:point)
                        chooseMarker(at:point,hit:touchHit)
                    }
                    lastTap = old
                }
            }
            previousTouch = nil
            tapOrigin = nil
            return
        }
        if sample.count != 1 || simd_distance(sample.point,tapOrigin?.point ?? sample.point) > 7 {
            tapOrigin = nil
            lastTap = nil
        }
        if old.count == sample.count, phase == .moved {
            if !scripted { probe?.changed(at: received) }
            if focused {
                focused = false
                if !scripted { gesture.explore() }
                emit?("explore", nil)
            }
            camera.pan(from: old.point,to: sample.point,at: sample.time)
            if sample.count == 2, old.span > 3, sample.span > 3 {
                camera.pinch(ratio: sample.span/old.span, around: sample.point, at: sample.time)
            }
            if !scripted { gesture.resistance(camera.resisting) }
        }
        previousTouch = sample
    }

    private func hit(at point: V2) -> GlobeHit {
        let view = duel == nil ? camera.projection : lastView ?? camera.projection
        if let toy = renderer?.cast.toy(at:point,in:view) {
            return GlobeHit(target:.toy,city:toy)
        }
        if let labels = lastLabels, let id = renderer?.duelInk.label(at:point,in:labels),
           cities.indices.contains(id) {
            return GlobeHit(target:.label,city:cities[id].key)
        }
        return mapHit(at:point,view:view)
    }

    private func mapHit(at point: V2, view: Projection) -> GlobeHit {
        if let id = CityBar.pick(point,in:visibleBars,projection:view), cities.indices.contains(id),
           duel != nil || lineup.contains(id) {
            return GlobeHit(target:.bar,city:cities[id].key)
        }
        guard duel == nil else { return GlobeHit() }
        let nearest = markers().filter { lineup.contains($0.id) }.min {
            simd_distance_squared($0.center,point) < simd_distance_squared($1.center,point)
        }
        if let nearest, simd_distance(nearest.center,point)<23 {
            return GlobeHit(target:.marker,city:cities[nearest.id].key)
        }
        return GlobeHit()
    }

    private func chooseMarker(at point: V2, hit: GlobeHit) {
        // Cast has always passed its touches through to the globe.
        let map = hit.target == .toy ? mapHit(at:point,view:camera.projection) : hit
        select(map.city.flatMap { key in lineup.first { cities[$0].key == key } })
    }

    private var viewReading: GlobeViewReading {
        if duel != nil, let lastView { return GlobeViewReading(DuelPose(lastView,roll:lastRoll)) }
        return GlobeViewReading(camera)
    }

    private func reportGestures(_ events: [[String:Any]]) {
        for event in events { telemetry("gesture",event) }
    }

    private func interruptGesture() {
        let now = CACurrentMediaTime()
        if let first = gesture.flush(at:now,force:true) { telemetry("gesture",first) }
        if gesture.active != nil {
            reportGestures(gesture.finish(at:now,end:viewReading,cancelled:true))
        }
    }

    private func beginFlight(_ source: String, city: Int? = nil, at now: Double = CACurrentMediaTime()) {
        endFlight(cancelled:true,at:now)
        let next = GlobeFlight(source:source,city:city.map { cities[$0].key },start:now)
        flight = next
        telemetry("flight",next.properties("start",at:now))
        if !camera.flying { endFlight(cancelled:false,at:now) }
    }

    private func endFlight(cancelled: Bool, at now: Double) {
        guard let path = flight else { return }
        flight = nil
        telemetry("flight",path.properties(cancelled ? "cancel" : "finish",at:now))
    }

    private func duelEvent(_ phase: String, _ request: DuelRequest, source: String) {
        telemetry("duel",["phase":phase,"source":source,
                          "left_id":cities[request.left.id].key,"right_id":cities[request.right.id].key])
    }

    private func setBars(_ metric: BarMetric, _ period: BarPeriod, animate: Bool = true) {
        let now = CACurrentMediaTime()
        anchorEvents.request()
        if week == nil { camera.delayRotation(at: now) }
        let cut = !animate || reducedMotion || look.frame != nil || (look.mode == "capture" && weatherPhase.isEmpty)
        bars.set(look.on("cityBars"), metric: metric, period: period, cities: cities, at: now,
                 immediate: cut, week: week, lastFrame: week == nil ? nil : lastBarFrame)
        interaction.wake(at: now)
    }

    private func focusPair(_ request: DuelRequest) {
        let initial = lastView ?? camera.projection
        interruptGesture()
        endFlight(cancelled:true,at:CACurrentMediaTime())
        if let prior = duel, !prior.returning {
            duelEvent("exit",prior.request,source:"replace")
        }
        duelSource = duel == nil ? "button" : "replace"
        duelEvent("enter",request,source:duelSource)
        if duel == nil { camera.park(at: CACurrentMediaTime()) }
        previousTouch = nil
        tapOrigin = nil
        lastTap = nil
        duel = DuelSession(request,cities: cities,from: initial,bars: visibleBars,arc: lastArc,
                           velocity: velocity,reduced: reducedMotion || !look.on("flight"),dots: lastDots,roll: lastRoll,
                           previousLabels: lastLabels,previousSegment: lastSegment)
        renderer?.duelInk.prepare(duel?.words)
        anchorEvents.request()
        if request.animate && look.on("haptics") { haptic?(0.52) }
    }

    private func clearFocus(source: String = "button") {
        guard let pair = duel, !pair.returning else { return }
        if source != "pinch" { interruptGesture() }
        duelSource = source
        duelEvent("exit",pair.request,source:source)
        let base = camera.projection
        let list = bars.drawables(base,zoom: camera.pose.zoom,selected: selected,
                                  time: CACurrentMediaTime(),reduced: true)
        previousTouch = nil
        duel = DuelSession(pair.request,cities: cities,from: lastView ?? base,
                           bars: visibleBars,arc: lastArc,velocity: velocity,
                           reduced: reducedMotion || !look.on("flight"),dots: lastDots,returningTo: (base,list),roll: lastRoll,
                           previousLabels: lastLabels,previousSegment: lastSegment)
        renderer?.duelInk.prepare(nil)
        anchorEvents.request()
    }

    private var home: Pose { bars.enabled ? CityBars.orbit : look.pose }

    func suspend() {
        interruptGesture()
        sheetActive = false
        active = false
        wasInteracting = false
        reconcile()
        cancelProbe()
        camera.end(at: CACurrentMediaTime(), cancelled: true)
        previousTouch = nil
        lastTap = nil
        tapOrigin = nil
    }

    func resume() {
        active = true
        interaction.wake(at: CACurrentMediaTime())
        powerChanged()
        if visible { refreshRate(interacting:true) }
        if exhausted {
            exhausted = false
            recovery = RecoveryBudget()
        }
        reconcile()
    }

    func powerChanged(heat: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState,
                      lowPower: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled) {
        if let edge = pacing.updatePower(heat:heat,lowPower:lowPower,at:CACurrentMediaTime()) {
            telemetry("thermal_changed",edge)
        }
        // Apply a new ceiling on the display thread before the next draw,
        // including a notification during the first shader or quality ramp.
        if active && visible && wasInteracting { refreshRate(interacting:true) }
    }

    // The only writer of the requested rate, including diagnostic preflight.
    // A renewed display link inherits the request without reporting it again.
    private func refreshRate(interacting: Bool) {
        let cooling = waitingForCool != nil
        let moving = interacting && !cooling
        let previous = wasInteracting
        if moving && !previous { pacing.resetWorkload() }
        wasInteracting = moving
        let ceiling = mood.visible ? min(60,maximumHz) : maximumHz
        let request = cooling ? 15 : pacing.rate(maximum:ceiling,interacting:moving)
        let old = display.rate
        guard old != request else { return }
        display.rate = request
        #if targetEnvironment(simulator)
        if traceLabels { print("Globe refresh request \(request) Hz") }
        #endif
        let reason: String
        if cooling { reason = "cool_start" }
        else if !moving { reason = "idle" }
        else if pacing.heat != .nominal { reason = "thermal" }
        else if pacing.lowPower { reason = "low_power" }
        else if maximumHz < 120 { reason = "display" }
        else if mood.visible { reason = "welcome" }
        else if request == 60 { reason = previous ? "gpu_pressure" : "recovery" }
        else { reason = previous && old == 60 ? "headroom" : "active" }
        telemetry("rate_changed",["from_hz":old,"to_hz":request,"reason":reason,
                                  "thermal":pacing.heat.rawValue,"low_power":pacing.lowPower,
                                  "active":moving])
    }

    private func beginProbe(manual: Bool, study: Bool = false, mode: String = "",
                            reply: FlutterResult? = nil) {
        let now = CACurrentMediaTime()
        cancelProbe()
        report = reply
        select(nil, feedback: false)
        if !manual { camera.fly(to: look.pose, at: now, duration: 0.72) }
        powerChanged()
        let env = ProcessInfo.processInfo.environment
        probe = FrameProbe(now: now, home: look.pose, manual: manual, study: study,
                           mode: mode, thermal: pacing.thermalName, rehearsing: look.rehearseTransition,
                           warmCheck: env["GLOBE_WARM_CHECK"] == "1" && env["GLOBE_COOL_START"] != "1")
        if mode == "sustained" || mode == "costs" || mode == "weatherCost" { diagnostic?(mode) }
        if mode == "weather" { weatherStart = probe?.start ?? .infinity }
        print("Earth measurement started")
    }

    // A reproducible touch sequence, including a two-to-one finger handoff.
    // The real touch handler owns the span ratios and all camera operations.
    // This route has no digitizer timing and never contributes to input latency.
    private func replay(_ run: FrameProbe, at time: Double) {
        let cue = CameraStudy(at: time-run.start, size: camera.size, home: look.pose)
        let changed = run.enter(cue.phase)
        let before = changed ? CameraReading(camera) : nil
        let previousCount = previousTouch?.count ?? 0
        switch cue.action {
        case let .contact(count, center, span):
            let phase: UITouch.Phase = count > previousCount ? .began : (count < previousCount ? .ended : .moved)
            let touch = TouchSample(point: center, span: span, time: time, count: count)
            input(touch, phase, received: time, scripted: true)
        case let .fly(to, duration):
            if changed { camera.fly(to: to, at: time, duration: duration) }
        case .rest:
            if previousCount > 0 {
                let lift = TouchSample(point: .zero, span: 0, time: time, count: 0)
                input(lift, .ended, received: time, scripted: true)
            }
        }
        if let before {
            run.handoff = CameraEvent(label: cue.phase, before: before, after: CameraReading(camera))
        }
    }

    // Keep the roster in frame throughout this ProMotion study. Include
    // every metric, both periods, the growth animation and tilted views.
    private func barStudy(_ run: FrameProbe, at time: Double) {
        let cue: (String, Pose, Float, BarMetric, BarPeriod)
        switch run.routeTime(at: time) {
        case ..<2.5: cue = ("draft", Pose(6,-100), 2.0, .rain, .week)
        case ..<5.5: cue = ("approach", CityBars.skyline, 2.75, .rain, .week)
        case ..<7.6: cue = ("snow", Pose(37,-82,6.0), 1.8, .snow, .week)
        case ..<9.8: cue = ("season", Pose(35,-92,5.4), 1.95, .snow, .season)
        case ..<12.4: cue = ("temperature", Pose(32,-99,4.9), 2.2, .temperature, .season)
        case ..<14.5: cue = ("totals", Pose(20,-104,1.9), 1.95, .rain, .season)
        default: cue = ("return", CityBars.orbit, 1.35, .rain, .week)
        }
        guard run.enter(cue.0) else { return }
        camera.fly(to: cue.1, at: time, duration: cue.2)
        if bars.metric != cue.3 || bars.period != cue.4 {
            setBars(cue.3,cue.4)
            emit?("bars", ["metric": cue.3.rawValue, "period": cue.4.rawValue])
        }
    }

    // No Flutter camera, touch or weather messages on the study route.
    // It still uses normal geometry, projections, springs and occlusion.
    private func weatherTour(at time: Double) {
        let t = time-weatherStart
        guard t >= 0 else { return }
        let cue = WeatherCue(time: t,film: look.weatherStudy.film)
        guard weatherPhase != cue.phase else { return }
        weatherPhase = cue.phase
        _ = probe?.enter(cue.phase)
        selected = cue.subject.flatMap { example in cities.firstIndex { $0.name == example.city } }
        if cue.duration > 0 { camera.fly(to: cue.pose,at: time,duration: cue.duration) }
        let metric: BarMetric = cue.subject == .snow ? .snow : .rain
        if bars.metric != metric { setBars(metric,.week) }
        if look.weatherStudy.film { print("Weather film \(cue.phase)") }
    }

    private func weatherCost(_ run: FrameProbe, at time: Double) {
        let second = max(0,Int(time-run.start))
        if run.mode == "weatherViews" {
            // In the two full-route passes each station has the same
            // deterministic one-second animation on every approach.
            let phase = Float(max(0,time-run.start)-Double(second))
            let lightning = second%9 >= 6
            let next: Float = (lightning ? 0.94 : 1.84) + phase
            // A display callback can straddle the impact. Include exactly
            // one peak sample, as on the continuously animated route.
            let impact = lightning && next >= 1.20 && (look.frame ?? 0) < 1.20
            look.frame = impact ? 1.20 : next
        }
        guard second != weatherSecond else { return }
        weatherSecond = second
        let view = WeatherComparison(second: second)
        _ = run.enter(view.phase + (view.night ? "-night" : "-day"))
        selected = cities.firstIndex { $0.name == view.subject.city }
        camera.restore(GlobeCamera.Viewpoint(time: 0,longitude: Double(view.pose.longitude),
            latitude: Double(view.pose.latitude),logZoom: log(Double(view.pose.zoom)),
            pitch: 1,framing: 0,x: 0,y: 0,selected: selected))
        if run.mode == "weatherCost" { look.frame = view.subject == .lightning ? 1.20 : 2.30 }
        look.fixedUTC = view.night ? WeatherComparison.nightUTC : WeatherComparison.dayUTC
        setBars(view.subject == .snow ? .snow : .rain,.week)
    }

    private func cancelProbe() {
        if probe != nil || waitingForCool != nil { diagnostic?(nil) }
        waitingForCool = nil
        nominalSince = nil
        renderer?.health.active(active && visible)
        probe = nil
        report?(nil)
        report = nil
    }

    private func finishProbe(_ run: FrameProbe, effects: [String]) {
        diagnostic?(nil)
        probe = nil
        let result = report
        report = nil
        #if targetEnvironment(simulator)
        let environment = "iOS Simulator"
        #else
        let environment = "iOS device"
        #endif
        // Drain the final command buffers and presentation callbacks before
        // reading them. Timing has already stopped.
        let draftCount = lineup.count
        let powerSaving = pacing.lowPower
        let clock = display.source
        let mode = look.mode
        DispatchQueue.main.asyncAfter(deadline: .now()+0.55) {
            let payload = run.result(system: UIDevice.current.systemVersion,
                                     effects: effects, device: environment, powerSaving: powerSaving,
                                     clock: clock, mode: mode)
            // Read presentation and GPU values on main after the same drain.
            let rows = run.csv
            let photos = run.photos
            let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            DispatchQueue.global(qos: .utility).async {
                do {
                    try run.writeComparison()
                    let file = cache.appendingPathComponent("globe-benchmark.json")
                    var published = payload
                    published["draftCount"] = draftCount
                    published["skyCaptures"] = photos.compactMap { $0.save(in: cache) }
                    let data = try JSONSerialization.data(withJSONObject: published, options: [.prettyPrinted,.sortedKeys])
                    try rows.write(to: cache.appendingPathComponent("globe-frames.csv"), atomically: true, encoding: .utf8)
                    try data.write(to: file, options: .atomic)
                    print("Earth measurement saved")
                } catch {
                    print("Earth measurement could not be saved")
                }
                DispatchQueue.main.async { result?(payload) }
            }
        }
    }

    func memoryWarning() {
        renderer?.cast.memoryWarning()
        renderer?.tiles.releaseForMemoryPressure()
        renderer?.stream.releaseForMemoryPressure()
    }

    private func failure(_ message: String) {
        print("Earth startup: \(message)")
        startupError = FlutterError(code: "renderer", message: message, details: nil)
    }

    func command(_ call: FlutterMethodCall, reply: @escaping FlutterResult) {
        // Flutter can begin a flight or a sheet drag without a globe
        // touch. Ask for the fast clock here, before the next display tick.
        switch call.method {
        case "quality", "effects", "bars", "focusPair", "clearFocus", "skyline", "offset", "light", "pose", "back", "home", "focus":
            interaction.wake(at: CACurrentMediaTime())
            refreshRate(interacting: true)
        default: break
        }
        switch call.method {
        case "attach":
            if let startupError { reply(startupError) }
            else {
                let env = ProcessInfo.processInfo.environment
                let payload = call.arguments as? [String: Any] ?? [:]
                if !attached, let extra = payload["extraCities"] as? [[String: Any]] {
                    let full = cities + extra.compactMap(CityPoint.init)
                    guard full.count == cities.count + extra.count, full.count <= CityWeather.capacity,
                          Set(full.map(\.key)).count == full.count else {
                        reply(FlutterError(code: "catalog",message: "Invalid city catalog",details: nil))
                        return
                    }
                    cities = full
                    local = CityWeather(cities: full,study: look.weatherStudy)
                    sources = CityWeatherSources(cities: full)
                }
                bars.load(payload["sample"] as? [String: Any] ?? payload,
                          metric: BarMetric(rawValue: env["GLOBE_METRIC"] ?? "") ?? .rain,
                          period: BarPeriod(rawValue: env["GLOBE_PERIOD"] ?? "") ?? .week)
                attached = true
                if let report = look.weatherStudy.example {
                    selected = cities.firstIndex { $0.name == report.city }
                }
                if look.weatherStudy.film { weatherStart = CACurrentMediaTime()+2.75 }
                setBars(bars.metric,bars.period)
                if env["GLOBE_POSE"] == "home" {
                    navigation.moveHome(&camera,at: CACurrentMediaTime())
                }
                if look.mode == "sustained", env["GLOBE_COOL_START"] == "1" {
                    // Opt-in hardware protocol. Keep the device at rest and
                    // require a continuous nominal interval before warming up.
                    waitingForCool = CACurrentMediaTime()
                    renderer?.health.active(false)
                    refreshRate(interacting:false)
                    diagnostic?("rest")
                } else if ["benchmark","liveRoute","gestures","motion","metro","replay","cast"].contains(look.mode)
                    || Look.barRoutes.contains(look.mode) || look.weatherStudy.benchmark {
                    beginProbe(manual: ["gestures","cast"].contains(look.mode),
                               study: look.mode == "motion", mode: look.mode)
                }
                renderer?.cast.begin(at: probe?.start ?? CACurrentMediaTime())
                reply(configuration)
                notifyFirstFrame()
                print("Earth ready on \(display.source)")
            }
        case "mood":
            let now = CACurrentMediaTime()
            guard attached, mood.select(call.arguments,at: now,reduced: reducedMotion,
                                        hasRoster: week?.ids.isEmpty == false) else {
                reply(FlutterError(code: "mood",message: "Unknown welcome weather",details: nil))
                return
            }
            if mood.visible && !reducedMotion { refreshRate(interacting: true) }
            reply(nil)
        case "cast":
            guard let operation = CastCommand.read(call.arguments), let stage = renderer?.cast ?? heldCast else {
                telemetry("cast",["action":"unknown","model":"unknown","phase":"reject"])
                reply(FlutterError(code: "cast", message: "Invalid cast command or inactive slot", details: nil))
                return
            }
            guard stage.apply(operation,now:CACurrentMediaTime(),reduced:reducedMotion) else {
                reply(FlutterError(code: "cast", message: "Invalid cast command or inactive slot", details: nil))
                return
            }
            switch operation {
            case .place, .clear, .preview, .previewGauge: anchorEvents.request()
            default: break
            }
            interaction.wake(at: CACurrentMediaTime())
            refreshRate(interacting: true)
            reply(nil)
        case "measure":
            beginProbe(manual: (call.arguments as? String) == "touch", reply: reply)
        case "cancelMeasure":
            cancelProbe()
            reply(nil)
        case "quality":
            if let key = call.arguments as? String, let mode = RenderQuality(rawValue: key) {
                look.quality = mode
            }
            reply(nil)
        case "effects":
            if let keys = call.arguments as? [String] {
                if look.on("cities") != keys.contains("cities") || look.on("tilt") != keys.contains("tilt") {
                    camera.delayRotation(at: CACurrentMediaTime())
                    anchorEvents.request()
                }
                look.flags = Look.allowed.intersection(keys)
                if !look.on("cities") && !look.on("cityBars") { select(nil) }
                configureCamera()
                if bars.enabled != look.on("cityBars") {
                    setBars(bars.metric,bars.period)
                    if bars.enabled && selected == nil && camera.pose.zoom < 1.4 {
                        camera.fly(to: CityBars.orbit, at: CACurrentMediaTime(), duration: 1.0)
                        beginFlight("bars")
                    }
                }
            }
            reply(nil)
        case "focusPair":
            guard attached, let request = DuelRequest(call.arguments,cities: cities) else {
                reply(FlutterError(code: "pair",message: "Invalid pair or viewport",details: nil))
                return
            }
            focusPair(request)
            reply(nil)
        case "clearFocus":
            clearFocus()
            reply(nil)
        case "setBarValues":
            guard attached, let next = BarWeek(call.arguments,cities: cities) else {
                reply(FlutterError(code: "bar_values",message: "Invalid city or weekly reading",details: nil))
                return
            }
            // Validate the whole batch before changing any state. No camera,
            // saved pose or sheet offset changes as a side effect of new scores.
            if week == nil && look.quality == .automatic {
                // Start the game on a single grid rather than switching on
                // the first expensive frame under the animated sheet.
                quality = AdaptiveQuality(.efficient,zoom: camera.pose.zoom)
            }
            if rehearsal.mode != nil {
                let empty = next.rows.values.filter { $0.readings.isEmpty }.count
                let pinned = next.rows.values.filter { $0.metric != nil }.count
                let live = (call.arguments as? [String:Any])?["liveWeather"] as? Bool == true
                print("Earth study roster \(next.ids.count), missing \(empty), pinned \(pinned), liveWeather \(live)")
            }
            week = next
            if !next.ids.isEmpty { mood = WelcomeMood() }
            sources.week = next.conditions
            if next.ids.isEmpty { look.flags.remove("cityBars") }
            else { look.flags.insert("cityBars") }
            if let selected, next.rows[selected] == nil { select(nil) }
            setBars(bars.metric,.week,animate: next.animate)
            refreshRate(interacting: true)
            reply(nil)
        case "bars":
            if let data = call.arguments as? [String: String],
               let metric = BarMetric(rawValue: data["metric"] ?? ""),
               let period = BarPeriod(rawValue: data["period"] ?? "") {
                setBars(metric,period)
            }
            reply(nil)
        case "skyline":
            select(nil)
            navigation.moveHome(&camera,pose: CityBars.skyline,at: CACurrentMediaTime(),duration: 1.7)
            beginFlight("skyline")
            anchorEvents.request()
            reply(nil)
        case "clean":
            look.clean = true
            anchorEvents.request()
            select(nil)
            reply(nil)
        case "sheetActive":
            // The sheet translates over a stationary globe. Do not request
            // a camera redraw or a higher frame rate for Flutter-only motion.
            sheetActive = call.arguments as? Bool ?? false
            reply(nil)
        case "offset":
            if let shift = call.arguments as? [NSNumber], shift.count == 2 {
                navigation.sheet = V2(shift[0].floatValue,shift[1].floatValue)
                navigation.layout(&camera)
                anchorEvents.request()
            }
            reply(nil)
        case "light":
            // Change the viewpoint, leaving UTC and the sun untouched.
            let sun = sunDirection(at: look.fixedUTC ?? Date())
            let lon = atan2(sun.x,sun.z)
            let angle: Float
            switch call.arguments as? String {
            case "night": angle = .pi
            case "dusk": angle = 1.30
            default: angle = 0
            }
            select(nil)
            navigation.moveHome(&camera,pose: Pose(23,wrapped(lon+angle)/radians),at: CACurrentMediaTime())
            beginFlight("light")
            anchorEvents.request()
            reply(nil)
        case "clear":
            select(nil)
            reply(nil)
        case "rosters":
            reply(CityPoint.rosters(cities,week: week))
        case "pose":
            guard call.arguments as? String == "home" else {
                reply(FlutterError(code: "pose",message: "Unknown pose",details: nil))
                return
            }
            select(nil)
            navigation.moveHome(&camera,at: CACurrentMediaTime())
            beginFlight("pose")
            anchorEvents.request()
            reply(nil)
        case "back":
            select(nil)
            if navigation.canGoBack {
                navigation.back(&camera,at: CACurrentMediaTime())
                beginFlight("back")
            }
            anchorEvents.request()
            reply(nil)
        case "home":
            select(nil)
            navigation.moveHome(&camera,pose: home,at: CACurrentMediaTime())
            beginFlight("home")
            anchorEvents.request()
            reply(nil)
        case "focus":
            if let id = call.arguments as? Int, lineup.contains(id) {
                select(id)
                focused = true
                var target = cities[id].target
                if bars.enabled { target.zoom = 5.8 }
                navigation.focus(&camera,target: target,at: CACurrentMediaTime())
                beginFlight("focus",city:id)
                anchorEvents.request()
            }
            reply(nil)
        case "stations":
            if !look.weatherStudy.isFixture, let rows = call.arguments as? [Any] {
                sources.stations(rows)
            }
            reply(nil)
        case "weatherReplay":
            if !look.weatherStudy.isFixture {
                sources.replay = call.arguments as? Bool == true
                interaction.wake(at: CACurrentMediaTime())
            }
            reply(nil)
        case "map":
            guard let args = call.arguments as? [String: Any],
                  let name = args["layer"] as? String,
                  ["clouds","goes","radar","wind","lightning"].contains(name),
                  args["encoding"] == nil || (name == "radar" && args["encoding"] as? String == "r8_png"),
                  let data = (args["bytes"] as? FlutterStandardTypedData)?.data
            else { reply(FlutterError(code: "map",message: "Missing map",details: nil)); return }
            lastUpload[name,default: 0] += 1
            let observation = Observation(revision: lastUpload[name]!,data: data,
                stamp: (args["observed"] as? NSNumber)?.doubleValue,readyRadar: args["encoding"] != nil)
            accept(observation,name: name,reply: reply)
        default: reply(FlutterMethodNotImplemented)
        }
    }

    private func accept(_ observation: Observation, name: String, reply: @escaping FlutterResult) {
        guard let engine = renderer, recoveringSince == nil else {
            guard pendingReset != nil, !exhausted else {
                reply(FlutterError(code:"map",message:"Renderer unavailable",details:nil))
                return
            }
            pendingMaps.updateValue((observation,reply),forKey: name)?.1(nil)
            return
        }
        upload(observation,name: name,on: engine,reply: reply)
    }

    private func restoreMaps(on engine: GlobeRenderer) {
        let pending = pendingMaps
        pendingMaps.removeAll()
        for (name,observation) in observations where pending[name] == nil {
            upload(observation,name: name,on: engine,reply: nil)
        }
        for (name,item) in pending { upload(item.0,name: name,on: engine,reply: item.1) }
    }

    private func upload(_ observation: Observation, name: String, on engine: GlobeRenderer,
                        reply: FlutterResult?) {
        let data = observation.data
        let stamp = observation.stamp
        let maps = engine.weatherMaps
        assetWorker.async { [weak self,weak engine,display,sources,cities] in
            let result = Result { () throws -> (GlobeRenderer) -> Void in
                switch name {
                case "clouds":
                    let cloud = try maps.clouds(data)
                    return { $0.cover = cloud }
                case "goes":
                    let detail = try maps.clouds(data,regional: true)
                    return { $0.regional = detail }
                case "radar":
                    let radar = try maps.radar(data,ready: observation.readyRadar)
                    return { $0.radar = radar }
                case "wind":
                    let grid = try maps.wind(data)
                    let vectors = CityWeatherSources.winds(data,cities: cities)
                    return {
                        $0.wind = grid
                        sources.wind(vectors,validTime: stamp)
                    }
                case "lightning":
                    let cells = try maps.lightning(data)
                    let nearby = CityWeatherSources.nearbyLightning(cells,cities: cities)
                    return {
                        $0.lightning = cells
                        sources.lightning(nearby,observed: stamp)
                    }
                default: throw EarthError.invalidImage
                }
            }
            display.post {
                guard let self else { return }
                // A completion on the retired device must never swap a
                // texture into the replacement or claim its upload succeeded.
                guard let engine, self.renderer === engine else {
                    if let reply {
                        if self.lastUpload[name] == observation.revision {
                            self.accept(observation,name: name,reply: reply)
                        } else { reply(nil) }
                    }
                    return
                }
                switch result {
                case .success(let apply):
                    apply(engine)
                    self.observations[name] = observation
                    print("Updated \(name)")
                    reply?(nil)
                case .failure:
                    if let source = GlobeLoadFailures.Source(rawValue:name) {
                        self.loadFailed(source,.decode)
                    }
                    if reply != nil, let prior = self.observations[name],
                       prior.revision < observation.revision, self.lastUpload[name] == observation.revision {
                        self.upload(prior,name: name,on: engine,reply: nil)
                    }
                    reply?(FlutterError(code:"map",message:"Invalid image",details:"reported"))
                }
            }
        }
    }

    var renderSnapshot: (health: RenderHealth?, pose: Pose, lineup: [Int], bars: Int, cast: Bool, maps: Int) {
        (renderer?.health,camera.pose,lineup,visibleBars.count,renderer?.cast.hasForeground == true,observations.count)
    }

    func draw() {
        guard active, visible, let renderer else { return }
        #if targetEnvironment(simulator)
        // Simulator Metal omits addPresentedHandler. Wait for a visible
        // display tick *after* the first complete, error-free Earth draw.
        if !firstFrame.sent && firstFrame.completed {
            firstFrame.presented(at:display.callback)
            notifyFirstFrame()
        }
        #endif
        if look.weatherStudy.isFixture && !attached { return }
        let now = CACurrentMediaTime()
        flushLoads(at:now)
        if attached, let mode = rehearsal.take(at: now, acceptedMaps: observations.count) {
            print("Earth study before simulation, bars \(visibleBars.count), foreground \(renderer.cast.hasForeground), observations \(observations.count)")
            if mode == "frame" {
                renderer.health.failed(RenderFault("command_error","frame",code: 2,simulated: true))
            } else if mode == "clock" {
                display.loseClockForStudy()
            }
        }
        if let began = waitingForCool {
            if pacing.heat == .nominal { nominalSince = nominalSince ?? now }
            else { nominalSince = nil }
            if now-began > 360 { cancelProbe(); return }
            guard let since = nominalSince, now-since >= AdaptiveQuality.cooldown else { return }
            waitingForCool = nil
            nominalSince = nil
            renderer.health.active(true,now: now)
            quality = AdaptiveQuality(look.quality, zoom: look.pose.zoom)
            pacing.resetWorkload()
            beginProbe(manual: false,mode: look.mode)
            probe?.restSeconds = now-began
        }
        // Motion and lighting follow the scheduled presentation time, even
        // when a drag has changed the instant at which this frame is encoded.
        let animationTime = max(now,display.presentation)
        let compare = probe?.mode == "weatherCost"
        if let probe, compare || probe.mode == "weatherViews" { weatherCost(probe, at: now) }
        if look.weatherStudy.film || probe?.mode == "weather" { weatherTour(at: animationTime) }
        let seconds = look.frame ?? Float(animationTime-(weatherStart.isFinite ? min(weatherStart,animationTime) : started))
        configureCamera()
        var active = look
        if camera.reducedMotion {
            active.flags.remove("drift")
            active.flags.remove("lightning")
            active.flags.remove("wind")
        }
        if let probe, now >= probe.start+probe.duration {
            finishProbe(probe, effects: Array(active.flags))
        }
        if look.weatherStudy.benchmark {
            // The controlled views above own the camera.
        } else if let probe, Look.barRoutes.contains(probe.mode) {
            if now >= probe.start { barStudy(probe, at: animationTime) }
        } else if let probe, probe.study {
            if now >= probe.start { replay(probe, at: animationTime) }
        } else {
            probe?.step(camera: &camera, at: now)
        }
        camera.step(at: animationTime)
        if flight != nil && !camera.flying { endFlight(cancelled:false,at:animationTime) }
        if let tap = gesture.flush(at:now) { telemetry("gesture",tap) }
        if let view = probe?.viewpoint(at: now) {
            camera.restore(view)
            selected = view.selected.flatMap { cities.indices.contains($0) ? $0 : nil }
        }
        probe?.record(camera,selected: selected,at: now)
        let limitTap = camera.takeLimitFeedback() && look.on("haptics")
        if limitTap {
            gesture.feedback()
            haptic?(0.50)
        }
        let inRange = camera.pose.nearRadar(retaining: nearRadar)
        if inRange != nearRadar {
            nearRadar = inRange
            gesture.radar()
            emit?("nearRadar", inRange)
        }
        var heat = pacing.heat
        #if targetEnvironment(simulator)
        if let probe, probe.rehearsing { heat = now-probe.start < 4.35 ? .nominal : .fair }
        #endif
        let base = camera.projection
        let list = duel == nil || duel?.returning == true
            ? bars.drawables(base,zoom: camera.pose.zoom,selected: selected,
                             time: animationTime,reduced: reducedMotion) : []
        let pair = duel?.frame(at: animationTime,cities: cities,base: base,list: list)
        let p = pair?.pose.projection(camera.size) ?? base
        let pose = pair?.pose.ground ?? camera.pose
        if let lastView, let lastBarFrame, duel != nil || camera.labelsMoving {
            velocity = DuelVelocity(DuelPose(lastView,roll: lastRoll),pair?.pose ?? DuelPose(p),
                                    dt: animationTime-lastBarFrame)
        } else { velocity = DuelVelocity() }
        lastView = p
        lastRoll = pair?.pose.roll ?? 0
        lastArc = pair?.arc
        lastLabels = pair?.labels
        lastSegment = pair?.segment ?? .zero
        lastDots = pair?.dots ?? 1
        lastBarFrame = animationTime
        if let event = duel?.takeEvent(cities: cities) {
            if let pair = duel {
                duelEvent(pair.returning ? "cleared" : "settled",pair.request,source:duelSource)
            }
            emit?("pair",event)
            if duel?.returning == true {
                duel = nil
                previousTouch = nil
                camera.delayRotation(at: animationTime)
            }
        }
        let shared = week != nil && look.quality == .automatic
        let mode = GameScenery.mode(look.quality,week: week != nil)
        // Use the exploration lens. A temporary duel pose, even a
        // narrow pair at 19x, must never resize the surface mid-flight.
        if let compact = scenery.surface(shared: shared,zoom: camera.pose.zoom,moving: camera.moving) {
            gameSurface?(compact)
        }
        let changed = quality.update(at: now, heat: heat, mode: mode,
                                     pressure: pacing.pressure, zoom: pose.zoom)
        // The duel can cross the near-ground boundary twice in under
        // a second. Its transient view follows the same ramp throughout
        // the move, then recovers the close terrain at the actual pose.
        let viewport = scenery.update(at: animationTime,
            moving: camera.moving || duel?.animating == true,
            zoom: duel == nil ? pose.zoom : 1, enabled: shared)
        if changed { pacing.resetWorkload() }
        let ready = duel?.settled ?? bars.settled(at: animationTime,reduced: reducedMotion)
        visibleBars = pair?.bars ?? list
        let utc = Date()
        if !look.weatherStudy.isFixture && (look.mode.isEmpty || week != nil) {
            sources.refresh(local,at: utc.timeIntervalSince1970,useWind: look.on("wind"))
        }
        let treatment = compare ? WeatherStudy.comparison(probe?.comparisonIndex ?? 0) : look.weatherStudy.variant
        let enabled = active.on("cityWeather",since: 5) && treatment != nil
            && (duel == nil || pair?.weather != nil)
        local.update(visibleBars,selected: selected,view: p,zoom: pose.zoom,
                     settled: ready && !camera.moving && !sheetActive,time: animationTime,seconds: seconds,
                     fixed: look.frame != nil,enabled: enabled,
                     reduced: reducedMotion || look.weatherStudy.still,heat: heat,pressure: pacing.pressure,
                     variant: treatment,pair: pair?.weather)
        if local.feedback && look.on("haptics") { haptic?(0.62) }
        let cast = renderer.cast.sample(now: animationTime,view: p,hot: pacing.hot,reduced: reducedMotion)
        let welcome = mood.sample(at: animationTime,reduced: reducedMotion,fixed: look.frame)
        let animating = quality.fading || !ready || local.needsMotion || duel?.animating == true
            || renderer.castTrial || renderer.cast.moving || (mood.visible && !reducedMotion && look.frame == nil)
        let moving = interaction.active(at: now, moving: camera.moving, animating: animating,
                                        scripted: probe?.manual == false)
        let sheetOnly = sheetActive && !camera.moving && !animating
        refreshRate(interacting: moving && !sheetOnly)
        let sample = probe?.frame(at: now, target: display.rate, drawable: drawable, pacing: pacing)
        if let sample, look.weatherStudy.benchmark || duel != nil || probe?.manual == true {
            let variant = duel?.request.aid.rawValue ?? (enabled ? (treatment?.label ?? "off") : "off")
            sample.local = WeatherReading(variant: variant,
                cells: local.rendered,particles: local.drops,pulse: local.flash.w,
                haptic: local.feedback && look.on("haptics"),
                moving: camera.moving || duel?.animating == true, sheet: sheetActive, close: local.cloudCount)
        }
        sample?.cast = cast
        sample?.displayCallback = display.callback
        sample?.deadline = display.target
        if let sample, let probe, probe.manual || probe.study {
            sample.motion = MotionRecord(time: animationTime-probe.start, camera: camera,
                                         feedback: limitTap, event: probe.handoff)
            probe.handoff = nil
        }
        updateAnchors(p,time: animationTime)
        if look.on("cityBars"), let sample {
            sample.bars = BarSample(metric: bars.metric, period: bars.period, items: visibleBars, view: p)
        }
        // A separate, masked diagnostic varies a single effect. Never
        // change an effect or the roster during a sustained measurement.
        if let omit = sample?.conditions?.omit, !omit.isEmpty {
            active.flags.remove(omit)
        }
        let measuring = wasInteracting || sheetActive
        let submission = renderer.draw(to: layer, drawable: display.drawable, rate: display.rate,
                      look: active, quality: quality, view: p, pose: pose, now: look.fixedUTC ?? utc,
                      seconds: seconds, markers: markers(view: p,weight: lastDots),
                      bars: sample?.conditions?.omit == "cityBars" ? [] : visibleBars,
                      arc: pair?.arc,labels: lastLabels,segment: lastSegment,
                      comparison: 1-lastDots,dissolve: pair?.dissolve ?? .none,
                      local: local,sample: sample,probe: probe,shared: shared,viewport: viewport,
                      measuring:measuring,welcome:welcome)
        if submission == nil && !pacing.boost { pacing.clearHeadroom() }
        if budget.frame(at:now,hz:display.rate,submitted:submission != nil,active:measuring) {
            telemetry("frame_budget",budget.report(gpu:renderer.drainCosts(),thermal:pacing.heat.rawValue))
        }
        guard let submission else { return }
        let tier = GlobeResolution(mode:look.quality,density:submission.density,quality:quality)
        if let change = tier.change(from:lastResolution,hz:display.rate,thermal:pacing.heat.rawValue) {
            telemetry("quality_changed",change)
        }
        lastResolution = tier
        submission.weather.appearances(after:lastWeather) { id,effect in
            if cities.indices.contains(id) {
                telemetry("weather_shown",["city_id":cities[id].key,"effect":effect])
            }
        }
        lastWeather = submission.weather
    }

}
