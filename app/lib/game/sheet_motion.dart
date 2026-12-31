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

/// A sheet's position: how many points of it show above its foot. One value
/// drives the sheet and all that moves with it, so they can never disagree.
/// It rests only at its [detents], as a sheet of iOS does.
///
/// A drag moves the whole sheet with the finger, one to one. Past the last
/// detent the sheet itself follows less and less (a rubber band): its
/// content and its grabber never leave it. A release hands the finger's
/// speed to a spring, so the speed has no step, and the spring goes to the
/// detent that the finger's momentum points at.
class SheetMotion {
  SheetMotion(
    TickerProvider vsync, {
    List<double> detents = const [0, 336],
    double? at,
  }) : _detents = detents,
       _target = at ?? detents.first,
       position = AnimationController.unbounded(
         vsync: vsync,
         value: at ?? detents.first,
       );

  final AnimationController position;
  List<double> _detents;
  double _target;

  /// The rest heights, the lowest first. A lowest of 0 is "closed".
  List<double> get detents => _detents;

  /// New rest heights. A sheet at rest goes to the one nearest to where it
  /// was, with the spring.
  void setDetents(List<double> next, {bool animate = true}) {
    if (hasDetents(next)) return;
    final index = _detents.indexOf(_target);
    _detents = next;
    if (_held) return;
    // The same step of the ladder where there is one: tall stays tall.
    final to = index >= 0 && index < next.length ? next[index] : _near(_target);
    _go(to, position.velocity, animate && to != position.value);
  }

  /// The sheet has these rest heights now.
  bool hasDetents(List<double> next) {
    if (next.length != _detents.length) return false;
    for (var i = 0; i < next.length; i++) {
      if (next[i] != _detents[i]) return false;
    }
    return true;
  }

  double get _floor => _detents.first;

  /// The highest rest height.
  double get top => _detents.last;

  /// The city card has two rest heights: closed, and this.
  double get height => top;
  set height(double value) {
    // Only the numbers change here: this can run in a build.
    _detents = [0, value];
    if (_target > 0) _target = value;
  }

  /// Where the sheet rests, or is on its way to.
  double get target => _target;

  /// Called once when a release or a call decides the sheet will close,
  /// before it has finished moving, so the camera can leave with it.
  VoidCallback? onClosing;

  /// Called with true when the sheet starts to move (a finger takes it, or
  /// a spring starts) and with false when it is still again. Edges only.
  ValueChanged<bool>? onActive;

  /// Called with the detent when the sheet is on its way to it.
  void Function(double target, bool fromFinger)? onTarget;

  double _finger = 0;
  bool _held = false, _moved = false, _active = false;

  void _setActive(bool active) {
    if (active == _active) return;
    _active = active;
    onActive?.call(active);
  }

  // Still means: no finger on the sheet and no spring that moves it.
  void _rest() {
    if (!_held && !position.isAnimating) _setActive(false);
  }

  bool get isOpen => _target > 0;

  /// The finger, or the rest, is at the highest detent or above it.
  bool get atTop => _held ? _finger >= top : _target == top;

  /// 0 closed, 1 at the highest detent. Never past 1 in the rubber band.
  double get progress => (position.value / top).clamp(0.0, 1.0);

  static const _tolerance = Tolerance(distance: 0.3, velocity: 3);

  // Past either end the sheet itself is the rubber band.
  double _shown(double finger) {
    if (finger > top) return top + rubberBand(finger - top, top);
    // A sheet that can close goes below its foot with the finger.
    if (finger < _floor && _floor > 0) {
      return _floor - rubberBand(_floor - finger, _floor);
    }
    return finger;
  }

  double _near(double height) {
    var best = _detents.first;
    for (final detent in _detents) {
      if ((detent - height).abs() < (best - height).abs()) best = detent;
    }
    return best;
  }

  void open({bool animate = true}) => _go(top, position.velocity, animate);

  void close({bool animate = true}) => _go(_floor, position.velocity, animate);

  /// Goes to one rest height.
  void rest(double detent, {bool animate = true}) =>
      _go(_near(detent), position.velocity, animate);

