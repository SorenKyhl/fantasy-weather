import 'package:flutter/widgets.dart';

import 'model.dart';

/// Direction D of the Paper file "Globe · in the game". Values are the
/// boards' computed styles.
abstract final class Ink {
  static const space = Color(0xff000000);
  static const ground = Color(0xff18202f);
  static const bar = Color(0xff0f1522);
  static const card = Color(0xff212b3c);
  static const line = Color(0xff36435a);
  static const text = Color(0xffffffff);
  static const soft = Color(0xffa5b1c6);
  static const dim = Color(0xff74819a);
  static const teal = Color(0xff00ceb8);
  static const mint = Color(0xff3be6d2);
  static const tealWash = Color(0x2900ceb8);
  static const pill = Color(0xe60f1522);
  static const control = Color(0xf20f1522);

  static Color metric(Metric metric) => switch (metric) {
    Metric.rain => const Color(0xff5b9dff),
    Metric.snow => const Color(0xff7fe3f5),
    Metric.temperature => const Color(0xffff8e6b),
  };
}

/// Nunito for names, labels, tabs and buttons.
TextStyle nunito(
  double size,
  double line, {
  int weight = 800,
  Color color = Ink.text,
  double? tracking,
}) => TextStyle(
  fontFamily: 'Nunito',
  fontSize: size,
  height: line / size,
  fontVariations: [FontVariation.weight(weight.toDouble())],
  letterSpacing: tracking == null ? null : tracking * size,
  color: color,
  decoration: TextDecoration.none,
  leadingDistribution: TextLeadingDistribution.even,
);

/// Inter for scores and measurements.
TextStyle inter(
  double size,
  double line, {
  int weight = 800,
  Color color = Ink.text,
  double? tracking,
}) => TextStyle(
  fontFamily: 'Inter',
  fontSize: size,
  height: line / size,
  fontVariations: [FontVariation.weight(weight.toDouble())],
  letterSpacing: tracking == null ? null : tracking * size,
  color: color,
  decoration: TextDecoration.none,
  leadingDistribution: TextLeadingDistribution.even,
);

String points(double? value) => value == null ? '—' : value.toStringAsFixed(1);

/// "2.67 in", "7.3 in", "36.7°F".
String amount(Metric metric, double? value) => value == null
    ? '—'
    : switch (metric) {
        Metric.rain => '${value.toStringAsFixed(2)} in',
        Metric.snow => '${value.toStringAsFixed(1)} in',
        Metric.temperature => '${value.toStringAsFixed(1)}°F',
      };
