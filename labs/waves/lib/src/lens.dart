import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show debugPrint;

import 'front.dart';
import 'sparks.dart';
import 'style.dart';

/// Both the host app and the package's own tests use this program. A package
/// dependency gets a qualified asset key. A package running its own tests does not.
Future<FragmentProgram> loadProgram() async {
  const file = 'shaders/wave.frag';
  try {
    return await FragmentProgram.fromAsset('packages/distortion_waves/$file');
  } on Exception {
    return FragmentProgram.fromAsset(file);
  }
}

/// A view owns its three textures. Only image changes or blur edits rebuild
/// them. Downsample before filtering so a broad halo has a small kernel.
class Textures {
  Textures(this.sharp, double blur, Size points) {
    if (blur > 0) {
      near = _filter(7, points);
      if (blur > 7) far = _filter(blur, points);
    }
  }

  final Image sharp;
  Image? near, far;

  Image _filter(double radius, Size points) {
    // Keep the blur sigma close to five texels, even at device scale.
    final sigma = radius * sharp.width / points.width;
    final stride = math.max(1, (sigma / 5).round());
    final w = math.max(1, (sharp.width / stride).round());
    final h = math.max(1, (sharp.height / stride).round());
    // Impeller's small separable filter resolves a narrower spread than
    // the WebGL mip chain. Measured against the same 3× fixture.
    final spread = sigma * 1.15 / stride;
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final target = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
    // Apply sigma in the small target's coordinates. On Impeller, putting
    // the filter on the scaled image draw also scales the kernel.
    canvas.saveLayer(
      target,
      Paint()
        ..imageFilter = ImageFilter.blur(
          sigmaX: spread,
          sigmaY: spread,
          tileMode: TileMode.clamp,
        ),
    );
    canvas.drawImageRect(
      sharp,
      Rect.fromLTWH(0, 0, sharp.width.toDouble(), sharp.height.toDouble()),
      target,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
    final picture = recorder.endRecording();
    final result = picture.toImageSync(w, h);
    picture.dispose();
    return result;
  }

  void bind(FragmentShader shader, int slot) {
    shader
      ..setImageSampler(slot, sharp, filterQuality: FilterQuality.low)
      ..setImageSampler(
        slot + 1,
        near ?? sharp,
        filterQuality: FilterQuality.low,
      )
      ..setImageSampler(
        slot + 2,
        far ?? near ?? sharp,
        filterQuality: FilterQuality.low,
      );
  }

  void dispose() {
    sharp.dispose();
    near?.dispose();
    far?.dispose();
  }
}

/// Owns the reusable GPU state for one transition surface.
class Lens {
  Lens(FragmentProgram program) : _shader = program.fragmentShader();

  // The package has one fragment program. Binding its uniforms alone does
  // not force a driver to compile it. Exercise the actual draw once, offscreen.
  static Future<void>? _warmup;
  static bool _ready = false;

  Future<void>? prepare(WaveFront front) {
    if (_ready) return null;
    return _warmup ??= _warmShader(front);
  }

