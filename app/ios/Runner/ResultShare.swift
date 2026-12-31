import Flutter
import ImageIO
import LinkPresentation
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
        if let image { return [ResultImage(image, caption: text), text] }
        return [text]
    }
}

/// With a separate caption UIKit can otherwise show a text-only preview.
/// Use only the supplied card, without a URL, link lookup or temporary file.
final class ResultImage: NSObject, UIActivityItemSource {
    let image: UIImage
    let caption: String

    init(_ image: UIImage, caption: String) {
        self.image = image
        self.caption = caption
    }

    func activityViewControllerPlaceholderItem(_ controller: UIActivityViewController) -> Any { image }

    func activityViewController(
        _ controller: UIActivityViewController, itemForActivityType type: UIActivity.ActivityType?
    ) -> Any? { image }

    func activityViewControllerLinkMetadata(_ controller: UIActivityViewController) -> LPLinkMetadata? {
        let preview = LPLinkMetadata()
        preview.title = caption
        // iOS crops a wide or tall image to the center of a square. Fit
        // the complete score in that preview. The item stays full size.
        let size = CGSize(width: 68, height: 68)
        let ratio = 64 / max(image.size.width, image.size.height)
        let thumb = UIGraphicsImageRenderer(size: size).image { context in
            UIColor(white: 0.04, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let w = ratio * image.size.width
            let h = ratio * image.size.height
            image.draw(in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
        }
        let provider = NSItemProvider(object: thumb)
        preview.imageProvider = provider
        preview.iconProvider = provider
        return preview
    }
}

enum ResultShare {
    /// No third-party bundle ID, recipient, text or image in the result.
    static func outcome(_ completed: Bool, _ activity: UIActivity.ActivityType?) -> [String:Any] {
        var fields: [String:Any] = ["completed":completed]
        guard let activity else { return fields }
        switch activity {
        case .copyToPasteboard: fields["activity"] = "copy"
        case .saveToCameraRoll: fields["activity"] = "save"
        case .print: fields["activity"] = "print"
        case .airDrop: fields["activity"] = "airdrop"
        case .message: fields["activity"] = "messages"
        case .mail: fields["activity"] = "mail"
        default: fields["activity"] = "other"
        }
        return fields
    }

    // Scope presentation to the engine displaying this card. No global
    // window search, disk file, photo permission or plugin dependency.
    static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(name: "fantasy_weather/share", binaryMessenger: registrar.messenger())
        // UIKit may defer presentation. The host still has no presented
        // controller if a second request arrives in that short window.
        var presenting = false
        channel.setMethodCallHandler { call, reply in
            guard call.method == "shareResult" else {
                reply(FlutterMethodNotImplemented)
                return
            }
            guard !presenting, let host = registrar.viewController, let view = host.viewIfLoaded,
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
            sheet.overrideUserInterfaceStyle = .dark
            if let popover = sheet.popoverPresentationController {
                popover.sourceView = view
                popover.sourceRect = card.anchor(in: view.bounds)
            }
            presenting = true
            sheet.completionWithItemsHandler = { activity, completed, _, error in
                presenting = false
                if error != nil {
                    reply(
                        FlutterError(
                            code: "share_failed", message: "The activity could not complete", details: nil))
                } else {
                    reply(outcome(completed,activity))
                }
            }
            host.present(sheet, animated: true)
        }
    }
}
