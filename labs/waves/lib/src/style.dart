import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

part 'palette.dart';

/// Vertical rises from below. Horizontal enters from the left. Center is radial.
enum WaveType { vertical, horizontal, center }

/// The appearance of the surface behind the effect.
enum WaveAppearance { auto, dark, light }

/// Follow the platform unless deliberately previewing one of the two modes.
enum WaveMotion { system, always, never }

/// A smooth band of light or a grid of luminous pixels.
enum WaveLook { glow, dither }

/// How often the lens should sample changes to the two faces during a run.
enum WaveLive { changes, frozen, animations }

/// All lengths use reference-phone points, and times use seconds.
/// [speed] scales the whole clock. [travel] only affects the moving front.
/// Use [lineCount] above one for extra thin contours inside the crest.
@immutable
class WaveStyle {
  const WaveStyle({
    this.type = WaveType.vertical,
    WavePalette? palette,
    this.look = WaveLook.glow,
    this.speed = 1,
    double? anticipation,
    double? travel,
    this.launchGap = 0,
    this.returnSpeed = 1.45,
    this.easeX1 = 0.22,
    this.easeY1 = 1,
    this.easeX2 = 0.36,
    this.easeY2 = 1,
    this.orientation = 0.5,
    double? pull,
    double? inhale,
    double? gatherGlow,
    double? gatherDots,
    this.pressureResponse = 1,
    this.pressureTiming = 1.8,
    this.pressureDepth = 1.6,
    this.pressureStrength = 1.5,
    double? amplitude,
    double? lensWidth,
    double? aberration,
    double? swell,
    double? blur,
    double? blurAhead,
    double? blurBehind,
    double? lead,
    double? tail,
    double? strength,
    this.lineCount = 1,
    this.verticalFade = 0,
    this.rimWidth = 14,
    this.rimUnevenness = 1,
    double? rimStrength,
    double? rimSoftness,
    this.rimPulse = 0.6,
    this.linger = -0.35,
    double? rimFade,
    this.rimX1 = 0.42,
    this.rimY1 = 0,
    this.rimX2 = 0.58,
    this.rimY2 = 1,
    this.hairlineWidth = 1.5,
    this.hairlineOpacity = 0.9,
    this.hairlineWhite = 0.95,
    double? hairlineLinger,
    this.hairlineFade = 3,
    int? particleCount,
    this.particleSize = 1.8,
    double? particleReach,
    double? particleFlight,
    double? particleGap,
    double? particleLife,
    double? particleSpread,
    this.pixelSize = 1,
    this.pixelGlow = 0.6,
    this.pixelDust = 1.5,
  }) : assert(speed > 0),
       assert(returnSpeed > 0),
       assert((travel ?? 1) > 0),
       assert((anticipation ?? 0) >= 0),
       assert((particleCount ?? 0) >= 0),
       assert((particleLife ?? 0) >= 0),
       assert(lineCount >= 1 && lineCount <= 5),
       assert(verticalFade >= 0 && verticalFade <= .5),
       assert(orientation >= 0 && orientation <= 1),
       palette =
           palette ??
           (type == WaveType.center ? WavePalette.green : WavePalette.colorful),
       anticipation = anticipation ?? (type == WaveType.center ? 0.25 : 0.5),
       travel = travel ?? (type == WaveType.center ? 3.43 : 2.28),
       pull = pull ?? (type == WaveType.center ? 14.4 : 24),
       inhale = inhale ?? (type == WaveType.center ? 33.6 : 56),
       gatherGlow = gatherGlow ?? (type == WaveType.center ? 0 : 0.33),
       gatherDots = gatherDots ?? (type == WaveType.center ? 0 : 1),
       amplitude = amplitude ?? (type == WaveType.center ? 20.4 : 34),
       lensWidth = lensWidth ?? (type == WaveType.center ? 90 : 150),
       aberration = aberration ?? (type == WaveType.center ? 0 : 0.78),
       swell = swell ?? (type == WaveType.center ? 13.2 : 22),
       blur = blur ?? (type == WaveType.center ? 10.8 : 18),
       blurAhead = blurAhead ?? (type == WaveType.center ? 54 : 90),
       blurBehind = blurBehind ?? (type == WaveType.center ? 144 : 240),
       lead = lead ?? (type == WaveType.center ? 78 : 130),
       tail = tail ?? (type == WaveType.center ? 180 : 300),
       strength = strength ?? (type == WaveType.center ? 0.6 : 0.92),
       rimStrength = rimStrength ?? (type == WaveType.center ? 0.6 : 0.82),
       rimSoftness = rimSoftness ?? (type == WaveType.center ? 205.8 : 343),
       rimFade = rimFade ?? (type == WaveType.center ? 2.51 : 3.03),
       hairlineLinger =
           hairlineLinger ?? (type == WaveType.center ? 0.96 : 0.47),
       particleCount = particleCount ?? (type == WaveType.center ? 89 : 64),
       particleReach = particleReach ?? (type == WaveType.center ? 90 : 150),
       particleFlight = particleFlight ?? (type == WaveType.center ? 18 : 30),
       particleGap = particleGap ?? (type == WaveType.center ? 11 : 24),
       particleLife = particleLife ?? (type == WaveType.center ? 3.93 : 2.19),
       particleSpread = particleSpread ?? (type == WaveType.center ? 0.64 : 1);

  final WaveType type;
  final WavePalette palette;
  final WaveLook look;

  // Timing
  final double speed,
      anticipation,
      travel,
      launchGap,
      returnSpeed,
      easeX1,
      easeY1,
      easeX2,
      easeY2;

  // Touch & pull
  final double orientation,
      pull,
      inhale,
      gatherGlow,
      gatherDots,
      pressureResponse,
      pressureTiming,
      pressureDepth,
      pressureStrength;

  // Lens & colour
  final double amplitude,
      lensWidth,
      aberration,
      swell,
      blur,
      blurAhead,
      blurBehind,
      lead,
      tail,
      strength;
  final int lineCount;

  /// Fraction of the height at each end over which to fade light and sparks.
  /// Zero keeps the full band. This leaves the refracted faces opaque.
  final double verticalFade;

  // Edges
  final double rimWidth,
      rimUnevenness,
      rimStrength,
      rimSoftness,
      rimPulse,
      linger,
      rimFade,
      rimX1,
      rimY1,
      rimX2,
      rimY2,
      hairlineWidth,
      hairlineOpacity,
      hairlineWhite,
      hairlineLinger,
      hairlineFade;

  // Sparks & pixels
  final double particleSize,
      particleReach,
      particleFlight,
      particleGap,
      particleLife,
      particleSpread,
      pixelSize,
      pixelGlow,
      pixelDust;
  final int particleCount;

  /// Duration of an unscaled wave, including the last edge and particle.
  double get seconds =>
      anticipation +
      math.max(
        math.max(travel * 0.6, particleLife),
        linger + math.max(rimFade, hairlineLinger + hairlineFade),
      );

  /// Wall-clock duration of an ordinary forward play, at neutral pressure.
  Duration get duration =>
      Duration(microseconds: (seconds * 1e6 / speed).round());
}
