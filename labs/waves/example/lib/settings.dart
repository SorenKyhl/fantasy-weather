import 'dart:ui';

import 'package:distortion_waves/distortion_waves.dart';

import 'presets.dart';

const palettes = <String, WavePalette>{
  'Spectrum': WavePalette.colorful,
  'Green': WavePalette.green,
  'Ocean': WavePalette.ocean,
  'Sunset': WavePalette.sunset,
  'Mono': WavePalette.mono,
  'Snow': snowfall,
  'Rain': downpour,
  'Temp': sunlight,
};

enum Group {
  stage('Stage'),
  colour('Colour'),
  timing('Timing'),
  touch('Touch'),
  lens('Lens'),
  edges('Edges'),
  sparks('Sparks'),
  rendering('Rendering');

  const Group(this.label);
  final String label;
}

/// Display ranges are only for the editor, never imposed on client widgets.
enum Knob {
  speed(Group.timing, 'Playback speed', 0.25, 5),
  anticipation(Group.timing, 'Anticipation', 0, 1.5),
  travel(Group.timing, 'Travel', 0.1, 6),
  launchGap(Group.timing, 'Launch gap', 0, 100),
  returnSpeed(Group.timing, 'Return speed', 0.1, 4),
  easeX1(Group.timing, 'Travel X1', 0, 1),
  easeY1(Group.timing, 'Travel Y1', 0, 1),
  easeX2(Group.timing, 'Travel X2', 0, 1),
  easeY2(Group.timing, 'Travel Y2', 0, 1),
  orientation(Group.touch, 'Touch orientation', 0, 1),
  pull(Group.touch, 'Pull', 0, 72),
  inhale(Group.touch, 'Inhale', 0, 160),
  gatherGlow(Group.touch, 'Gather glow', 0, 2),
  gatherDots(Group.touch, 'Gather dots', 0, 1),
  pressureResponse(Group.touch, 'Press response', 0, 1),
  pressureTiming(Group.touch, 'Press timing', 1, 3),
  pressureDepth(Group.touch, 'Press depth', 1, 3),
  pressureStrength(Group.touch, 'Press strength', 1, 3),
  amplitude(Group.lens, 'Amplitude', 0, 85),
  lensWidth(Group.lens, 'Lens width', 1, 400),
  aberration(Group.lens, 'RGB separation', 0, 1),
  swell(Group.lens, 'Swell', 0, 80),
  blur(Group.lens, 'Blur', 0, 40),
  blurAhead(Group.lens, 'Blur ahead', 1, 300),
  blurBehind(Group.lens, 'Blur behind', 1, 500),
  lead(Group.lens, 'Lead', 1, 300),
  tail(Group.lens, 'Tail', 1, 550),
  strength(Group.lens, 'Colour strength', 0, 1),
  lineCount(Group.lens, 'Crest lines', 1, 5),
  verticalFade(Group.edges, 'Top and bottom fade', 0, .5),
  rimWidth(Group.edges, 'Rim width', 0, 60),
  rimUnevenness(Group.edges, 'Unevenness', 0, 2),
  rimStrength(Group.edges, 'Rim strength', 0, 1),
  rimSoftness(Group.edges, 'Softness', 1, 600),
  rimPulse(Group.edges, 'Pulse', 0, 1),
  linger(Group.edges, 'Linger', -1, 2),
  rimFade(Group.edges, 'Rim fade', 0.01, 6),
  rimX1(Group.edges, 'Rim X1', 0, 1),
  rimY1(Group.edges, 'Rim Y1', 0, 1),
  rimX2(Group.edges, 'Rim X2', 0, 1),
  rimY2(Group.edges, 'Rim Y2', 0, 1),
  hairlineWidth(Group.edges, 'Hairline width', 0, 6),
  hairlineOpacity(Group.edges, 'Hairline opacity', 0, 1),
  hairlineWhite(Group.edges, 'Hairline tint', 0, 1),
  hairlineLinger(Group.edges, 'Hairline linger', 0, 3),
  hairlineFade(Group.edges, 'Hairline fade', 0.01, 6),
  particleCount(Group.sparks, 'Particles', 0, 240),
  particleSize(Group.sparks, 'Particle size', 0, 8),
  particleReach(Group.sparks, 'Reach', 0, 400),
  particleFlight(Group.sparks, 'Flight', 0, 120),
  particleGap(Group.sparks, 'Gap', 0, 100),
  particleLife(Group.sparks, 'Life', 0, 6),
  particleSpread(Group.sparks, 'Spread', 0, 1),
  pixelSize(Group.sparks, 'Pixel size', 0.3, 4),
  pixelGlow(Group.sparks, 'Pixel glow', 0, 1),
  pixelDust(Group.sparks, 'Pixel dust', 0, 4);

