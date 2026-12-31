import 'package:flutter/widgets.dart';

/// How a look builds depth: the one decision that makes the three
/// directions of the game-feel lab different.
enum FeelDepth {
  /// A: Toy box. A pressable part is a slab with a lip under it, and the
  /// slab travels down into the lip. A part that informs is a tray.
  slab,

  /// B: Night glass. Depth is light: a rim, a glow, and more glow under a
  /// finger. Nothing has a thickness.
  glow,

  /// C: Sticker. A dark outline and a hard shadow with no blur. A press
  /// moves the part onto its shadow.
  sticker,
}

/// How a look lays a screen out: what a city is on the screen, and what
/// the person acts on.
enum FeelLayout {
  /// A: the approved layouts. A city is a row with its toy in it.
  list,

  /// B: the play table. A city is always its toy, on a card or a stand,
  /// and the person acts on the toy itself.
  table,

  /// C: big colour. A screen is two or three blocks of colour, one giant
  /// number and one giant toy at a time.
  blocks,

  /// D: the store posters. A screen is a night sky with rays behind one
  /// hero, chunky lettering, and toys on round stands that glow.
  poster,
}

/// One look direction of the game-feel lab: every value that its parts
/// read. Look development only: no shipped screen reads this.
@immutable
class FeelLook {
  const FeelLook({
    required this.letter,
    required this.name,
    required this.rule,
    required this.depth,
    required this.layout,
    required this.ground,
    required this.plate,
    required this.plateLip,
    required this.well,
    required this.ink,
    required this.soft,
    required this.accent,
    required this.accentTop,
    required this.accentLip,
    required this.accentInk,
    required this.second,
    required this.secondLip,
    required this.reward,
    required this.rewardLip,
    required this.outline,
    required this.radius,
    required this.travel,
    required this.slant,
  });

  /// "A", "B", "C": how the decision page names it.
  final String letter;
  final String name;

  /// The look's whole system, in one sentence.
  final String rule;
  final FeelDepth depth;
  final FeelLayout layout;

  /// The sheet under a screen's words, a raised plate, its lip, and a well
  /// that is set into a plate.
  final Color ground, plate, plateLip, well;
  final Color ink, soft;

  /// The one action: its face, the light at the top of its face, its lip,
  /// and the ink on it.
  final Color accent, accentTop, accentLip, accentInk;

  /// The other action, and its lip.
  final Color second, secondLip;

  /// A reward: a count, a crown, a point that is scored.
  final Color reward, rewardLip;
  final Color outline;

  /// The corner of a button and of a plate.
  final double radius;

  /// How far a button travels under a finger, in points.
  final double travel;

  /// True where the headlines lean.
  final bool slant;

  static const toy = FeelLook(
    letter: 'A',
    name: 'Toy box',
    rule:
        'What you can press is a thick slab that goes down. What tells you '
        'something is a tray.',
    depth: FeelDepth.slab,
    layout: FeelLayout.list,
    ground: Color(0xff1b2436),
    plate: Color(0xff2a3650),
    plateLip: Color(0xff141b2a),
    well: Color(0xff121826),
    ink: Color(0xffffffff),
    soft: Color(0xffb4c0d6),
    accent: Color(0xff00ceb8),
    accentTop: Color(0xff5cf2e0),
    accentLip: Color(0xff008a7d),
    accentInk: Color(0xff06241f),
    second: Color(0xff3b4a69),
    secondLip: Color(0xff1e2740),
    reward: Color(0xffffc53d),
    rewardLip: Color(0xffb47a00),
    outline: Color(0x00000000),
    radius: 18,
    travel: 6,
    slant: true,
  );

  static const play = FeelLook(
    letter: 'B',
    name: 'Play table',
    rule:
        'A city is always its toy, on a card or a stand. You pick the toy '
        'up, you do not read a row.',
    depth: FeelDepth.slab,
    layout: FeelLayout.table,
    ground: Color(0xff1c2a52),
    plate: Color(0xff2c3c6e),
    plateLip: Color(0xff121a38),
    well: Color(0xff131c3c),
    ink: Color(0xffffffff),
    soft: Color(0xffbccaea),
    accent: Color(0xff00ceb8),
    accentTop: Color(0xff5cf2e0),
    accentLip: Color(0xff008a7d),
    accentInk: Color(0xff06241f),
    second: Color(0xff41538a),
    secondLip: Color(0xff222e58),
    reward: Color(0xffffc53d),
    rewardLip: Color(0xffb47a00),
    outline: Color(0x00000000),
    radius: 20,
    travel: 6,
    slant: true,
  );

