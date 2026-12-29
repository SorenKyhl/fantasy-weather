import Flutter
import ImageIO
import UIKit
import UniformTypeIdentifiers

/// The source rectangle is measured in Flutter's logical view coordinates,
/// independent of the size or pixel ratio of the exported card.
struct ResultCard {
    let text: String
    let image: UIImage?
    private let source: CGRect?

    init?(_ payload: Any?) {
        guard let args = payload as? [String: Any], let text = args["text"] as? String,
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        self.text = text
        if let raw = args["png"], !(raw is NSNull) {
            guard let bytes = raw as? FlutterStandardTypedData,
                let png = CGImageSourceCreateWithData(bytes.data as CFData, nil),
                CGImageSourceGetType(png) as String? == UTType.png.identifier,
                let cg = CGImageSourceCreateImageAtIndex(png, 0, nil)
            else { return nil }
            image = UIImage(cgImage: cg)
        } else {
            image = nil
        }
        if let raw = args["sourceRect"], !(raw is NSNull) {
            guard let coords = raw as? [NSNumber], coords.count == 4,
                coords.allSatisfy({ CFGetTypeID($0) != CFBooleanGetTypeID() && $0.doubleValue.isFinite })
            else { return nil }
            source = CGRect(
                x: coords[0].doubleValue, y: coords[1].doubleValue,
                width: coords[2].doubleValue, height: coords[3].doubleValue)
        } else {
            source = nil
        }
    }

    func anchor(in bounds: CGRect) -> CGRect {
        if let source, source.size.width > 0, source.size.height > 0 {
            let visible = bounds.intersection(source)
            if !visible.isEmpty { return visible }
        }
        return CGRect(x: bounds.midX - 0.5, y: bounds.midY - 0.5, width: 1, height: 1)
    }

    var items: [Any] {
        if let image { return [image, text] }
        return [text]
    }
}

enum ResultShare {
    // Scope presentation to the engine displaying this card. No global
    // window search, disk file, photo permission or plugin dependency.
    static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(name: "fantasy_weather/share", binaryMessenger: registrar.messenger())
        channel.setMethodCallHandler { call, reply in
            guard call.method == "shareResult" else {
                reply(FlutterMethodNotImplemented)
                return
            }
            guard let host = registrar.viewController, let view = host.viewIfLoaded,
                view.window != nil, host.presentedViewController == nil, !host.isBeingDismissed
            else {
                reply(FlutterError(code: "share_busy", message: "The share sheet cannot open yet", details: nil))
                return
            }
            guard let card = ResultCard(call.arguments) else {
                reply(
                    FlutterError(
                        code: "share_arguments", message: "Check the text, PNG and source rectangle", details: nil)
                )
                return
            }
            let sheet = UIActivityViewController(activityItems: card.items, applicationActivities: nil)
            if let popover = sheet.popoverPresentationController {
                popover.sourceView = view
                popover.sourceRect = card.anchor(in: view.bounds)
            }
            sheet.completionWithItemsHandler = { _, _, _, error in
                if error != nil {
                    reply(
                        FlutterError(
                            code: "share_failed", message: "The activity could not complete", details: nil))
                } else {
                    reply(nil)
                }  // Includes cancellation.
            }
            host.present(sheet, animated: true)
        }
    }
}
