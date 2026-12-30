import 'dart:ui';

import 'colors.dart';

/// Shadows, shades and glass.
abstract final class Effects {
  /// The blur of glass over the live globe.
  static final glass = ImageFilter.blur(sigmaX: 18, sigmaY: 18);

  /// The slight blur of the live globe behind My cities and League.
  static final veil = ImageFilter.blur(sigmaX: 3, sigmaY: 3);

  /// The glow of a city's part of a score line.
  static MaskFilter glow(double sigma) =>
      MaskFilter.blur(BlurStyle.normal, sigma);

  /// The shadow a sheet casts up onto the globe: a wide soft layer and a
  /// close one. Each is (blur sigma, lift in points, colour).
  static const sheetShadow = [
    (24.0, 10.0, Color(0xa6000000)),
    (7.0, 2.0, Color(0x73000000)),
  ];

  /// How far above a sheet its shadow is painted.
  static const sheetShadowReach = 56.0;

  /// The shade behind the scores, and where each colour stops.
  static const scoreShade = [Ink.shadeTop, Ink.shadeMid, Ink.clear];
  static const scoreShadeStops = [0.0, 0.7, 1.0];
}
