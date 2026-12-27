import Flutter
import MetalKit

final class EarthFactory: NSObject, FlutterPlatformViewFactory {
    private let messenger: FlutterBinaryMessenger

    init(_ messenger: FlutterBinaryMessenger) { self.messenger = messenger }

    func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
        EarthView(frame: frame, identifier: viewId, messenger: messenger, args: args)
    }

    func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol { FlutterStandardMessageCodec.sharedInstance() }
}

final class EarthView: NSObject, FlutterPlatformView, MTKViewDelegate {
    private let metal: TouchSurface
    private let impact = UIImpactFeedbackGenerator(style: .light)
    private let cities: [CityPoint]
    private var selected: Int?
    private var focused = false
    private var previousTouch, tapOrigin, lastTap: TouchSample?
    private var camera: GlobeCamera
    private let channel: FlutterMethodChannel
    private var renderer: GlobeRenderer?
    private var look = Look()
    private var started = CACurrentMediaTime()
    private var lastActive = CACurrentMediaTime()
    private var active = true
    private var pacing = FramePacing()
    private var probe: FrameProbe?
    private var report: FlutterResult?
    private var whenReady: FlutterResult?
    private var startupError: FlutterError?
    private let assetWorker = DispatchQueue(label: "weather.images", qos: .utility)

