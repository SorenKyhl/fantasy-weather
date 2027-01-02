import 'package:flutter/widgets.dart';

import '../design.dart';

/// Fingers that move and zoom a part: one finger moves it, two zoom it.
/// The part's owner changes it in [onChange]; this hears the fingers and
/// records one `client.ui.pinched` with [id] when they lift. Never an
/// event while they move.
class Pinch extends StatefulWidget {
  const Pinch({
    super.key,
    required this.id,
    required this.onChange,
    this.onEnd,
    required this.child,
  });

  final String id;

  /// Since the last call: how far the fingers moved, how much they spread
  /// (1 is no change), and where their middle is, in this part.
  final void Function(Offset moved, double spread, Offset at) onChange;
  final VoidCallback? onEnd;
  final Widget child;

  @override
  State<Pinch> createState() => _PinchState();
}

class _PinchState extends State<Pinch> {
  final _time = Stopwatch();
  Offset _moved = Offset.zero;
  double _scale = 1, _last = 1;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    onScaleStart: (_) {
      _moved = Offset.zero;
      _scale = _last = 1;
      _time
        ..reset()
        ..start();
    },
    onScaleUpdate: (update) {
      final spread = update.scale / _last;
      _last = update.scale;
      _scale = update.scale;
      _moved += update.focalPointDelta;
      widget.onChange(update.focalPointDelta, spread, update.localFocalPoint);
    },
    onScaleEnd: (_) {
      _time.stop();
      widget.onEnd?.call();
      Telemetry.pinched(
        widget.id,
        dx: _moved.dx,
        dy: _moved.dy,
        scale: _scale,
        ms: _time.elapsedMilliseconds,
      );
    },
    child: widget.child,
  );
}
