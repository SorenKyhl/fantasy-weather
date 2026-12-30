import 'package:flutter/widgets.dart';
import 'package:flutter_distortion_waves/flutter_distortion_waves.dart';

const _teal = Color(0xff00ceb8);
const _ice = Color(0xff7fe3f5);
const _breeze = WavePalette(
  colors: [_teal, _ice, _teal, Color(0xff3be6d2)],
  ahead: _ice,
  behind: _teal,
);

/// The colour-only pass measured for the first Monday win.
const monday = Study(
  Rect.fromLTWH(6, 48, 34, 114),
  type: WaveType.horizontal,
  strength: .46,
  scale: .75,
  particles: 20,
);

/// A short preset local to the design studies. All figures are logical pixels.
class Study {
  const Study(
    this.emitter, {
    this.palette = _breeze,
    this.type = WaveType.center,
    this.strength = .4,
    this.scale = .65,
    this.corner = 0,
    this.particles = 12,
    this.speed = 1,
    this.lens = false,
    this.swell = 9,
  });

  final Rect emitter;
  final int particles;
  final WavePalette palette;
  final WaveType type;
  final double scale, strength, speed, corner, swell;
  final bool lens;

  WaveStyle get style => WaveStyle(
    type: type,
    palette: palette,
    anticipation: .06,
    travel: 1.04,
    speed: speed,
    pull: lens ? 3 : 0,
    amplitude: lens ? 7 : 0,
    aberration: .08,
    blur: lens ? 3 : 0,
    gatherGlow: 0,
    gatherDots: 0,
    lead: 68,
    tail: 168,
    swell: swell,
    strength: strength,
    linger: 0,
    rimWidth: 6,
    rimStrength: lens ? .5 : 0,
    verticalFade: lens ? 0 : .24,
    rimFade: .47,
    hairlineOpacity: .5,
    hairlineLinger: 0,
    hairlineFade: .52,
    particleCount: particles,
    particleLife: .58,
    particleSize: 3.2,
    particleSpread: .87,
  );

  Widget layer({
    WaveController? controller,
    double? progress,
    Widget? from,
    Widget? to,
    ValueChanged<bool>? onFinish,
    bool prewarm = true,
    WaveMotion reducedMotion = WaveMotion.system,
  }) {
    assert(lens == (to != null));
    final effect = DistortionWave(
      controller: controller,
      style: style,
      scale: scale,
      cornerRadius: corner,
      source: emitter,
      appearance: WaveAppearance.dark,
      scrub: progress,
      capture: lens,
      prewarm: prewarm,
      reducedMotion: reducedMotion,
      onFinish: onFinish,
      revealedContent: to,
      child:
          from ??
          ColoredBox(
            color: lens ? const Color(0xff18202f) : const Color(0x00000000),
          ),
    );
    return lens ? effect : IgnorePointer(child: effect);
  }
}
