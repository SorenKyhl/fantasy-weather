import Flutter
import MetalKit

final class EarthFactory: NSObject, FlutterPlatformViewFactory {
    private let messenger: FlutterBinaryMessenger

    init(_ messenger: FlutterBinaryMessenger) { self.messenger = messenger }

    func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
        EarthView(frame: frame, identifier: viewId, messenger: messenger)
    }

    func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol { FlutterStandardMessageCodec.sharedInstance() }
}

final class EarthView: NSObject, FlutterPlatformView, MTKViewDelegate {
    private let metal: MTKView
    private let channel: FlutterMethodChannel
    private var renderer: GlobeRenderer?
    private var look = Look()
    private var started = CACurrentMediaTime()
    private var whenReady: FlutterResult?
    private var startupError: FlutterError?
    private let assetWorker = DispatchQueue(label: "weather.images", qos: .utility)

    init(frame: CGRect, identifier: Int64, messenger: FlutterBinaryMessenger) {
        let device = MTLCreateSystemDefaultDevice()
        metal = MTKView(frame: frame, device: device)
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
        metal.delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(memoryWarning),
            name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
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
                    self.metal.isPaused = false
                    self.whenReady?(self.look.mode)
                    self.whenReady = nil
                    print("Earth ready")
                }
            } catch {
                DispatchQueue.main.async { self?.failure(String(describing: error)) }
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
            else if renderer != nil { reply(look.mode) }
            else { whenReady = reply }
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
        let seconds = look.frame ?? Float(CACurrentMediaTime()-started)
        renderer.draw(in: view, look: look, pose: look.pose, now: look.fixedUTC ?? Date(), seconds: seconds)
    }

    deinit {
        metal.isPaused = true
        channel.setMethodCallHandler(nil)
    }
}
