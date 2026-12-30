import 'dart:ui';

import 'package:distortion_waves/distortion_waves.dart';

const navy = Color(0xff18202f);
const teal = Color(0xff00ceb8);
const ice = Color(0xff7fe3f5);
const rain = Color(0xff5b9dff);
const coral = Color(0xffff8e6b);
const gold = Color(0xffffc53d);

const snowfall = WavePalette(
  colors: [teal, ice, rain, ice, teal, Color(0xff3be6d2)],
  ahead: ice,
  behind: teal,
);
const downpour = WavePalette(
  colors: [rain, Color(0xff3561d4), ice, rain, teal],
  ahead: ice,
  behind: rain,
);
const sunlight = WavePalette(
  colors: [gold, coral, Color(0xffff6754), coral, gold],
  ahead: gold,
  behind: coral,
);

/// The first three are the library defaults. The next three are our own.
enum Preset {
  original('Original', WaveStyle(), .19),
  ring('Ring', WaveStyle(type: WaveType.center), .119),
  side('Side', WaveStyle(type: WaveType.horizontal), .179),
  snow(
    'Snow',
    WaveStyle(
      type: WaveType.center,
      palette: snowfall,
      speed: 3.2,
      strength: .52,
      amplitude: 9,
      pull: 7,
      blur: 6,
      rimWidth: 9,
      rimStrength: .46,
      particleCount: 36,
      particleSize: 2.6,
    ),
    .122,
  ),
  rain(
    'Rain',
    WaveStyle(
      type: WaveType.horizontal,
      palette: downpour,
      look: WaveLook.dither,
      speed: 2.1,
      amplitude: 16,
      aberration: .22,
      blur: 7,
      rimWidth: 9,
      particleCount: 32,
      strength: .72,
    ),
    .183,
  ),
  temp(
    'Temp',
    WaveStyle(
      palette: sunlight,
      speed: 2.7,
      orientation: .7,
      amplitude: 14,
      strength: .68,
      swell: 12,
      blur: 8,
      aberration: .25,
      particleCount: 18,
      rimWidth: 11,
      lineCount: 3,
    ),
    .194,
  );

  const Preset(this.label, this.style, this.preview);
  final String label;
  final WaveStyle style;
  final double preview;
}

Rect launchRect(WaveType type, Size size) {
  final w = size.width;
  final h = size.height;
  return switch (type) {
    WaveType.vertical => Rect.fromLTWH(20, h - 72, w - 40, 52),
    WaveType.horizontal => Rect.fromLTWH(12, h / 2 - 62, 44, 124),
    WaveType.center => Rect.fromCircle(
      center: Offset(w / 2, h * .245),
      radius: 32,
    ),
  };
}
