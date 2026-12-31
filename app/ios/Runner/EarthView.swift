import Flutter
import MetalKit

extension Assets {
    static var bundled: Assets {
        let path = FlutterDartProject.lookupKey(forAsset: "assets")
        return Assets(root: Bundle.main.bundleURL.appendingPathComponent(path))
    }
}

final class EarthFactory: NSObject, FlutterPlatformViewFactory {
    private let messenger: FlutterBinaryMessenger

    init(_ messenger: FlutterBinaryMessenger) { self.messenger = messenger }

    func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
        EarthView(frame: frame, identifier: viewId, messenger: messenger, args: args)
    }

    func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol { FlutterStandardMessageCodec.sharedInstance() }
}

/// UIKit and the Flutter channel stay on the main thread. The display loop
/// receives value samples and a Metal layer, never a view or a touch object.
final class EarthView: NSObject, FlutterPlatformView {
    private let metal: TouchSurface
    private let channel: FlutterMethodChannel
    private let impact = UIImpactFeedbackGenerator(style: .light)
    private let display = DisplayLoop()
    private let scene: GlobeScene
    private var previousIdlePolicy: Bool?
    private var studyCover: UILabel?
    private var stillViews = [String:UIImageView]()

    init(frame: CGRect, identifier: Int64, messenger: FlutterBinaryMessenger, args: Any?) {
        let cities = (args as? [[String: Any]] ?? []).compactMap(CityPoint.init)
        let device = MTLCreateSystemDefaultDevice()
        metal = TouchSurface(frame: frame)
        let layer = metal.metalLayer
        layer.device = device
        layer.pixelFormat = GlobeRenderer.outputFormat
        let look = Look()
        // Local, opt-in lab log only. Do not put battery data in the
        // device channel or analytics, or keep monitoring after the read.
        if look.mode == "sustained" || ProcessInfo.processInfo.environment["GLOBE_RECOVERY_STUDY"] != nil {
            let phone = UIDevice.current
            let monitoring = phone.isBatteryMonitoringEnabled
            phone.isBatteryMonitoringEnabled = true
            let battery = Int((phone.batteryLevel*100).rounded())
            print("Earth power battery \(battery) thermal \(ProcessInfo.processInfo.thermalState.rawValue) lowPower \(ProcessInfo.processInfo.isLowPowerModeEnabled)")
            phone.isBatteryMonitoringEnabled = monitoring
        }
        layer.framebufferOnly = !look.recordTransition
        layer.presentsWithTransaction = false
        layer.isOpaque = true
        channel = FlutterMethodChannel(name: "earth/\(identifier)", binaryMessenger: messenger)
        scene = GlobeScene(cities: cities, display: display, layer: layer, look: look)
        super.init()

        scene.emit = { [weak self] event, arguments in
            DispatchQueue.main.async { self?.channel.invokeMethod(event, arguments: arguments) }
        }
        scene.castStills = { [weak self] stills in
            DispatchQueue.main.async { self?.setCastStills(stills) }
        }
        scene.diagnostic = { [weak self] mode in
            DispatchQueue.main.async { self?.setDiagnostic(mode) }
        }
        scene.gameSurface = { [weak metal] enabled in
            DispatchQueue.main.async { metal?.gameSurface = enabled }
        }
        scene.haptic = { [weak self] strength in
            DispatchQueue.main.async {
                if let strength { self?.impact.impactOccurred(intensity: strength) }
                else { self?.impact.prepare() }
            }
        }
        display.start(layer: layer) { [weak scene] in scene?.draw() }
        let assets = Assets.bundled
        let reduced = UIAccessibility.isReduceMotionEnabled
        display.post { [scene] in
            scene.reducedMotion = reduced
            scene.load(device: device, assets: assets)
        }
        channel.setMethodCallHandler { [display, scene, weak metal] call, reply in
            display.post {
                scene.command(call) { result in
                    let inset = call.method == "setBarValues" && result == nil ? scene.bottomInset : nil
                    DispatchQueue.main.async {
                        if let inset { metal?.bottomInset = inset }
                        reply(result)
                    }
                }
            }
        }
        metal.backgroundColor = .black
        metal.isMultipleTouchEnabled = true
        metal.input = { [display, scene] sample, phase in
            let received = CACurrentMediaTime()
            display.post { scene.input(sample, phase, received: received) }
        }
        metal.viewport = { [display, scene] size, drawable, maximum, visible in
            display.post { scene.resize(size, pixels: drawable, maximum: maximum, visible: visible) }
        }
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(memoryWarning),
            name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
        center.addObserver(self, selector: #selector(suspend), name: UIScene.willDeactivateNotification, object: nil)
        center.addObserver(self, selector: #selector(resume), name: UIScene.didActivateNotification, object: nil)
        center.addObserver(self, selector: #selector(powerChanged), name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(powerChanged), name: .NSProcessInfoPowerStateDidChange, object: nil)
        center.addObserver(self, selector: #selector(motionChanged), name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }

    /// Recovery path independent of shader compilation and mesh decoding.
    /// These noninteractive views never take a recognizer from the planet.
    private func setCastStills(_ stills: [CastStill]) {
        for key in Array(stillViews.keys) where !stills.contains(where: { $0.slot == key }) {
            stillViews.removeValue(forKey: key)?.removeFromSuperview()
        }
        for still in stills {
            let view = stillViews[still.slot] ?? UIImageView()
            if view.accessibilityIdentifier != still.model.rawValue {
                view.accessibilityIdentifier = still.model.rawValue
                view.isUserInteractionEnabled = false
                view.isAccessibilityElement = false
                let url = Assets.bundled.url("cast/\(still.model.rawValue).webp")
                view.image = UIImage(contentsOfFile: url.path)
                view.contentMode = .scaleAspectFit
                if view.superview == nil { metal.addSubview(view) }
                stillViews[still.slot] = view
            }
            view.frame = still.rect
        }
    }

    // Test launches only. Never expose alternating layers as flashes, and
    // restore the idle policy on completion, touch cancellation or suspension.
    private func setDiagnostic(_ mode: String?) {
        if mode == "sustained" || mode == "rest" {
            if previousIdlePolicy == nil { previousIdlePolicy = UIApplication.shared.isIdleTimerDisabled }
            UIApplication.shared.isIdleTimerDisabled = true
        } else if let previousIdlePolicy {
            UIApplication.shared.isIdleTimerDisabled = previousIdlePolicy
            self.previousIdlePolicy = nil
        }
        if mode == "costs" || mode == "weatherCost" || mode == "rest" {
            let cover = UILabel(frame: metal.bounds)
            cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            cover.backgroundColor = UIColor(red: 0.02, green: 0.05, blue: 0.09, alpha: 1)
            cover.textColor = .white
            cover.textAlignment = .center
            let duration = mode == "weatherCost" ? 18 : 16
            cover.text = mode == "rest" ? "Cooling before the 5-minute test" : "Measuring GPU time · \(duration) s"
            metal.addSubview(cover)
            studyCover = cover
        } else if let cover = studyCover {
            studyCover = nil
            // Leave time for any queued diagnostic frames to present.
            DispatchQueue.main.asyncAfter(deadline: .now()+0.3) { cover.removeFromSuperview() }
        }
    }

    @objc private func motionChanged() {
        let reduced = UIAccessibility.isReduceMotionEnabled
        display.post { [scene] in scene.reducedMotion = reduced }
    }

    @objc private func suspend() { display.post { [scene] in scene.suspend() } }
    @objc private func resume() { display.post { [scene] in scene.resume() } }
    @objc private func powerChanged() {
        // Preserve even a short fair interval while the display thread is
        // busy. Reading both values later could collapse two notifications.
        let state = ProcessInfo.processInfo.thermalState
        let saving = ProcessInfo.processInfo.isLowPowerModeEnabled
        display.post { [scene] in scene.powerChanged(heat:state,lowPower:saving) }
    }
    @objc private func memoryWarning() { display.post { [scene] in scene.memoryWarning() } }

    func view() -> UIView { metal }

    deinit {
        if let previousIdlePolicy { UIApplication.shared.isIdleTimerDisabled = previousIdlePolicy }
        channel.setMethodCallHandler(nil)
        display.stop()
    }
}