  const Knob(this.group, this.label, this.min, this.max);
  final Group group;
  final String label;
  final double min, max;
  bool get integer => this == particleCount || this == lineCount;

  double read(WaveStyle s) => switch (this) {
    speed => s.speed,
    anticipation => s.anticipation,
    travel => s.travel,
    launchGap => s.launchGap,
    returnSpeed => s.returnSpeed,
    easeX1 => s.easeX1,
    easeY1 => s.easeY1,
    easeX2 => s.easeX2,
    easeY2 => s.easeY2,
    orientation => s.orientation,
    pull => s.pull,
    inhale => s.inhale,
    gatherGlow => s.gatherGlow,
    gatherDots => s.gatherDots,
    pressureResponse => s.pressureResponse,
    pressureTiming => s.pressureTiming,
    pressureDepth => s.pressureDepth,
    pressureStrength => s.pressureStrength,
    amplitude => s.amplitude,
    lensWidth => s.lensWidth,
    aberration => s.aberration,
    swell => s.swell,
    blur => s.blur,
    blurAhead => s.blurAhead,
    blurBehind => s.blurBehind,
    lead => s.lead,
    tail => s.tail,
    strength => s.strength,
    lineCount => s.lineCount.toDouble(),
    verticalFade => s.verticalFade,
    rimWidth => s.rimWidth,
    rimUnevenness => s.rimUnevenness,
    rimStrength => s.rimStrength,
    rimSoftness => s.rimSoftness,
    rimPulse => s.rimPulse,
    linger => s.linger,
    rimFade => s.rimFade,
    rimX1 => s.rimX1,
    rimY1 => s.rimY1,
    rimX2 => s.rimX2,
    rimY2 => s.rimY2,
    hairlineWidth => s.hairlineWidth,
    hairlineOpacity => s.hairlineOpacity,
    hairlineWhite => s.hairlineWhite,
    hairlineLinger => s.hairlineLinger,
    hairlineFade => s.hairlineFade,
    particleCount => s.particleCount.toDouble(),
    particleSize => s.particleSize,
    particleReach => s.particleReach,
    particleFlight => s.particleFlight,
    particleGap => s.particleGap,
    particleLife => s.particleLife,
    particleSpread => s.particleSpread,
    pixelSize => s.pixelSize,
    pixelGlow => s.pixelGlow,
    pixelDust => s.pixelDust,
  };
}

class Settings {
  Settings(this.preset) {
    use(preset.style);
  }

  final Preset preset;
  final values = <Knob, double>{};
  late WaveType type;
  late WaveLook look;
  late WavePalette palette;
  WaveAppearance appearance = WaveAppearance.dark;
  WaveMotion motion = WaveMotion.system;
  WaveLive live = WaveLive.changes;
  bool capture = true, prewarm = true, recapture = true, pressure = false;
  bool overlay = true, two = true;
  double? scale, resolution, force;
  double corner = 32;
  Rect? bounds;
  Offset? aim;

