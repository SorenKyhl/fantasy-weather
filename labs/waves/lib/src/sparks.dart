import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'front.dart';

// A low-discrepancy sequence keeps even a sparse burst balanced. It also makes
// every seek, replay and backwards pass land on exactly the same particles.
double _frac(double x) => x - x.floor();

class _Seed {
  _Seed(int index) {
    double sample(double stride) => _frac(stride * index);
    final lane = sample(.7548776662);
    column = .92 * (2 * lane - 1);
    dx = math.cos(lane * 2 * math.pi);
    dy = math.sin(lane * 2 * math.pi);
    speed = .35 + .72 * math.sqrt(sample(.8191725134));
    drift = 15 + 50 * sample(.6710436067);
    sway = 3 + 11 * sample(.4142135624);
    frequency = 2.5 + 3.5 * sample(.7320508076);
    twinkle = 8 + 12 * sample(.2360679775);
    phase = 2 * math.pi * sample(.6180339887);
    life = .4 + .6 * sample(.6457513111);
    brightness = .3 + .7 * sample(.6055512755);
    hop = .16 + .14 * sample(.1231056256);
    offset = sample(.472135955);
    final diameter = sample(.5497004779);
    size = .55 + .45 * diameter * diameter;
  }

  late final double column,
      dx,
      dy,
      speed,
      drift,
      sway,
      frequency,
      twinkle,
      phase,
      life,
      brightness,
      hop,
      offset,
      size;
}

/// One small sprite, one draw call, no per-frame lists, offsets or paints.
class Sparks {
  final _paint = Paint()..filterQuality = FilterQuality.low;
  final _seeds = <_Seed>[];
  Image? _sprite;
  late Float32List _transforms, _rects;
  late Int32List _colors;
  double _pitch = 0;
  int _count = 0;

  void configure(WaveFront f, double pitch) {
    final count = f.style.particleCount;
    if (count == 0) {
      _count = 0;
      return;
    }
    if (_sprite == null || (pitch == 0) != (_pitch == 0)) {
      _sprite?.dispose();
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      final paint = Paint()..color = const Color(0xffffffff);
      if (pitch == 0) {
        canvas.drawCircle(const Offset(8, 8), 7.5, paint);
      } else {
        canvas.drawRect(const Rect.fromLTWH(0, 0, 16, 16), paint);
      }
      final picture = recorder.endRecording();
      _sprite = picture.toImageSync(16, 16);
      picture.dispose();
    }
    _pitch = pitch;
    if (_count == count) return;
    _count = count;
    _transforms = Float32List(4 * count);
    _rects = Float32List(4 * count);
    _colors = Int32List(count);
    for (var i = 0; i < count; i++) {
      if (_seeds.length <= i) _seeds.add(_Seed(i + 1));
      _rects[i * 4 + 2] = _rects[i * 4 + 3] = 16;
    }
  }

  void draw(Canvas canvas, WaveFront f) {
    final s = f.style;
    if (_count == 0 || s.particleSize <= 0 || f.flight >= s.particleLife) {
      return;
    }
    final age = math.max(0.0, f.flight);
    final pre = math.max(.001, s.anticipation);
    final gather =
        smooth(f.time / (.35 * pre)) *
        smooth(-f.flight / (.25 * pre)) *
        unit(s.gatherDots * f.depth);
    if (!f.launched && gather == 0) return;
    final scale = f.scale;
    final diameter = s.particleSize * math.sqrt(scale);
    final spread = unit(s.particleSpread);
    final fade = s.verticalFade * f.height;
    for (var i = 0; i < _count; i++) {
      final seed = _seeds[i];
      var alpha =
          seed.brightness *
          (.85 + .15 * math.sin(seed.twinkle * f.time + seed.phase));
      double x, y;
      if (f.launched) {
        final life = seed.life * s.particleLife;
        alpha *= smooth((life - age) / math.max(.001, life * .45));
        final sway =
            seed.sway *
            math.sin(age * seed.frequency + seed.phase) *
            unit(age * 4);
        final distance = f.start + (f.radius - f.start) * seed.speed * spread;
        final drift = age * seed.drift * spread;
        if (f.ring) {
          x = f.x + seed.dx * (distance + drift) - seed.dy * sway;
          y = f.y + seed.dy * (distance + drift) + seed.dx * sway;
        } else {
          final fan = 1 + .22 * f.moved * seed.speed * spread;
          final tangent = f.halfLength * seed.column * fan + sway;
          final normal =
              distance * (1 - .3 * seed.column * seed.column) + drift;
          x = f.x + tangent * f.cosine + normal * f.sine;
          y = f.y + tangent * f.sine - normal * f.cosine;
        }
      } else {
        final step = f.time / seed.hop + seed.offset;
        final part = _frac(step);
        alpha *= gather * smooth(part * 4) * smooth((1 - part) / .45);
        final key = (i + 1) * 12.9898 + step.floor() * 78.233;
        final lane = _frac(math.sin(key + 37.719) * 43758.5453);
        final away = _frac(math.sin(key + 75.438) * 43758.5453);
        final min = s.particleGap + s.particleFlight + (f.ring ? f.start : 0);
        final distance = min + away * math.max(0, s.particleReach - min);
        final flight = s.particleFlight * part * part;
        if (f.ring) {
          final angle = lane * 2 * math.pi;
          x = f.centerX + math.cos(angle) * (distance - flight);
          y = f.centerY + math.sin(angle) * (distance - flight);
        } else {
          final along = (2 * lane - 1) * (f.halfLength + 24);
          final limit = f.halfLength - f.start;
          final dx = along.clamp(-limit, limit) - along;
          final ratio =
              flight / math.max(1, math.sqrt(dx * dx + distance * distance));
          final side = along + dx * ratio;
          final out = f.halfDepth + distance * (1 - ratio);
          x = f.centerX + (f.sideways ? out : side);
          y = f.centerY + (f.sideways ? side : -out);
        }
      }
      var size = diameter * seed.size;
      if (_pitch > 0) {
        x = ((x / _pitch).floor() + .5) * _pitch;
        y = ((y / _pitch).floor() + .5) * _pitch;
        size = math.min(_pitch * scale, size * 1.35);
      }
      final k = i * 4;
      if (fade > 0) alpha *= unit(math.min(y, f.height - y) / fade);
      _transforms[k] = size / 16;
      _transforms[k + 2] = scale * x - size / 2;
      _transforms[k + 3] = scale * y - size / 2;
      _colors[i] =
          ((alpha * 255).round() << 24) | (f.light ? 0x0d0d0d : 0xffffff);
    }
    canvas.drawRawAtlas(
      _sprite!,
      _transforms,
      _rects,
      _colors,
      BlendMode.srcIn,
      null,
      _paint,
    );
  }

  void dispose() => _sprite?.dispose();
}
