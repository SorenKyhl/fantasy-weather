import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design.dart';

/// The system pull-down menu of iOS on a control: a clear system button
/// lies over [child] and opens the menu at it. Without [system] (a widget
/// test) only [child] shows, and its own tap opens the menu that Flutter
/// draws.
class SystemMenu extends StatefulWidget {
  const SystemMenu({
    super.key,
    required this.label,
    required this.entries,
    required this.onSelected,
    required this.child,
    this.onOpened,
    this.system = true,
  });

  /// What a screen reader says for the button.
  final String label;
  final List<MenuEntry> entries;
  final ValueChanged<int> onSelected;
  final VoidCallback? onOpened;
  final bool system;
  final Widget child;

  @override
  State<SystemMenu> createState() => _SystemMenuState();
}

class _SystemMenuState extends State<SystemMenu> {
  MethodChannel? _menu;
  bool _down = false;

  void _press(bool down) {
    if (down != _down && mounted) setState(() => _down = down);
  }

  Map<String, Object> get _content => {
    'label': widget.label,
    'items': [
      for (final entry in widget.entries)
        {
          'id': '${entry.id}',
          'title': entry.title,
          'subtitle': ?entry.detail,
          'checked': entry.checked,
        },
    ],
  };

  @override
  void didUpdateWidget(SystemMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The native view keeps its first lines until it is told the new ones.
    _menu?.invokeMethod<void>('items', _content).ignore();
  }

  @override
  void dispose() {
    _menu?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.system || defaultTargetPlatform == TargetPlatform.android) {
      return widget.child;
    }
    // The system button takes the touch, so the control under it cannot see
    // a tap. The finger's own events still pass here: the control gets a
    // little smaller under the finger, and the system button stays as it is.
    return Listener(
      onPointerDown: (_) => _press(true),
      onPointerUp: (_) => _press(false),
      onPointerCancel: (_) => _press(false),
      child: Stack(
        children: [
          ExcludeSemantics(
            child: Pressed(down: _down, child: widget.child),
          ),
          Positioned.fill(
            child: UiKitView(
              viewType: 'pull-down-menu',
              creationParamsCodec: const StandardMessageCodec(),
              creationParams: _content,
              onPlatformViewCreated: (id) {
                _menu = MethodChannel('pull-down-menu/$id')
                  ..setMethodCallHandler((call) async {
                    // The system gives no haptic for its menu: these do.
                    if (call.method == 'opened') {
                      _press(false);
                      Haptics.play(Haptic.select);
                      widget.onOpened?.call();
                    }
                    if (call.method == 'selected') {
                      Haptics.play(Haptic.select);
                      widget.onSelected(int.parse(call.arguments as String));
                    }
                  });
              },
            ),
          ),
        ],
      ),
    );
  }
}