  Future<void> _warmShader(WaveFront front) async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    front.sample(.2);
    paint(canvas, front, .2);
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(4, 4);
      image.dispose();
    } on Exception catch (error) {
      // Some renderers can draw onscreen but do not support readback.
      debugPrint('DistortionWave skipped offscreen warmup ($error)');
    } finally {
      picture.dispose();
      _ready = true;
      _warmup = null;
    }
  }

  final FragmentShader _shader;
  final _paint = Paint();
  final _hills = Float64List(21);
  final _sparks = Sparks();
  late double _perimeter;
  late Rect _bounds;

  // Linear sRGB -> LMS -> OKLab, done only on palette changes.
  static double _linear(double x) =>
      x <= .04045 ? x / 12.92 : math.pow((x + .055) / 1.055, 2.4).toDouble();

  static double _root(double x) => math.pow(x, 1 / 3).toDouble();

  void _ink(int slot, Color color) {
    final r = _linear(color.r);
    final g = _linear(color.g);
    final b = _linear(color.b);
    final l = _root(.412222 * r + .536333 * g + .051446 * b);
    final m = _root(.211903 * r + .680700 * g + .107397 * b);
    final s = _root(.088302 * r + .281719 * g + .629979 * b);
    _shader
      ..setFloat(slot, .210454 * l + .793618 * m - .004072 * s)
      ..setFloat(slot + 1, 1.977998 * l - 2.428592 * m + .450594 * s)
      ..setFloat(slot + 2, .025904 * l + .782772 * m - .808676 * s);
  }

  static double _noise(double x) {
    final v = math.sin(x) * 43758.5453;
    return v - v.floor();
  }

  /// Uniform rows match shaders/wave.frag. All constants are bound once.
  void bind(WaveFront f, Size size, double corner, double dpr) {
    _bounds = Offset.zero & size;
    final s = f.style;
    final p = f.light ? s.palette.light ?? s.palette : s.palette;
    final n = math.min(9, p.colors.length);
    if (n == 0) {
      throw ArgumentError('A wave palette needs at least one colour.');
    }
    final r = math.min(corner, size.shortestSide / 2) / f.scale;
    final tint = f.light ? .6 : 1.0;
    final noLine = f.light && s.palette == WavePalette.mono;
    final pitch = s.look == WaveLook.glow
        ? 0.0
        : math.max(2, (3.2 * s.pixelSize * dpr).round()) / (f.scale * dpr);
    _shader
      ..setFloat(0, f.width)
      ..setFloat(1, f.height)
      ..setFloat(2, f.scale)
      ..setFloat(3, r)
      ..setFloat(19, f.ring ? f.start : 0)
      ..setFloat(22, f.light ? 1 : 0)
      ..setFloat(23, f.ring ? 1 : 0)
      ..setFloat(24, s.amplitude * f.power)
      ..setFloat(25, s.lensWidth)
      ..setFloat(26, unit(s.aberration * f.power))
      ..setFloat(27, s.blur * (f.light ? .35 : 1))
      ..setFloat(28, math.max(.001, s.blurAhead))
      ..setFloat(29, math.max(.001, s.blurBehind * (f.light ? .5 : 1)))
      ..setFloat(30, math.max(.001, s.lead))
      ..setFloat(31, math.max(.001, s.tail))
      ..setFloat(32, unit(s.strength * f.power) * tint)
      ..setFloat(33, s.lineCount.toDouble())
      ..setFloat(34, n.toDouble())
      ..setFloat(35, s.rimWidth)
      ..setFloat(36, s.rimUnevenness)
      ..setFloat(37, s.rimPulse)
      ..setFloat(38, math.max(.001, s.rimSoftness))
      ..setFloat(39, s.hairlineWidth / math.sqrt(f.scale))
      ..setFloat(40, noLine ? 0 : s.hairlineOpacity * tint)
      ..setFloat(41, s.hairlineWhite)
      ..setFloat(44, pitch)
      ..setFloat(45, s.pixelGlow)
      ..setFloat(46, s.pixelDust)
      ..setFloat(47, f.scale * dpr)
      ..setFloat(115, s.verticalFade > 0 ? 1 / (s.verticalFade * f.height) : 0);
    for (var i = 0; i < n; i++) {
      _ink(76 + 4 * i, p.colors[i]);
    }
    _ink(112, p.ahead);
    _ink(116, p.behind);
    _perimeter = 2 * (f.width + f.height) + (2 * math.pi - 8) * r;
    for (var i = 0; i < 7; i++) {
      _hills[3 * i] = _noise(i * 12.9898 + 1.3);
      _hills[3 * i + 1] = _noise(i * 78.233 + 4.1);
      final span = _noise(i * 39.425 + 2.7);
      _shader.setFloat(49 + 4 * i, 7 / (.2 + .25 * span));
    }
    _sparks.configure(f, pitch);
  }

  void images(Textures first, Textures? second, {required bool capture}) {
    first.bind(_shader, 0);
    (second ?? first).bind(_shader, 3);
    _shader.setFloat(21, capture ? 1 : 0);
    _paint.shader = _shader;
  }

  void paint(Canvas canvas, WaveFront f, double progress) {
    _shader
      ..setFloat(4, f.x)
      ..setFloat(5, f.y)
      ..setFloat(6, f.cosine)
      ..setFloat(7, f.sine)
      ..setFloat(8, f.spine)
      ..setFloat(9, f.radius)
      ..setFloat(10, f.stretch)
      ..setFloat(11, f.wave)
      ..setFloat(12, f.gravity)
      ..setFloat(13, f.energy)
      ..setFloat(14, f.glow)
      ..setFloat(15, f.time)
      ..setFloat(16, f.rim)
      ..setFloat(17, f.wipe)
      ..setFloat(18, f.fineWipe)
      ..setFloat(20, f.launched ? 1 : 0)
      ..setFloat(42, f.cleared && f.energy == 0 && f.gravity == 0 ? 1 : 0)
      ..setFloat(43, progress);
    if (f.rim > 0) {
      final pulse = f.style.rimPulse;
      for (var i = 0; i < 7; i++) {
        final jitter = _hills[3 * i];
        final seed = _hills[3 * i + 1];
        final drift = (44 * seed - 22) * (1 + 2 * pulse) / _perimeter;
        final oscillation =
            f.time * (1.1 + 1.2 * jitter) * (1 + pulse) + 2.4 * i;
        final height =
            (.2 + 2.6 * seed) *
            (1 + (.25 + .3 * pulse) * math.sin(oscillation));
        _shader
          ..setFloat(48 + 4 * i, (i + .35 * jitter) / 7 + f.time * drift)
          ..setFloat(50 + 4 * i, height);
      }
    }
    canvas.drawRect(_bounds, _paint);
    _sparks.draw(canvas, f);
  }

  void dispose() {
    _sparks.dispose();
    _shader.dispose();
  }
}
