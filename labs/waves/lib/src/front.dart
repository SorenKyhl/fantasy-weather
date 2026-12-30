import 'dart:math' as math;
import 'dart:ui';

import 'style.dart';

double unit(double x) => x.clamp(0.0, 1.0);

double smooth(double fraction) {
  final t = unit(fraction);
  return t * t * (3 - 2 * t);
}

// Solve the parametric x-coordinate first. Horner form keeps this cheap and
// bisection stays well behaved even with flat tangents at either end.
double _axis(double t, double a, double b) =>
    t * (3 * a + t * (3 * b - 6 * a + t * (1 + 3 * (a - b))));

double ease(double x, double x1, double y1, double x2, double y2) {
  if (x <= 0 || x >= 1) return unit(x);
  var lo = 0.0;
  var hi = 1.0;
  for (var i = 0; i < 22; i++) {
    final mid = (lo + hi) * .5;
    if (_axis(mid, unit(x1), unit(x2)) < x) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return _axis((lo + hi) * .5, y1, y2);
}

double gain(double base, double pressure, double response) => math
    .pow(math.max(1, base), (2 * unit(pressure) - 1) * unit(response))
    .toDouble();

double autoScale(Size size) =>
    math.sqrt(size.width * size.height / (393 * 852)).clamp(.6, 2.2);

Rect _origin(WaveType type, double w, double h, Offset? touch) {
  switch (type) {
    case WaveType.center:
      return Rect.fromCircle(center: touch ?? Offset(w / 2, h / 2), radius: 29);
    case WaveType.horizontal:
      return Rect.fromCenter(
        center: Offset(0, h / 2),
        width: 40,
        height: math.min(h / 2, 240),
      );
    case WaveType.vertical:
      return Rect.fromCenter(
        center: Offset(w / 2, math.max(h / 2, h - 53)),
        width: math.max(1, math.min(w - 48, 345)),
        height: 58,
      );
  }
}

/// A reusable sample of the moving capsule. Geometry is calculated only when
/// the box, source, press, or style changes. All distances here are in points.
class WaveFront {
  WaveFront({
    required this.style,
    required Size size,
    required this.scale,
    Rect? source,
    Offset? focus,
    double pressure = .5,
    this.light = false,
  }) : width = size.width / scale,
       height = size.height / scale,
       ring = style.type == WaveType.center,
       sideways = style.type == WaveType.horizontal,
       depth = gain(style.pressureDepth, pressure, style.pressureResponse),
       power = gain(style.pressureStrength, pressure, style.pressureResponse) {
    final at = focus == null ? null : focus / scale;
    final box = source == null || source.isEmpty
        ? _origin(style.type, width, height, at)
        : Rect.fromLTRB(
            source.left / scale,
            source.top / scale,
            source.right / scale,
            source.bottom / scale,
          );
    centerX = box.center.dx;
    centerY = box.center.dy;
    halfLength = (sideways ? box.height : box.width) * .5;
    halfDepth = (sideways ? box.width : box.height) * .5;
    start = math.min(halfLength, halfDepth);
    final delta = ring || at == null
        ? 0.0
        : sideways
        ? at.dy - centerY
        : at.dx - centerX;
    _bias =
        (delta / math.max(halfLength, 1)).clamp(-1.0, 1.0) * style.orientation;
    _reach = _cornerDistance();
    final stretch = ring ? 1.0 : 1.4;
    _clearance = _reach + (style.swell * power + 60) * stretch;
    _wipeDistance =
        _reach +
        (style.rimSoftness + style.swell * power) * stretch -
        start +
        style.rimSoftness;
  }

  final WaveStyle style;
  final double width, height, scale, depth, power;
  final bool ring, sideways, light;
  late final double centerX, centerY, halfLength, halfDepth, start;
  late final double _bias, _reach, _clearance, _wipeDistance;

  double x = 0,
      y = 0,
      cosine = 1,
      sine = 0,
      spine = 0,
      stretch = 1,
      radius = 0,
      wave = 0,
      time = 0,
      flight = 0,
      moved = 0,
      energy = 0,
      gravity = 0,
      glow = 0,
      rim = 0,
      wipe = 0,
      fineWipe = 0;
  bool get launched => flight > 0;
  bool get cleared => radius > _clearance;
  double get _turn => sideways ? math.pi / 2 : 0;

  double _cornerDistance() {
    final a = _turn + .45 * _bias;
    final c = math.cos(a);
    final s = math.sin(a);
    final ox = centerX + (sideways ? 0 : halfLength * _bias);
    final oy = centerY + (sideways ? halfLength * _bias : 0);
    var squared = 0.0;
    for (var i = 0; i < 4; i++) {
      final dx = (i.isEven ? 0 : width) - ox;
      final dy = (i < 2 ? 0 : height) - oy;
      final across = (dx * c + dy * s) * (ring ? 1 : 1.4);
      final along = dy * c - dx * s;
      squared = math.max(squared, across * across + along * along);
    }
    return math.sqrt(squared);
  }

  double _wipe(double age, double fade) =>
      start -
      style.rimSoftness +
      _wipeDistance *
          ease(
            age / math.max(fade, .01),
            style.rimX1,
            style.rimY1,
            style.rimX2,
            style.rimY2,
          );

  void sample(double progress) {
    final s = style;
    time = unit(progress) * s.seconds;
    flight = time - s.anticipation;
    final gather = smooth(time / math.max(.001, s.anticipation));
    final u = unit(flight / s.travel);
    moved = ease(u, s.easeX1, s.easeY1, s.easeX2, s.easeY2);
    final bias = _bias * smooth(moved * 10);
    x = centerX + (sideways ? 0 : bias * halfLength);
    y = centerY + (sideways ? bias * halfLength : 0);
    final turn = _turn + bias * .45;
    cosine = math.cos(turn);
    sine = math.sin(turn);
    stretch = ring ? 1 : 1 + .4 * smooth(moved * 2);
    spine = ring ? 0 : (halfLength - start) * (1 - smooth(moved / .45));
    final opening = start + math.max(0, s.launchGap);
    radius = flight < 0
        ? opening + depth * s.inhale * (1 - gather)
        : opening + moved * (_clearance + 100 - opening);
    wave = power * s.swell * smooth(moved / .3);
    gravity = s.pull * depth * gather * (1 - smooth(flight / .22));
    final fade = 1 - smooth((u - .2) / .35);
    energy = smooth(u / .05) * fade;
    final tint = light ? .6 : 1.0;
    final initial = unit(.5 * s.gatherGlow * depth) * tint;
    glow = flight < 0
        ? gather * initial
        : (initial + (1 - initial) * smooth(u / .07)) * fade;
    rim =
        unit(s.rimStrength * power) *
        tint *
        smooth(10 * u) *
        (1 - smooth((progress - .9) * 10));
    wipe = _wipe(flight - s.linger, s.rimFade);
    fineWipe = _wipe(flight - s.linger - s.hairlineLinger, s.hairlineFade);
  }
}
