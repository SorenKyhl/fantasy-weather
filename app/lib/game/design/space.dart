import 'package:flutter/widgets.dart';

/// The spacing scale, in points. Screens space their parts with these.
abstract final class Space {
  static const s2 = 2.0;
  static const s4 = 4.0;
  static const s6 = 6.0;
  static const s8 = 8.0;
  static const s10 = 10.0;
  static const s12 = 12.0;
  static const s14 = 14.0;
  static const s16 = 16.0;
  static const s20 = 20.0;
  static const s24 = 24.0;
  static const s36 = 36.0;

  /// The side margin of a screen and of a sheet.
  static const screen = 16.0;
  static const sheet = 20.0;

  /// The tab bar above the phone's own bottom inset, and the least inset.
  static const tabBar = 50.0;
  static const bottomLeast = 16.0;
}

/// Heights and widths that screens need by name.
abstract final class Sizes {
  /// The strip of picks in the draft.
  static const strip = 52.0;

  /// The room above the result, where Back can sit.
  static const resultTop = 56.0;

  /// A small button, as in "Back to the game".
  static const smallButton = 44.0;
}

/// A gap between two parts of a column or a row.
class Gap extends StatelessWidget {
  const Gap.h(this.size, {super.key}) : wide = false;
  const Gap.w(this.size, {super.key}) : wide = true;

  final double size;
  final bool wide;

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: wide ? size : null, height: wide ? null : size);
}