    init(frame: CGRect, identifier: Int64, messenger: FlutterBinaryMessenger, args: Any?) {
        camera = GlobeCamera(pose: look.pose, at: CACurrentMediaTime())
        cities = (args as? [[String: Any]] ?? []).compactMap(CityPoint.init)
        let device = MTLCreateSystemDefaultDevice()
        metal = TouchSurface(frame: frame, device: device)
        channel = FlutterMethodChannel(name: "earth/\(identifier)", binaryMessenger: messenger)
        super.init()
        channel.setMethodCallHandler { [weak self] call, reply in
            self?.command(call, reply: reply)
        }
        metal.isPaused = true
        metal.backgroundColor = .black
        metal.colorPixelFormat = GlobeRenderer.outputFormat
        metal.framebufferOnly = true
        metal.preferredFramesPerSecond = 60
        metal.isMultipleTouchEnabled = true
        metal.input = { [weak self] sample, phase in self?.input(sample, phase) }
        metal.delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(memoryWarning),
            name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(suspend), name: UIScene.willDeactivateNotification, object: nil)
        center.addObserver(self, selector: #selector(resume), name: UIScene.didActivateNotification, object: nil)
        center.addObserver(self, selector: #selector(powerChanged), name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(powerChanged), name: .NSProcessInfoPowerStateDidChange, object: nil)
        guard let device else { failure("Metal is unavailable"); return }
        let path = FlutterDartProject.lookupKey(forAsset: "assets")
        let assets = Assets(root: Bundle.main.bundleURL.appendingPathComponent(path))
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let engine = try GlobeRenderer(device: device, assets: assets)
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.renderer = engine
                    self.started = CACurrentMediaTime()
                    self.lastActive = self.started
                    engine.gpuLoad = { [weak self] ms in self?.pacing.observe(milliseconds: ms) }
                    self.metal.isPaused = !self.active
                    if ["benchmark","gestures"].contains(self.look.mode) {
                        self.beginProbe(manual: self.look.mode == "gestures")
                    }
                    self.whenReady?(self.configuration)
                    self.whenReady = nil
                    print("Earth ready")
                }
            } catch {
                DispatchQueue.main.async { self?.failure(String(describing: error)) }
            }
        }
    }

    private var configuration: [String: Any] {
        ["mode": look.mode,
         "name": Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "",
         "effects": Array(look.flags)]
    }

    private func updateSize() {
        camera.size = V2(max(1,Float(metal.bounds.width)),max(1,Float(metal.bounds.height)))
        camera.tilt = look.on("tilt")
        camera.reducedMotion = UIAccessibility.isReduceMotionEnabled
        camera.inertia = look.on("inertia")
        camera.flights = look.on("flight")
        camera.elasticity = look.on("elastic")
        camera.rotation = look.on("rotation") && selected == nil && look.mode != "capture"
            && look.frame == nil && camera.targetOffset == .zero && probe == nil
    }

    private func markers() -> [Marker] {
        guard look.on("cities") && look.mode != "capture" && !look.clean else { return [] }
        let p = camera.projection
        return cities.enumerated().compactMap { id, city in
            guard let center = p.project(city.target.normal) else { return nil }
            return Marker(center: center,id: id,selected: selected == id)
        }
    }

    private func select(_ id: Int?, feedback: Bool = true) {
        guard selected != id else { return }
        selected = id
        focused = false
        if let id {
            if feedback && look.on("haptics") { impact.impactOccurred(intensity: 0.65) }
            print("Selected \(cities[id].name)")
        }
        channel.invokeMethod("city",arguments: id ?? -1)
    }

    private func input(_ sample: TouchSample, _ phase: UITouch.Phase) {
        let received = CACurrentMediaTime()
        lastActive = received
        if phase == .began {
            if probe?.manual == false { cancelProbe() }
            refreshRate(interacting: true)
        }
        updateSize()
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
                previousTouch = sample
                tapOrigin = sample.count == 1 ? sample : nil
                if look.on("haptics") { impact.prepare() }
            }
            return
        }
        if sample.count == 0 {
            camera.end(at: sample.time)
            if let initial = tapOrigin, sample.time-initial.time < 0.36 {
                let point = old.point
                if let last = lastTap, sample.time-last.time < 0.34,
                   simd_distance(point,last.point) < 28 {
                    camera.doubleTap(point, at: sample.time)
                    lastTap = nil
                } else {
                    if look.clean {
                        look.clean = false
                        channel.invokeMethod("showControls", arguments: nil)
                    } else {
                        chooseMarker(at: point)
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
            probe?.changed(at: received)
            if focused {
                focused = false
                channel.invokeMethod("explore", arguments: nil)
            }
            camera.pan(from: old.point,to: sample.point,at: sample.time,throwing: sample.count == 1)
            if sample.count == 2, old.span > 3, sample.span > 3 {
                if camera.pinch(ratio: sample.span/old.span, around: sample.point, at: sample.time),
                   look.on("haptics") { impact.impactOccurred(intensity: 0.50) }
            }
        }
        previousTouch = sample
    }

    private func chooseMarker(at point: V2) {
        let nearest = markers().min {
            simd_distance_squared($0.center,point) < simd_distance_squared($1.center,point)
        }
        if let nearest, simd_distance(nearest.center,point)<23 {
            select(nearest.id)
        } else {
            select(nil)
        }
    }

    @objc private func suspend() {
        active = false
        metal.isPaused = true
        cancelProbe()
        camera.end(at: CACurrentMediaTime(), cancelled: true)
        previousTouch = nil
        lastTap = nil
        tapOrigin = nil
    }

    @objc private func resume() {
        active = true
        lastActive = CACurrentMediaTime()
        pacing.updatePower()
        metal.isPaused = renderer == nil
    }

    @objc private func powerChanged() {
        DispatchQueue.main.async { [weak self] in self?.pacing.updatePower() }
    }

    private func refreshRate(interacting: Bool) {
        let maximum = metal.window?.windowScene?.screen.maximumFramesPerSecond ?? 60
        let rate = pacing.rate(maximum: maximum, interacting: interacting)
        if rate != metal.preferredFramesPerSecond { metal.preferredFramesPerSecond = rate }
    }

    private func beginProbe(manual: Bool, reply: FlutterResult? = nil) {
        let now = CACurrentMediaTime()
        cancelProbe()
        report = reply
        select(nil, feedback: false)
        if !manual { camera.fly(to: look.pose, at: now, duration: 0.72) }
        probe = FrameProbe(now: now, home: look.pose, manual: manual)
        print("Earth measurement started")
    }

    private func cancelProbe() {
        probe = nil
        report?(nil)
        report = nil
    }

    private func finishProbe(_ run: FrameProbe, effects: [String]) {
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
        let powerSaving = pacing.lowPower
        DispatchQueue.main.asyncAfter(deadline: .now()+0.55) {
            let payload = run.result(system: UIDevice.current.systemVersion,
                                     effects: effects, device: environment, powerSaving: powerSaving)
            let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            DispatchQueue.global(qos: .utility).async {
                do {
                    let file = cache.appendingPathComponent("globe-benchmark.json")
                    let data = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted,.sortedKeys])
                    try data.write(to: file, options: .atomic)
                    print("Earth measurement saved")
                } catch {
                    print("Earth measurement could not be saved")
                }
                DispatchQueue.main.async { result?(payload) }
            }
        }
    }

    @objc private func memoryWarning() { renderer?.tiles.releaseForMemoryPressure() }

    func view() -> UIView { metal }

    private func failure(_ message: String) {
        print("Earth startup: \(message)")
        startupError = FlutterError(code: "renderer", message: message, details: nil)
        whenReady?(startupError)
        whenReady = nil
    }

    private func command(_ call: FlutterMethodCall, reply: @escaping FlutterResult) {
        switch call.method {
        case "attach":
            if let startupError { reply(startupError) }
            else if renderer != nil { reply(configuration) }
            else { whenReady = reply }
        case "measure":
            beginProbe(manual: false, reply: reply)
        case "effects":
            if let keys = call.arguments as? [String] {
                look.flags = Look.defaults.intersection(keys)
                if !look.on("cities") { select(nil) }
                updateSize()
            }
            reply(nil)
        case "clean":
            look.clean = true
            select(nil)
            reply(nil)
        case "offset":
            if let shift = call.arguments as? [NSNumber], shift.count == 2 {
                camera.targetOffset = V2(shift[0].floatValue,shift[1].floatValue)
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
            camera.fly(to: Pose(23, wrapped(lon+angle)/radians), at: CACurrentMediaTime())
            reply(nil)
        case "clear":
            select(nil)
            reply(nil)
        case "home":
            select(nil)
            camera.fly(to: look.pose, at: CACurrentMediaTime())
            reply(nil)
        case "focus":
            if let id = call.arguments as? Int, cities.indices.contains(id) {
                select(id)
                focused = true
                camera.fly(to: cities[id].target, at: CACurrentMediaTime())
            }
            reply(nil)
        case "map":
            guard let args = call.arguments as? [String: Any],
                  let name = args["layer"] as? String, let engine = renderer,
                  let data = (args["bytes"] as? FlutterStandardTypedData)?.data
            else { reply(FlutterError(code: "map", message: "Missing map", details: nil)); return }
            assetWorker.async {
                do {
                    let apply: () -> Void
                    switch name {
                    case "clouds":
                        let cloud = try engine.weatherMaps.clouds(data)
                        apply = { engine.cover = cloud }
                    case "radar":
                        let radar = try engine.weatherMaps.radar(data)
                        apply = { engine.radar = radar }
                    case "lightning":
                        let cells = try engine.weatherMaps.lightning(data)
                        apply = { engine.lightning = cells }
                    default: throw EarthError.invalidImage
                    }
                    DispatchQueue.main.async {
                        apply()
                        print("Updated \(name)")
                        reply(nil)
                    }
                } catch {
                    DispatchQueue.main.async {
                        reply(FlutterError(code: "map", message: "Invalid image", details: nil))
                    }
                }
            }
        default: reply(FlutterMethodNotImplemented)
        }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard view.window != nil, let renderer else { return }
        let now = CACurrentMediaTime()
        let seconds = look.frame ?? Float(now-started)
        updateSize()
        var active = look
        if camera.reducedMotion {
            active.flags.remove("drift")
            active.flags.remove("lightning")
        }
        if let probe, now >= probe.start+FrameProbe.duration {
            finishProbe(probe, effects: Array(active.flags))
        }
        probe?.step(camera: &camera, at: now)
        camera.step(at: now)
        if camera.moving || probe != nil { lastActive = now }
        refreshRate(interacting: now-lastActive < 2.5)
        let sample = probe?.frame(at: now, target: view.preferredFramesPerSecond,
                                  drawable: view.drawableSize, state: pacing.thermalName)
        renderer.draw(in: view, look: active, camera: camera, now: look.fixedUTC ?? Date(),
                      seconds: seconds, markers: markers(), sample: sample)
    }

    deinit {
        metal.isPaused = true
        channel.setMethodCallHandler(nil)
    }
}
