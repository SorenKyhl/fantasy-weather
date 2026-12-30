import 'package:flutter/widgets.dart';

import '../model.dart';

/// Colour roles. A screen names a role, never a hex value. The values are
/// the computed styles of the Paper file's direction D.
abstract final class Ink {
  /// Space behind the globe.
  static const space = Color(0xff000000);

  /// A sheet that covers the globe.
  static const ground = Color(0xff18202f);

  /// The tab bar over a list, and ink on an accent fill.
  static const bar = Color(0xff0f1522);

  /// A card, a round button, a slate button.
  static const card = Color(0xff212b3c);

  /// An outline, and the tag of a city that sits out.
  static const line = Color(0xff36435a);

  /// A hairline between rows.
  static const rule = Color(0xff2a3548);
  static const text = Color(0xffffffff);

  /// Second in rank: the other team, a second line.
  static const soft = Color(0xffa5b1c6);

  /// Third in rank: a column label, the lower score.
  static const dim = Color(0xff74819a);

  /// The manager's own team, and the one action of a screen.
  static const accent = Color(0xff00ceb8);

  /// The accent as text on a dark ground.
  static const accentBright = Color(0xff3be6d2);

  /// A quiet fill behind accent text.
  static const accentWash = Color(0x2900ceb8);

  /// The fill of a picked row.
  static const accentPicked = Color(0x1f00ceb8);

  /// A deadline, a refusal, and the "any weather" place.
  static const notice = Color(0xffffc53d);

  /// A label on the globe.
  static const pill = Color(0xe60f1522);

  /// The weather switch on the globe.
  static const control = Color(0xf20f1522);

  /// Behind My cities and League, under the dim globe.
  static const deep = Color(0xff0b101a);

  /// Over the live globe behind My cities and League: the globe shows
  /// through at about a quarter.
  static const veil = Color(0xbd0b101a);

  /// My city's part of my score line, while it glows.
  static const accentGlow = Color(0xffb4fff5);

  /// A field that refused what was typed, and the line that says why.
  static const error = Color(0xffff5c7a);

  /// The well behind a picture, and a field.
  static const well = Color(0xff151c2b);

  /// A second button on the first-run screens.
  static const second = Color(0xff2a364a);

  /// The crown of a week's winner.
  static const crown = notice;

  /// The glass of the rows sheet and of the tab bar over the live globe.
  static const glassSheet = Color(0xb818202f);
  static const glassBar = Color(0xa60f1522);

  /// A card over the dim globe.
  static const panel = Color(0xd9212b3c);

  /// A card that pops over a screen.
  static const pop = Color(0xff2b3850);

  /// The other team's share of the score bar.
  static const away = Color(0xff5b6880);

  /// The handle of a sheet.
  static const grabber = Color(0x66ffffff);

  /// The top edge of a glass sheet.
  static const edge = Color(0x24ffffff);

  /// Dims a screen behind a card, and deeper behind a sheet.
  static const scrim = Color(0x73000000);
  static const scrimDeep = Color(0x99000000);

  /// The shade behind the scores, from the top of the screen down.
  static const shadeTop = Color(0xe6000000);
  static const shadeMid = Color(0xb3000000);
  static const clear = Color(0x00000000);

  /// Snow on a bar, and the cool end of the wave behind a win.
  static const ice = Color(0xff7fe3f5);

  /// The fill of a bar and a tag is its weather type.
  static Color metric(Metric metric) => switch (metric) {
    Metric.rain => const Color(0xff5b9dff),
    Metric.snow => ice,
    Metric.temperature => const Color(0xffff8e6b),
  };

  /// The colour of a place's tag.
  static Color slot(Slot slot) => switch (slot) {
    Slot.flex => notice,
    Slot.bench => line,
    _ => metric(slot.metric!),
  };
}