  // The editor, rotation and an on-screen keyboard can resize the stage.
  // Keep a customized control reachable without erasing its original values.
  Rect boundsIn(Size size) {
    final box = bounds;
    if (box == null) return launchRect(type, size);
    final w = box.width.clamp(0.0, size.width);
    final h = box.height.clamp(0.0, size.height);
    return Rect.fromLTWH(
      box.left.clamp(0.0, size.width - w),
      box.top.clamp(0.0, size.height - h),
      w,
      h,
    );
  }

  Offset? aimIn(Size size) {
    final point = aim;
    if (point == null) return null;
    return Offset(
      point.dx.clamp(0, size.width),
      point.dy.clamp(0, size.height),
    );
  }

  void use(WaveStyle s) {
    type = s.type;
    look = s.look;
    palette = s.palette;
    for (final knob in Knob.values) {
      values[knob] = knob.read(s);
    }
    bounds = null;
    aim = null;
  }

  WaveStyle get style => WaveStyle(
    type: type,
    palette: palette,
    look: look,
    speed: values[Knob.speed]!,
    anticipation: values[Knob.anticipation]!,
    travel: values[Knob.travel]!,
    launchGap: values[Knob.launchGap]!,
    returnSpeed: values[Knob.returnSpeed]!,
    easeX1: values[Knob.easeX1]!,
    easeY1: values[Knob.easeY1]!,
    easeX2: values[Knob.easeX2]!,
    easeY2: values[Knob.easeY2]!,
    orientation: values[Knob.orientation]!,
    pull: values[Knob.pull]!,
    inhale: values[Knob.inhale]!,
    gatherGlow: values[Knob.gatherGlow]!,
    gatherDots: values[Knob.gatherDots]!,
    pressureResponse: values[Knob.pressureResponse]!,
    pressureTiming: values[Knob.pressureTiming]!,
    pressureDepth: values[Knob.pressureDepth]!,
    pressureStrength: values[Knob.pressureStrength]!,
    amplitude: values[Knob.amplitude]!,
    lensWidth: values[Knob.lensWidth]!,
    aberration: values[Knob.aberration]!,
    swell: values[Knob.swell]!,
    blur: values[Knob.blur]!,
    blurAhead: values[Knob.blurAhead]!,
    blurBehind: values[Knob.blurBehind]!,
    lead: values[Knob.lead]!,
    tail: values[Knob.tail]!,
    strength: values[Knob.strength]!,
    lineCount: values[Knob.lineCount]!.round(),
    verticalFade: values[Knob.verticalFade]!,
    rimWidth: values[Knob.rimWidth]!,
    rimUnevenness: values[Knob.rimUnevenness]!,
    rimStrength: values[Knob.rimStrength]!,
    rimSoftness: values[Knob.rimSoftness]!,
    rimPulse: values[Knob.rimPulse]!,
    linger: values[Knob.linger]!,
    rimFade: values[Knob.rimFade]!,
    rimX1: values[Knob.rimX1]!,
    rimY1: values[Knob.rimY1]!,
    rimX2: values[Knob.rimX2]!,
    rimY2: values[Knob.rimY2]!,
    hairlineWidth: values[Knob.hairlineWidth]!,
    hairlineOpacity: values[Knob.hairlineOpacity]!,
    hairlineWhite: values[Knob.hairlineWhite]!,
    hairlineLinger: values[Knob.hairlineLinger]!,
    hairlineFade: values[Knob.hairlineFade]!,
    particleCount: values[Knob.particleCount]!.round(),
    particleSize: values[Knob.particleSize]!,
    particleReach: values[Knob.particleReach]!,
    particleFlight: values[Knob.particleFlight]!,
    particleGap: values[Knob.particleGap]!,
    particleLife: values[Knob.particleLife]!,
    particleSpread: values[Knob.particleSpread]!,
    pixelSize: values[Knob.pixelSize]!,
    pixelGlow: values[Knob.pixelGlow]!,
    pixelDust: values[Knob.pixelDust]!,
  );
}
