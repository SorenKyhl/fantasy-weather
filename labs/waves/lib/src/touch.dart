part of 'widget.dart';

/// Explicitly mark a custom control as the launch rectangle. This passive
/// marker does not enter the gesture arena. Ordinary tap buttons work directly.
class WaveSource extends SingleChildRenderObjectWidget {
  const WaveSource({super.key, required super.child});

  @override
  RenderProxyBox createRenderObject(BuildContext context) => _Marker();
}

class _Marker extends RenderProxyBox {}

// Radius and hold time are positive and skewed. Tracking their logarithms
// prevents a single very long press from dominating the next interaction.
class _Typical {
  _Typical(double value, this.spread) : mean = math.log(value);

  double mean, spread;
  int samples = 0;

  double relative(double value, double min, double max, bool learn) {
    final delta = math.log(value) - mean;
    final strength = 1 / (1 + math.exp(-1.8 * delta / spread));
    if (learn) {
      final weight = math.max(.08, 1 / (3 + samples++));
      mean += weight * delta;
      final variance = spread * spread + weight * delta * delta;
      spread = math.sqrt(variance * (1 - weight)).clamp(min, max);
    }
    return strength;
  }
}

class _Touch {
  final _age = Stopwatch();
  final _duration = _Typical(110, .55);
  final _contact = _Typical(26, .28);
  int? _pointer;
  Duration _start = Duration.zero;
  Rect? bounds;
  Offset? at;
  double _radius = 0, _force = -1;
  int _millis = 0;
  double? _measured;

  bool get recent => _age.isRunning && _age.elapsedMilliseconds < 2000;

  void down(
    PointerDownEvent event,
    RenderBox area,
    Rect? Function(RenderObject?) rectOf,
  ) {
    if (_pointer != null) return;
    _pointer = event.pointer;
    _start = event.timeStamp;
    _age
      ..reset()
      ..start();
    _force = -1;
    _measured = null;
    _millis = 0;
    _radius = 0;
    _read(event);
    at = event.localPosition;
    final hit = BoxHitTestResult();
    area.hitTest(hit, position: at!);
    RenderBox? source;
    for (final entry in hit.path) {
      final box = entry.target;
      if (box is _Marker) {
        source = box;
        break;
      }
      if (box is RenderSemanticsGestureHandler && box.onTap != null ||
          box is RenderSemanticsAnnotations && box.properties.button == true) {
        source ??= box as RenderBox;
      }
    }
    bounds = rectOf(source);
  }

  void _read(PointerEvent event) {
    _radius = math.max(_radius, event.radiusMajor);
    final span = event.pressureMax - event.pressureMin;
    // Many touchscreens report a constant 1 of 1 even with a light tap.
    if (span > 0 &&
        event.pressure > 0 &&
        (event.pressureMax > 1 || event.pressure < event.pressureMax)) {
      _force = math.max(
        _force,
        unit((event.pressure - event.pressureMin) / span),
      );
    }
  }

  void move(PointerMoveEvent event) {
    if (event.pointer == _pointer) _read(event);
  }

  void up(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    _millis = (event.timeStamp - _start).inMilliseconds;
    _pointer = null;
  }

  void cancel(PointerCancelEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    _age.stop();
  }

  double get value {
    if (_measured != null) return _measured!;
    final ms = _pointer == null ? _millis : _age.elapsedMilliseconds;
    final learn = _pointer == null && ms > 20 && ms < 800;
    final hold = _duration.relative(
      math.max(16.0, ms.toDouble()),
      .3,
      .8,
      learn,
    );
    final contact = _radius > 1
        ? _contact.relative(_radius, .16, .45, learn)
        : null;
    double result;
    if (_force >= 0) {
      final force = 1 - math.exp(-4 * _force);
      result = contact == null
          ? .65 * force + .35 * hold
          : .45 * force + .35 * contact + .2 * hold;
    } else {
      result = contact == null ? hold : .6 * contact + .4 * hold;
    }
    if (_pointer == null) _measured = result;
    return result;
  }
}
