import Flutter
import UIKit

/// The chip is rendered by Flutter. Only the tap target and pop-up are
/// native. Keep the selected week in Flutter, including across reorders.
struct PullDownItems {
    struct Item {
        let id: String
        let title: String
        let subtitle: String?
        let checked: Bool
    }
    let label: String?
    let items: [Item]

    init?(_ payload: Any?) {
        let params = payload as? [String: Any]
        guard let entries = (params?["items"] ?? payload) as? [[String: Any]] else { return nil }
        if let raw = params?["label"], !(raw is String) { return nil }
        label = params?["label"] as? String
        var ids: Set<String> = []
        var list: [Item] = []
        for entry in entries {
            guard let id = entry["id"] as? String, !id.isEmpty, ids.insert(id).inserted,
                let title = entry["title"] as? String, !title.isEmpty,
                let state = entry["checked"] as? NSNumber,
                CFGetTypeID(state) == CFBooleanGetTypeID()
            else { return nil }
            if let raw = entry["subtitle"], !(raw is String || raw is NSNull) { return nil }
            list.append(
                Item(id: id, title: title, subtitle: entry["subtitle"] as? String, checked: state.boolValue))
        }
        items = list
    }

    func apply(to button: UIButton, onSelect: @escaping (String) -> Void) {
        // The Flutter surface stays dark even with a light system appearance.
        button.overrideUserInterfaceStyle = .dark
        if let label { button.accessibilityLabel = label }
        button.accessibilityValue = items.first(where: \.checked)?.title
        button.isEnabled = !items.isEmpty
        let actions = items.map { item in
            let action = UIAction(title: item.title, state: item.checked ? .on : .off) { _ in onSelect(item.id) }
            // UIMenuElement provides this setter on iOS 15. The Swift
            // UIMenuLeaf overlay on UIAction requires iOS 16.
            (action as UIMenuElement).subtitle = item.subtitle
            return action
        }
        button.menu = actions.isEmpty ? nil : UIMenu(children: actions)
    }
}

/// UIAction and the dismissal animator can finish in either order. Relate
/// the end callback to its own opening and give selection one run-loop turn.
struct MenuSession {
    private(set) var open: UUID?

    mutating func begin() -> UUID {
        let token = UUID()
        open = token
        return token
    }

    mutating func selected() { open = nil }

    mutating func dismissed(_ token: UUID) -> Bool {
        guard open == token else { return false }
        open = nil
        return true
    }
}

private final class WeekButton: UIButton {
    var report: ((String,String?) -> Void)?
    private var session = MenuSession()

    func picked(_ id: String) {
        session.selected()
        report?("selected",id)
    }

    override func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
        willDisplayMenuFor configuration: UIContextMenuConfiguration,
        animator: UIContextMenuInteractionAnimating?) {
        super.contextMenuInteraction(interaction,willDisplayMenuFor:configuration,animator:animator)
        if let prior = session.open, session.dismissed(prior) { report?("closed",nil) }
        _ = session.begin()
        report?("opened",nil)
    }

    override func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
        willEndFor configuration: UIContextMenuConfiguration,
        animator: UIContextMenuInteractionAnimating?) {
        super.contextMenuInteraction(interaction,willEndFor:configuration,animator:animator)
        guard let token = session.open else { return }
        let check = { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.session.dismissed(token) else { return }
                self.report?("closed",nil)
            }
        }
        if let animator { animator.addCompletion(check) } else { check() }
    }
}

final class PullDownFactory: NSObject, FlutterPlatformViewFactory {
    private let messenger: FlutterBinaryMessenger
    init(_ messenger: FlutterBinaryMessenger) { self.messenger = messenger }

    func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
        FlutterStandardMessageCodec.sharedInstance()
    }

    func create(withFrame frame: CGRect, viewIdentifier id: Int64, arguments args: Any?) -> FlutterPlatformView {
        PullDownMenu(frame: frame, identifier: id, messenger: messenger, args: args)
    }
}

final class PullDownMenu: NSObject, FlutterPlatformView {
    private let button = WeekButton(type: .custom)
    private let channel: FlutterMethodChannel

    init(frame: CGRect, identifier: Int64, messenger: FlutterBinaryMessenger, args: Any?) {
        channel = FlutterMethodChannel(name: "pull-down-menu/\(identifier)", binaryMessenger: messenger)
        super.init()
        button.frame = frame
        button.backgroundColor = .clear
        button.showsMenuAsPrimaryAction = true
        button.changesSelectionAsPrimaryAction = false
        if #available(iOS 16.0, *) {
            // UIKit places the first item closest to a chip above or below the menu.
            button.preferredMenuElementOrder = .priority
        }
        button.report = { [weak self] event, id in
            #if targetEnvironment(simulator)
            if ProcessInfo.processInfo.environment["GLOBE_TRACE_TELEMETRY"] == "1" {
                print("Week menu "+event)
            }
            #endif
            self?.channel.invokeMethod(event,arguments:id)
        }
        button.isEnabled = false
        if let initial = PullDownItems(args) { update(initial) }
        channel.setMethodCallHandler { [weak self] call, reply in
            guard call.method == "items" else {
                reply(FlutterMethodNotImplemented)
                return
            }
            guard let self, let model = PullDownItems(call.arguments) else {
                reply(FlutterError(code: "menu_items", message: "Invalid menu items", details: nil))
                return
            }
            self.update(model)
            reply(nil)
        }
    }

    private func update(_ model: PullDownItems) {
        model.apply(to: button) { [weak self] id in self?.button.picked(id) }
    }

    func view() -> UIView { button }
    deinit { channel.setMethodCallHandler(nil) }
}
