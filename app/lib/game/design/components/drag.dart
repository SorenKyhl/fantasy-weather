import 'package:flutter/widgets.dart';

import '../design.dart';

/// A finger that drags a part: a sheet up and down, a caption to the side.
/// The part's owner moves it; this hears the finger and records one
/// `client.ui.dragged` with [id] when the finger lifts after a move, with
/// what [outcome] says the drag did. Never an event while it moves.
class Drag extends StatefulWidget {
  const Drag({
    super.key,
    required this.id,
    this.onDown,
    this.onVertical,
    this.onVerticalEnd,
    this.onHorizontal,
    this.onHorizontalEnd,
    this.outcome,
    required this.child,
  });

  final String id;

  /// A finger came down, before it is known to drag.
  final VoidCallback? onDown;

  /// The finger moved by this much.
  final ValueChanged<double>? onVertical, onHorizontal;

  /// The finger lifted at this speed, in points a second: 0 when the
  /// system took the touch away.
  final ValueChanged<double>? onVerticalEnd, onHorizontalEnd;

  /// What the drag did, asked after the end: a detent, "closed", "next".
  final String? Function()? outcome;
  final Widget child;

  @override
  State<Drag> createState() => _DragState();
}

class _DragState extends State<Drag> {
  final _time = Stopwatch();
  double _dx = 0, _dy = 0;

  void _start() {
    _dx = _dy = 0;
    _time
      ..reset()
      ..start();
  }

  void _end(ValueChanged<double>? end, double speed) {
    end?.call(speed);
    if (!_time.isRunning) return;
    _time.stop();
    Telemetry.dragged(
      widget.id,
      dx: _dx,
      dy: _dy,
      ms: _time.elapsedMilliseconds,
      outcome: widget.outcome?.call(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vertical = widget.onVertical != null;
    final horizontal = widget.onHorizontal != null;
    final down = widget.onDown;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // What is inside speaks for itself.
      excludeFromSemantics: true,
      onVerticalDragDown: vertical && down != null ? (_) => down() : null,
      onVerticalDragStart: vertical ? (_) => _start() : null,
      onVerticalDragUpdate: vertical
          ? (drag) {
              _dy += drag.delta.dy;
              widget.onVertical!(drag.delta.dy);
            }
          : null,
      onVerticalDragEnd: vertical
          ? (drag) =>
                _end(widget.onVerticalEnd, drag.velocity.pixelsPerSecond.dy)
          : null,
      onVerticalDragCancel: vertical
          ? () => _end(widget.onVerticalEnd, 0)
          : null,
      onHorizontalDragStart: horizontal ? (_) => _start() : null,
      onHorizontalDragUpdate: horizontal
          ? (drag) {
              _dx += drag.delta.dx;
              widget.onHorizontal!(drag.delta.dx);
            }
          : null,
      onHorizontalDragEnd: horizontal
          ? (drag) =>
                _end(widget.onHorizontalEnd, drag.velocity.pixelsPerSecond.dx)
          : null,
      onHorizontalDragCancel: horizontal
          ? () => _end(widget.onHorizontalEnd, 0)
          : null,
      child: widget.child,
    );
  }
}

/// A part that lies under a system control, which takes the touch: the
/// part gets a little smaller while a finger is on it, and [over] stays as
/// it is. It hears the finger and tells nobody: it cannot act, so it needs
/// no record. [release] lets the part go when the system keeps the finger.
class Finger extends StatefulWidget {
  const Finger({
    super.key,
    required this.under,
    required this.over,
    this.release,
  });

  final Widget under, over;
  final Listenable? release;

  @override
  State<Finger> createState() => _FingerState();
}

class _FingerState extends State<Finger> {
  bool _down = false;

  void _set(bool down) {
    if (down != _down && mounted) setState(() => _down = down);
  }

  void _release() => _set(false);

  @override
  void initState() {
    super.initState();
    widget.release?.addListener(_release);
  }

  @override
  void dispose() {
    widget.release?.removeListener(_release);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: Stack(
      children: [
        ExcludeSemantics(
          child: Pressed(down: _down, child: widget.under),
        ),
        Positioned.fill(child: widget.over),
      ],
    ),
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
