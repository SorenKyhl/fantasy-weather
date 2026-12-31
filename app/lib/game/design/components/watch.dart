import 'package:flutter/widgets.dart';

import '../design.dart';

/// Says one time that a finger came down anywhere on its child, and lets
/// the touch go on to what is under the finger. It records one
/// `client.ui.touched` with [id]. For a moment that a touch ends.
class TouchWatch extends StatelessWidget {
  const TouchWatch({
    super.key,
    required this.id,
    required this.onTouch,
    required this.child,
  });

  final String id;
  final VoidCallback onTouch;
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) {
      Telemetry.event('client.ui.touched', {'control': id});
      onTouch();
    },
    child: child,
  );
}

/// Hears the lists inside it: one `client.ui.scrolled` when a list comes
/// to rest at another place, and nothing while it moves.
class ScrollWatch extends StatefulWidget {
  const ScrollWatch({super.key, required this.id, required this.child});

  final String id;
  final Widget child;

  @override
  State<ScrollWatch> createState() => _ScrollWatchState();
}

class _ScrollWatchState extends State<ScrollWatch> {
  double? _last;

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollEndNotification>(
        onNotification: (end) {
          final at = end.metrics.pixels;
          if (at.round() != _last?.round()) {
            final most = end.metrics.maxScrollExtent;
            Telemetry.event('client.ui.scrolled', {
              'control': widget.id,
              'from': (_last ?? 0).round(),
              'to': at.round(),
              if (most > 0) 'percent': (at / most * 100).round().clamp(0, 100),
            });
            _last = at;
          }
          return false;
        },
        child: widget.child,
      );
}