  void hold() {
    // A touch alone is not a move: a tap on the sheet's content starts
    // here too. A spring that the touch stops stays "active".
    _held = true;
    _moved = false;
    position.stop();
    final shown = position.value;
    if (shown > top) {
      _finger = top + rubberBandInverse(shown - top, top);
    } else if (shown < _floor && _floor > 0) {
      _finger = _floor - rubberBandInverse(_floor - shown, _floor);
    } else {
      _finger = shown;
    }
  }

  /// How far the finger can still lift the sheet before the last detent.
  double get room => _held ? (top - _finger).clamp(0.0, double.infinity) : 0;

  void drag(double dy) {
    _moved = true;
    _setActive(true);
    _finger -= dy;
    position.value = _shown(_finger);
  }

  /// [velocity] is the finger's vertical speed in points per second, down
  /// positive, as Flutter reports it.
  void release(double velocity, {bool animate = true}) {
    _held = false;
    // A touch that moved nothing: a tap on the sheet's content. A sheet at
    // rest stays. One that the touch stopped on its way goes on to where
    // it was going, and so does one that the tap itself just sent.
    if (!_moved) {
      if (position.value == _target) return _rest();
      return _go(_target, 0, animate);
    }
    final up = -velocity;
    // Where the finger's momentum would carry the sheet in about 180 ms.
    final projected = _finger + up * 0.18;
    final speed = _finger > top
        ? up * rubberBandSlope(_finger - top, top)
        : _finger < _floor && _floor > 0
        ? up * rubberBandSlope(_floor - _finger, _floor)
        : up;
    _go(_near(projected), speed, animate, fromFinger: _moved);
  }

  void _go(
    double target,
    double velocity,
    bool animate, {
    bool fromFinger = false,
  }) {
    if (_target > 0 && target == 0) onClosing?.call();
    final changed = target != _target;
    _target = target;
    if (changed || fromFinger) onTarget?.call(target, fromFinger);
    if (!animate) {
      position.value = target;
      _rest();
      return;
    }
    _setActive(true);
    // An interrupted spring ends here too. Another spring or a finger
    // keeps the sheet active.
    final run = position.animateWith(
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
    );
    run.whenCompleteOrCancel(_rest);
    // A sheet that a finger let go says when it is at rest. One that
    // closed says nothing.
    if (fromFinger && target > 0) {
      run.then((_) => Haptics.play(Haptic.rest));
    }
  }

  void dispose() {
    position.dispose();
    _setActive(false);
  }
}

/// A list inside a sheet takes no drag of its own: [SheetDrag] moves it.
/// Its ends are firm, so the content never leaves the sheet.
class SheetListPhysics extends ClampingScrollPhysics {
  const SheetListPhysics({super.parent});

  @override
  SheetListPhysics applyTo(ScrollPhysics? ancestor) =>
      SheetListPhysics(parent: buildParent(ancestor));

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) => false;
}

/// One drag for a sheet with a list in it, as Apple Maps does it. A drag
/// anywhere moves the whole sheet. The list moves only when the sheet is at
/// its highest detent, and a drag down with the list at its start moves the
/// sheet again, in the same gesture.
class SheetDrag {
  SheetDrag(this.sheet, this.list);

  final SheetMotion sheet;
  final ScrollController list;

  ScrollPosition? get _list => list.hasClients ? list.position : null;

  void down() {
    sheet.hold();
    // A finger stops a list that still coasts.
    final at = _list;
    if (at != null) at.jumpTo(at.pixels);
  }

  void update(double dy) {
    final at = _list;
    var rest = dy;
    if (at != null && at.maxScrollExtent > 0) {
      if (rest < 0) {
        // Up: the sheet first, to its highest detent. Then the list.
        final lift = (-rest).clamp(0.0, sheet.room);
        if (lift > 0) sheet.drag(-lift);
        rest += lift;
      }
      // Down: the list first, to its start. Then the sheet.
      if (rest != 0 && sheet.atTop) {
        final next = (at.pixels - rest).clamp(0.0, at.maxScrollExtent);
        rest += next - at.pixels;
        at.jumpTo(next);
      }
    }
    if (rest != 0) sheet.drag(rest);
  }

  void up(double velocity, {bool animate = true}) {
    final at = _list;
    final scrolled = at != null && at.pixels > 0 && sheet.atTop;
    sheet.release(scrolled ? 0 : velocity, animate: animate);
    if (scrolled && at is ScrollPositionWithSingleContext) {
      at.goBallistic(-velocity);
    }
  }
}
