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

    init(frame: CGRect, identifier: Int64, messenger: FlutterBinaryMessenger) {
        let device = MTLCreateSystemDefaultDevice()
        metal = MTKView(frame: frame, device: device)
        channel = FlutterMethodChannel(name: "earth/\(identifier)", binaryMessenger: messenger)
        super.init()
        metal.isPaused = true
        metal.backgroundColor = .black
        metal.colorPixelFormat = GlobeRenderer.outputFormat
        metal.framebufferOnly = true
        metal.preferredFramesPerSecond = 60
        metal.delegate = self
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
                    print("Earth ready")
                }
            } catch {
                DispatchQueue.main.async { self?.failure(String(describing: error)) }
            }
        }
    }

    func view() -> UIView { metal }

    private func failure(_ message: String) {
        print("Earth startup: \(message)")
        channel.invokeMethod("error", arguments: message)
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
