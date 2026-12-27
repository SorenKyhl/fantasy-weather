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

/// UIKit and the Flutter channel stay on the main thread. The display loop
/// receives value samples and a Metal layer, never a view or a touch object.
final class EarthView: NSObject, FlutterPlatformView {
    private let metal: TouchSurface
    private let channel: FlutterMethodChannel
    private let impact = UIImpactFeedbackGenerator(style: .light)
    private let display = DisplayLoop()
    private let scene: GlobeScene

    init(frame: CGRect, identifier: Int64, messenger: FlutterBinaryMessenger, args: Any?) {
        let cities = (args as? [[String: Any]] ?? []).compactMap(CityPoint.init)
        let device = MTLCreateSystemDefaultDevice()
        metal = TouchSurface(frame: frame)
        let layer = metal.metalLayer
        layer.device = device
        layer.pixelFormat = GlobeRenderer.outputFormat
        layer.framebufferOnly = true
        layer.presentsWithTransaction = false
        layer.isOpaque = true
        channel = FlutterMethodChannel(name: "earth/\(identifier)", binaryMessenger: messenger)
        scene = GlobeScene(cities: cities, display: display, layer: layer)
        super.init()

        scene.emit = { [weak self] event, arguments in
            DispatchQueue.main.async { self?.channel.invokeMethod(event, arguments: arguments) }
        }
        scene.haptic = { [weak self] strength in
            DispatchQueue.main.async {
                if let strength { self?.impact.impactOccurred(intensity: strength) }
                else { self?.impact.prepare() }
            }
        }
        display.start(layer: layer) { [weak scene] in scene?.draw() }
        let path = FlutterDartProject.lookupKey(forAsset: "assets")
        let assets = Assets(root: Bundle.main.bundleURL.appendingPathComponent(path))
        let reduced = UIAccessibility.isReduceMotionEnabled
        display.post { [scene] in
            scene.reducedMotion = reduced
            scene.load(device: device, assets: assets)
        }
        channel.setMethodCallHandler { [display, scene] call, reply in
            display.post {
                scene.command(call) { result in
                    DispatchQueue.main.async { reply(result) }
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

    @objc private func motionChanged() {
        let reduced = UIAccessibility.isReduceMotionEnabled
        display.post { [scene] in scene.reducedMotion = reduced }
    }

    @objc private func suspend() { display.post { [scene] in scene.suspend() } }
    @objc private func resume() { display.post { [scene] in scene.resume() } }
    @objc private func powerChanged() { display.post { [scene] in scene.powerChanged() } }
    @objc private func memoryWarning() { display.post { [scene] in scene.memoryWarning() } }

    func view() -> UIView { metal }

    deinit {
        channel.setMethodCallHandler(nil)
        display.stop()
    }
}
