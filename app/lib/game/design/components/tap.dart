import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../design.dart';

/// The one way to make a part of the screen a tap target. It gives the tap
/// its [haptic] and its record (one `client.ui.tapped` with [id]) before
/// it calls [onTap], so a new target can be neither silent nor unseen: a
/// rule test fails on a tap target that is made without it. With [press]
/// the part gets a little smaller while a finger is on it.
class Tap extends StatefulWidget {
  const Tap({
    super.key,
    required this.id,
    this.data,
    required this.onTap,
    required this.child,
    this.haptic = Haptic.select,
    this.press = false,
  });

  /// The control's name in the record: `page.control`.
  final String id;

  /// What else the record says about this tap: flat, and never a text
  /// that a person typed.
  final Map<String, Object>? data;

  /// Null turns the target off: no call, no haptic and no record.
  final VoidCallback? onTap;

  /// [Haptic.none] only where another owner speaks for the tap.
  final Haptic haptic;
  final bool press;
  final Widget child;

  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool _down = false;

  void _set(bool down) {
    if (widget.press && down != _down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final onTap = widget.onTap;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: onTap == null ? null : (_) => _set(true),
      onTapUp: onTap == null ? null : (_) => _set(false),
      onTapCancel: onTap == null ? null : () => _set(false),
      onTap: onTap == null
          ? null
          : () {
              Haptics.play(widget.haptic);
              Telemetry.tap(widget.id, widget.data);
              onTap();
            },
      child: widget.press
          ? Pressed(down: _down, child: widget.child)
          : widget.child,
    );
  }
}

/// A control under a finger: a little smaller, and back when the finger
/// lifts. The move is short and can turn round at any point.
class Pressed extends StatelessWidget {
  const Pressed({super.key, required this.down, required this.child});

  final bool down;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: down ? Motion.pressed : 1,
    duration: Motion.press,
    curve: Motion.ease,
    child: child,
  );
}

/// A finger that stays down on a part and can slide over it: [onHeld] gets
/// the finger's place in the part while it is down, and null when it
/// lifts. The phone ticks when the hold starts. One `client.ui.held` with
/// [id] is recorded when the finger lifts, with what [data] says then.
class Hold extends StatefulWidget {
  const Hold({
    super.key,
    required this.id,
    this.data,
    required this.onHeld,
    required this.child,
  });

  final String id;
  final Map<String, Object> Function()? data;
  final ValueChanged<Offset?> onHeld;
  final Widget child;

  @override
  State<Hold> createState() => _HoldState();
}

class _HoldState extends State<Hold> {
  final _time = Stopwatch();

  void _lift() {
    if (_time.isRunning) {
      _time.stop();
      Telemetry.held(widget.id, _time.elapsedMilliseconds, widget.data?.call());
    }
    widget.onHeld(null);
  }

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    behavior: HitTestBehavior.opaque,
    gestures: {
      LongPressGestureRecognizer:
          GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
            () => LongPressGestureRecognizer(duration: Motion.hold),
            (hold) => hold
              ..onLongPressStart = (at) {
                Haptics.play(Haptic.select);
                _time
                  ..reset()
                  ..start();
                widget.onHeld(at.localPosition);
              }
              ..onLongPressMoveUpdate = ((at) =>
                  widget.onHeld(at.localPosition))
              ..onLongPressEnd = ((_) => _lift())
              ..onLongPressCancel = _lift,
          ),
    },
    child: widget.child,
  );
}
