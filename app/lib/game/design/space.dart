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

  /// Where a screen's first row starts, under the phone's own top inset.
  /// The boards are a phone with no Dynamic Island: 62 points to the header.
  static double top(double inset) => inset + (inset > 50 ? 3 : 15);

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

  /// The wave behind "You won.": how far it starts above the headline, its
  /// height down to the score, where its light starts in that box, and its
  /// lengths against the package's reference phone.
  static const waveAbove = 46.0;
  static const waveHeight = 212.0;
  static const waveFrom = Rect.fromLTWH(6, 48, 34, 114);
  static const waveScale = 0.75;

  /// The mascot on a first-run screen, large and small, and a city's toy
  /// beside it.
  static const mascot = 220.0;
  static const mascotSmall = 132.0;
  static const toy = 64.0;

  /// A rule's line: the column that its gauge stands in, and how high a
  /// gauge is at most and at least.
  static const gaugeColumn = 96.0;
  static const gauge = 100.0;
  static const gaugeSmall = 48.0;

  /// How much of the globe shows over the sheet of the rules, as a
  /// horizon. None on a screen that is shorter than [shortScreen].
  static const horizon = 44.0;
  static const shortScreen = 640.0;

  /// A city's toy in a tray of eight.
  static const trayToy = 40.0;
  static const tray = 60.0;

  /// The mascot when it plays an authored take: small enough that the
  /// take's reach (a stamp, a crown, a jump) stays on the screen. Smaller
  /// on a narrow phone.
  static double take(double screenWidth) => screenWidth < 360 ? 132 : 164;

  /// One of eight toys in a line across the screen.
  static const lineToy = 42.0;

  /// The tab bar above the phone's bottom inset: on an iPhone, and where
  /// the system's navigation bar is not clear (Android).
  static const tabs = 50.0;
  static const tabsAndroid = 56.0;

  /// A manager's picture in a row of a table.
  static const tablePicture = 24.0;

  /// A small button, as in "Back to the game".
  static const smallButton = 44.0;

  /// The button inside a banner.
  static const bannerButton = 36.0;

  /// The Cancel button beside the one action of a sheet.
  static const cancelButton = 116.0;

  /// The part of the screen that the globe's own low pose leaves clear.
  static const globeClear = 150.0;

  /// The shade behind the scores, and behind Back over an open city card.
  static const shadeTall = 122.0;
  static const shadeShort = 60.0;

  /// A row under the header: a round button and its room.
  static const underHeader = 52.0;

  /// The room that labels on the globe leave under the scores.
  static const labelsClear = 44.0;

  /// The room that the weather filter and its legend take above the
  /// handle of the rows.
  static const filterClear = 88.0;

  /// Where a measurement readout sits, under the scores.
  static const readoutTop = 180.0;

  /// A drag this long, or a flick this fast (points a second), is a swipe.
  static const swipe = 40.0;
  static const fling = 300.0;

  /// The frame of a whole step in the gallery.
  static const stepFrame = 320.0;

  /// The frame of a surface in the gallery.
  static const galleryFrame = 160.0;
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
