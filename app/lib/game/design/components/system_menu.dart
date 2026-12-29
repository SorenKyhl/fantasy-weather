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
    if (!widget.system) return widget.child;
    return Stack(
      children: [
        ExcludeSemantics(child: widget.child),
        Positioned.fill(
          child: UiKitView(
            viewType: 'pull-down-menu',
            creationParamsCodec: const StandardMessageCodec(),
            creationParams: _content,
            onPlatformViewCreated: (id) {
              _menu = MethodChannel('pull-down-menu/$id')
                ..setMethodCallHandler((call) async {
                  if (call.method == 'opened') widget.onOpened?.call();
                  if (call.method == 'selected') {
                    widget.onSelected(int.parse(call.arguments as String));
                  }
                });
            },
          ),
        ),
      ],
    );
  }
}
