import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import 'design/design.dart';

/// The resistance UIKit scroll views use past a limit: the sheet follows the
/// finger less and less, and never further than [dimension].
double rubberBand(double over, double dimension, [double c = 0.55]) =>
    (1 - 1 / (over * c / dimension + 1)) * dimension;

/// The finger travel that shows as [shown] past the limit.
double rubberBandInverse(double shown, double dimension, [double c = 0.55]) =>
    shown / (c * (1 - shown / dimension));

/// How fast the sheet moves for one unit of finger speed at [over].
double rubberBandSlope(double over, double dimension, [double c = 0.55]) {
  final d = over * c / dimension + 1;
  return c / (d * d);
}

/// The city sheet's position: how many points of it show above the bottom
/// edge. One value drives the sheet, the tab bar and the fades, so they can
/// never disagree. Rest points are 0 (closed) and [height] (open).
///
/// A drag follows the finger one to one, with a rubber band above [height].
/// A release hands the finger's speed to a spring, so the speed has no step.
class SheetMotion {
  SheetMotion(TickerProvider vsync)
    : position = AnimationController.unbounded(vsync: vsync, value: 0);

  final AnimationController position;
  double height = 336;

  /// Called once when a release or a call decides the sheet will close,
  /// before it has finished moving, so the camera can leave with it.
  VoidCallback? onClosing;

  /// Called with true when the sheet starts to move (a finger takes it, or
  /// a spring starts) and with false when it is still again. Edges only.
  ValueChanged<bool>? onActive;

  double _finger = 0;
  bool _open = false, _held = false, _active = false;

  void _setActive(bool active) {
    if (active == _active) return;
    _active = active;
    onActive?.call(active);
  }

  // Still means: no finger on the sheet and no spring that moves it.
  void _rest() {
    if (!_held && !position.isAnimating) _setActive(false);
  }

  bool get isOpen => _open;

  /// 0 closed, 1 open. Never past 1 during the rubber band.
  double get progress => (position.value / height).clamp(0.0, 1.0);

  static const _tolerance = Tolerance(distance: 0.3, velocity: 3);

  double _shown(double finger) =>
      finger <= height ? finger : height + rubberBand(finger - height, height);

  void open({bool animate = true}) => _go(true, position.velocity, animate);

  void close({bool animate = true}) => _go(false, position.velocity, animate);

  void hold() {
    _held = true;
    _setActive(true);
    position.stop();
    final shown = position.value;
    _finger = shown <= height
        ? shown
        : height + rubberBandInverse(shown - height, height);
  }

  void drag(double dy) {
    _finger -= dy;
    position.value = _shown(_finger);
  }

  /// [velocity] is the finger's vertical speed in points per second, down
  /// positive, as Flutter reports it.
  void release(double velocity, {bool animate = true}) {
    _held = false;
    final up = -velocity;
    // Where the finger's momentum would carry the sheet in about 180 ms.
    final projected = _finger + up * 0.18;
    final speed = _finger > height
        ? up * rubberBandSlope(_finger - height, height)
        : up;
    _go(projected > height / 2, speed, animate);
  }

  void _go(bool open, double velocity, bool animate) {
    if (_open && !open) onClosing?.call();
    _open = open;
    final target = open ? height : 0.0;
    if (!animate) {
      position.value = target;
      _rest();
      return;
    }
    _setActive(true);
    // An interrupted spring ends here too. Another spring or a finger
    // keeps the sheet active.
    position
        .animateWith(
          SpringSimulation(
            Motion.settle,
            position.value,
            target,
            velocity,
            tolerance: _tolerance,
            // End exactly on the rest point: the last step is under a third
            // of a point.
            snapToEnd: true,
          ),
        )
        .whenCompleteOrCancel(_rest);
  }

  void dispose() {
    position.dispose();
    _setActive(false);
  }
}
