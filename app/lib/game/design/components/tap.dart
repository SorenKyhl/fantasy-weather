import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../design.dart';

/// The one way to make a part of the screen a tap target. It gives the tap
/// its [haptic] before it calls [onTap], so a new target cannot be silent:
/// a rule test fails on a tap target that is made without it. With [press]
/// the part gets a little smaller while a finger is on it.
class Tap extends StatefulWidget {
  const Tap({
    super.key,
    required this.onTap,
    required this.child,
    this.haptic = Haptic.select,
    this.press = false,
  });

  /// Null turns the target off: no call and no haptic.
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
/// lifts. The phone ticks when the hold starts.
class Hold extends StatelessWidget {
  const Hold({super.key, required this.onHeld, required this.child});

  final ValueChanged<Offset?> onHeld;
  final Widget child;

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
                onHeld(at.localPosition);
              }
              ..onLongPressMoveUpdate = ((at) => onHeld(at.localPosition))
              ..onLongPressEnd = ((_) => onHeld(null))
              ..onLongPressCancel = (() => onHeld(null)),
          ),
    },
    child: child,
  );
}