  static const blocks = FeelLook(
    letter: 'C',
    name: 'Big colour',
    rule:
        'A screen is two or three blocks of colour, one giant number and '
        'one giant toy. Every part has a dark outline and a hard shadow.',
    depth: FeelDepth.sticker,
    layout: FeelLayout.blocks,
    ground: Color(0xff0b1020),
    plate: Color(0xffffffff),
    plateLip: Color(0xff0b1020),
    well: Color(0xff1a2340),
    ink: Color(0xffffffff),
    soft: Color(0xffc3cfe6),
    accent: Color(0xff19e0c9),
    accentTop: Color(0xff19e0c9),
    accentLip: Color(0xff0a8f82),
    accentInk: Color(0xff0b1020),
    second: Color(0xffffffff),
    secondLip: Color(0xff93a1c2),
    reward: Color(0xffffd23d),
    rewardLip: Color(0xffb9860a),
    outline: Color(0xff0b1020),
    radius: 16,
    travel: 5,
    slant: true,
  );

  static const poster = FeelLook(
    letter: 'D',
    name: 'Poster',
    rule:
        'A screen is a night sky with rays behind one hero. Headlines are '
        'chunky and in two colours, and what you own stands on a round '
        'stand that glows.',
    depth: FeelDepth.slab,
    layout: FeelLayout.poster,
    ground: Color(0xff17124f),
    plate: Color(0xff2e2680),
    plateLip: Color(0xff0f0b38),
    well: Color(0xff100c3c),
    ink: Color(0xffffffff),
    soft: Color(0xffc9c4ff),
    accent: Color(0xff19e0c9),
    accentTop: Color(0xff8dfff0),
    accentLip: Color(0xff067a70),
    accentInk: Color(0xff06241f),
    second: Color(0xff5a4bd8),
    secondLip: Color(0xff2a2188),
    reward: Color(0xffffc93d),
    rewardLip: Color(0xffb85c00),
    outline: Color(0x00000000),
    radius: 22,
    travel: 7,
    slant: false,
  );

  static const all = [toy, play, blocks, poster];

  /// The look that the big moments are built in.
  static const recommended = play;
}

/// The lab's type, in the app's two families. Sizes are the lab's own.
abstract final class FeelType {
  static TextStyle _nunito(double size, double weight, {bool slant = false}) =>
      TextStyle(
        fontFamily: 'Nunito',
        fontSize: size,
        height: 1.08,
        fontStyle: slant ? FontStyle.italic : FontStyle.normal,
        fontVariations: [FontVariation.weight(weight)],
        letterSpacing: size > 24 ? -0.02 * size : 0,
        decoration: TextDecoration.none,
        leadingDistribution: TextLeadingDistribution.even,
      );

  /// A headline of [size], in the look's stance.
  static TextStyle title(FeelLook look, double size) => _nunito(
    size,
    900,
    slant: look.slant,
  ).copyWith(color: look.ink, letterSpacing: look.slant ? null : 0.04 * size);

  static TextStyle button(FeelLook look) => _nunito(17, 900);
  static TextStyle body(FeelLook look) =>
      _nunito(15, 700).copyWith(color: look.soft, height: 1.3);
  static TextStyle name(FeelLook look) =>
      _nunito(16, 800).copyWith(color: look.ink);
  static TextStyle tag(FeelLook look) =>
      _nunito(10.5, 900).copyWith(letterSpacing: 0.6);
  static TextStyle small(FeelLook look) =>
      _nunito(12, 800).copyWith(color: look.soft);

  /// A score or a count, in Inter with digits of one width.
  static TextStyle number(FeelLook look, double size) => TextStyle(
    fontFamily: 'Inter',
    fontSize: size,
    height: 1.1,
    fontVariations: const [FontVariation.weight(900)],
    fontFeatures: const [FontFeature.tabularFigures()],
    letterSpacing: -0.03 * size,
    color: look.ink,
    decoration: TextDecoration.none,
  );
}

/// The weather colours of the game, as the lab's parts need them.
abstract final class FeelWeather {
  static const snow = Color(0xff7fe3f5);
  static const rain = Color(0xff5b9dff);
  static const temp = Color(0xffff8e6b);
  static const any = Color(0xffffc53d);

  static Color of(String tag) => switch (tag) {
    'SNOW' => snow,
    'RAIN' => rain,
    'TEMP' => temp,
    _ => any,
  };
}
