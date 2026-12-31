import 'package:flutter/widgets.dart';

import '../game/design/design.dart';
import 'feel_fx.dart';
import 'feel_look.dart';
import 'feel_moment.dart';
import 'feel_parts.dart';
import 'feel_screens.dart';

const _ink = Color(0xff07101c);

/// Direction B's city: a card whose whole face is the colour of the
/// city's best weather, with the toy standing on it, large. The person
/// picks the card up: [lifted] 0 to 1 raises it, turns it a little and
/// rings it in gold.
class _ToyCard extends StatelessWidget {
  const _ToyCard({
    required this.look,
    required this.city,
    required this.tag,
    required this.usual,
    this.lifted = 0,
    this.empty = false,
  });

  final FeelLook look;
  final String city, tag;
  final int usual;
  final double lifted;

  /// True while the toy is away: it flies to the team.
  final bool empty;

  static const height = 148.0;

  @override
  Widget build(BuildContext context) {
    final color = FeelWeather.of(tag);
    final dark = Color.lerp(color, const Color(0xff000000), 0.42)!;
    final radius = BorderRadius.circular(look.radius);
    return Transform.translate(
      offset: Offset(0, -10 * lifted),
      child: Transform.rotate(
        angle: -0.035 * lifted,
        child: Transform.scale(
          scale: 1 + 0.05 * lifted,
          child: SizedBox(
            height: height,
            child: DecoratedBox(
              // The lip, and the shadow that grows as the card comes up.
              decoration: BoxDecoration(
                color: dark,
                borderRadius: radius,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0x73000000),
                    blurRadius: 10 + 16 * lifted,
                    offset: Offset(0, 6 + 12 * lifted),
                  ),
                  if (lifted > 0)
                    BoxShadow(
                      color: look.reward.withValues(alpha: lifted),
                      spreadRadius: 3.5 * lifted,
                    ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color.lerp(color, const Color(0xffffffff), 0.35)!,
                        color,
                      ],
                    ),
                    border: const Border(
                      top: BorderSide(color: Color(0x8cffffff), width: 2),
                    ),
                  ),
                  child: Stack(
                    children: [
                      // The ground the toy stands on.
                      Positioned(
                        left: 14,
                        bottom: 40,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: dark.withValues(alpha: 0.45),
                            borderRadius: const BorderRadius.all(
                              Radius.elliptical(90, 22),
                            ),
                          ),
                          child: const SizedBox(width: 90, height: 22),
                        ),
                      ),
                      if (!empty)
                        Positioned(
                          left: 10,
                          bottom: 44,
                          child: CityToy(city, size: 98),
                        ),
                      Positioned(
                        right: 12,
                        top: 8,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '$usual',
                              style: FeelType.number(
                                look,
                                40,
                              ).copyWith(color: _ink),
                            ),
                            Text(
                              'A WEEK',
                              style: FeelType.tag(look).copyWith(color: _ink),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: dark,
                            borderRadius: BorderRadius.vertical(
                              bottom: Radius.circular(look.radius),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(10, 5, 10, 6),
                            child: Row(
                              children: [
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      city,
                                      style: FeelType.name(look),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  tag,
                                  style: FeelType.tag(look)
                                      .copyWith(color: color),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Direction B's "You have 8 cities": a display case of eight places, each
/// with the colour of its city's weather behind the toy.
class FeelCase extends StatelessWidget {
  const FeelCase({
    super.key,
    required this.look,
    required this.toy,
    this.open = false,
  });

  final FeelLook look;

  /// True where 3D toys stand in the case, under the interface: each
  /// place is then a window in the [FeelWindows] that the case is in,
  /// down to the front of its stand, with a rim in its weather's colour.
  final bool open;

  /// Wraps the toy at an index: a moment moves each toy by itself.
  final Widget Function(int index, Widget toy) toy;

  static const _tags = [
    'SNOW',
    'RAIN',
    'RAIN',
    'SNOW',
    'RAIN',
    'RAIN',
    'SNOW',
    'SNOW',
  ];

  @override
  Widget build(BuildContext context) => FeelPanel(
    look: look,
    padding: const EdgeInsets.all(8),
    child: Column(
      children: [
        for (var row = 0; row < 2; row++)
          Padding(
            padding: EdgeInsets.only(top: row == 0 ? 0 : 8),
            child: Row(
              children: [
                for (var i = row * 4; i < row * 4 + 4; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FeelPanel(
                        look: look,
                        well: true,
                        radius: 14,
                        tint: Color.alphaBlend(
                          FeelWeather.of(_tags[i]).withValues(alpha: 0.4),
                          look.well,
                        ),
                        padding: const EdgeInsets.fromLTRB(0, 10, 0, 6),
                        child: CustomPaint(
                          foregroundPainter: open
                              ? FeelWindowPainter(
                                  // From the place's top to the foot of
                                  // its toy: 66 * 0.13 over the stand's
                                  // lower edge.
                                  (box) => RRect.fromRectAndCorners(
                                    Rect.fromLTRB(
                                      3,
                                      -7,
                                      box.width - 3,
                                      box.height - 66 * 0.13,
                                    ),
                                    topLeft: const Radius.circular(11),
                                    topRight: const Radius.circular(11),
                                  ),
                                  rim: FeelWeather.of(_tags[i]),
                                )
                              : null,
                          child: Center(
                            child: FeelStand(
                              look: look,
                              size: 66,
                              lit: true,
                              child: toy(
                                i,
                                CityToy(FeelSample.mine[i], size: 62),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Direction B's scores: the two teams as two slabs that face each other,
/// with a rope between them. The knot of the rope stands at my share of
/// the points.
class FeelFaceOff extends StatelessWidget {
  const FeelFaceOff({
    super.key,
    required this.look,
    required this.mine,
    required this.theirs,
    this.bump = 0,
  });

  final FeelLook look;
  final double mine, theirs;

  /// 0 to 1: how much bigger my score is right now, as a point lands.
  final double bump;

  static const height = 168.0;

  @override
  Widget build(BuildContext context) {
    final lead = mine - theirs;
    final share = mine + theirs == 0 ? 0.5 : mine / (mine + theirs);
    Widget side(String name, double points, Color tint, {required bool me}) =>
        Expanded(
          child: FeelPanel(
            look: look,
            tint: tint,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Column(
              crossAxisAlignment: me
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.end,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    name,
                    style: FeelType.small(look)
                        .copyWith(color: me ? _ink : look.soft),
                  ),
                ),
                Transform.scale(
                  scale: me ? 1 + 0.2 * bump : 1,
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      points.toStringAsFixed(1),
                      style: FeelType.number(look, 46).copyWith(
                        color: me
                            ? Color.lerp(_ink, const Color(0xffffffff), bump)
                            : look.ink,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
    return SizedBox(
      height: height,
      child: Column(
        children: [
          Row(
            children: [
              side('You', mine, look.accent, me: true),
              const SizedBox(width: 10),
              side(FeelSample.them, theirs, look.second, me: false),
            ],
          ),
          const SizedBox(height: 8),
          // The rope: my share in teal, and the knot with the lead on it.
          LayoutBuilder(
            builder: (context, box) {
              const knot = 58.0;
              final at = (box.maxWidth - knot) * share.clamp(0.08, 0.92);
              return SizedBox(
                height: 34,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    FeelPanel(
                      look: look,
                      well: true,
                      radius: 9,
                      padding: const EdgeInsets.all(3),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: look.accent,
                            borderRadius: BorderRadius.circular(6),
                            border: Border(
                              top: BorderSide(color: look.accentTop, width: 2),
                            ),
                          ),
                          child: SizedBox(width: at + knot / 2, height: 12),
                        ),
                      ),
                    ),
                    Positioned(
                      left: at,
                      child: SizedBox(
                        width: knot,
                        child: Center(
                          child: FeelTag(
                            '${lead >= 0 ? '+' : '−'}'
                            '${lead.abs().toStringAsFixed(1)}',
                            look: look,
                            color: lead >= 0 ? look.reward : look.soft,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Direction B's place of the lineup: my toy and theirs face each other
/// across the colour of the place's weather.
class FeelMatch extends StatelessWidget {
  const FeelMatch({
    super.key,
    required this.look,
    required this.game,
    this.away = 0,
  });

  final FeelLook look;
  final (String, double, String, double, String) game;

  /// 0 to 1: my toy is away from its stand, on a stage.
  final double away;

  static const height = 62.0;

  @override
  Widget build(BuildContext context) {
    final (mine, my, tag, their, theirs) = game;
    final ahead = my >= their;
    Widget side(String city, double points, {required bool me}) => Expanded(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: me
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              city,
              style: FeelType.small(look)
                  .copyWith(color: me ? look.ink : look.soft),
            ),
          ),
          Text(
            points.toStringAsFixed(1),
            style: FeelType.number(look, 22).copyWith(
              color: me == ahead ? (me ? look.accentTop : look.ink) : look.soft,
            ),
          ),
        ],
      ),
    );
    return SizedBox(
      height: height,
      child: FeelPanel(
        look: look,
        well: true,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          children: [
            FeelStand(
              look: look,
              size: 50,
              lit: true,
              child: Opacity(opacity: 1 - away, child: CityToy(mine, size: 46)),
            ),
            const SizedBox(width: 6),
            side(mine, my, me: true),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: FeelTag(tag, look: look),
            ),
            side(theirs, their, me: false),
            const SizedBox(width: 6),
            FeelStand(look: look, size: 50, child: CityToy(theirs, size: 46)),
          ],
        ),
      ),
    );
  }
}

/// Direction B's cities left in the draft: toy cards, two side by side.
/// The picked card is up. A card whose toy went to a team stays, empty.
class FeelCardGrid extends StatelessWidget {
  const FeelCardGrid({
    super.key,
    required this.look,
    required this.rows,
    this.picked,
    this.taken,
    this.wake,
    this.quiet = false,
  });

  final FeelLook look;
  final List<(String, String, int)> rows;
  final int? picked;

  /// 0 to 1 for a card: its toy is away.
  final double Function(int index)? taken;

  /// 0 to 1 for a card: 0 while another team picks.
  final double Function(int index)? wake;

  /// True when the draft is done: the cards step back.
  final bool quiet;

  @override
  Widget build(BuildContext context) => Padding(
    // Room for the card that is up.
    padding: const EdgeInsets.fromLTRB(6, 12, 6, 0),
    child: LayoutBuilder(
      builder: (context, box) => Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final (i, (city, tag, usual)) in rows.indexed)
            switch (taken?.call(i) ?? 0) {
              final away => SizedBox(
                width: (box.maxWidth - 10) / 2,
                child: Opacity(
                  opacity:
                      (quiet ? 0.2 : 1) *
                      (0.45 + 0.55 * (wake?.call(i) ?? 1)) *
                      (1 - 0.6 * away),
                  child: _ToyCard(
                    look: look,
                    city: city,
                    tag: tag,
                    usual: usual,
                    lifted: i == picked ? 1 : 0,
                    empty: away > 0,
                  ),
                ),
              ),
            },
        ],
      ),
    ),
  );
}

void _nothing() {}

/// Direction B's first launch, and at its end the welcome board. The
/// mascot drops in behind three toy cards, one for each kind of weather,
/// that stand on the edge of the sheet.
Widget tableLaunch(MomentFrame f) {
  final look = f.look;
  const hit = 850.0;
  final globe = f.at(0, 900);
  final sheet = f.at(150, 500);
  // With the 3D mascot the fall is the model's own: its place is at rest.
  final fall = f.live ? 1.0 : Fx.ease(f.ms, 500, hit, Fx.fall);
  // The model's take starts in the air, on the screen. Its place comes
  // down from over the screen in the take's first frames: no model shows
  // up in one frame.
  final above = f.live ? 370 * (1 - f.line(500, 130)) : 0.0;
  final falling = f.ms > 500 && f.ms < hit;
  final (sx, sy) = Fx.squash(f.ms, hit, amount: 0.3, length: 520);
  final dip = Fx.ring(f.ms, hit, 380, waves: 2) * 8;
  Widget kind(int i, String city, String tag) {
    final color = FeelWeather.of(tag);
    final dark = Color.lerp(color, const Color(0xff000000), 0.42)!;
    final (x, y) = Fx.squash(f.ms, 1380.0 + 80 * i, amount: 0.18);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: f.pop(
          1300.0 + 80 * i,
          DecoratedBox(
            decoration: BoxDecoration(
              color: dark,
              borderRadius: BorderRadius.circular(18),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x73000000),
                  blurRadius: 10,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color.lerp(color, const Color(0xffffffff), 0.35)!,
                      color,
                    ],
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
                  child: Column(
                    children: [
                      Squash(x: x, y: y, child: CityToy(city, size: 84)),
                      Text(
                        tag,
                        style: FeelType.tag(look)
                            .copyWith(color: _ink, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  return Stack(
    fit: StackFit.expand,
    children: [
      if (!f.live)
        Opacity(
          opacity: globe,
          child: Transform.translate(
            offset: Offset(0, 70 * (1 - globe)),
            child: const FeelBackdrop(rise: 0.34),
          ),
        ),
      Column(
        children: [
          const Spacer(),
          Transform.translate(
            offset: Offset(0, -34 + dip - (1 - fall) * f.h * 0.75 - above),
            child: SizedBox(
              width: 320,
              height: 270,
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  Burst(
                    t: f.line(hit, 520),
                    kind: BurstKind.dust,
                    colors: const [Color(0xffffffff), Color(0xffb4c0d6)],
                    count: 22,
                    reach: 160,
                    origin: const Alignment(0, 0.6),
                  ),
                  if (f.live)
                    f.mascot(270)
                  else
                    Opacity(
                      opacity: f.ms < 500 ? 0 : 1,
                      child: Squash(
                        x: falling ? 0.92 : sx,
                        y: falling ? 1.1 : sy,
                        child: f.mascot(270),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Transform.translate(
            offset: Offset(0, dip + (1 - sheet) * 460),
            child: FeelPanel(
              look: look,
              sheet: true,
              padding: EdgeInsets.fromLTRB(22, 0, 22, f.inset.bottom + 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // The three cards stand on the sheet's edge, and above it.
                  SizedBox(
                    height: 56,
                    child: OverflowBox(
                      alignment: Alignment.bottomCenter,
                      maxHeight: 130,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          kind(0, 'Buffalo', 'SNOW'),
                          kind(1, 'Seattle', 'RAIN'),
                          kind(2, 'Phoenix', 'TEMP'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  for (final (i, line) in const [
                    'Draft cities.',
                    'Play the',
                    'weather.',
                  ].indexed)
                    f.rise(
                      1000.0 + 80 * i,
                      FeelTitle(
                        [line],
                        look: look,
                        size: 44,
                        color: i == 2 ? look.accentTop : look.ink,
                      ),
                    ),
                  const SizedBox(height: 8),
                  f.rise(
                    1260,
                    Text(
                      'Real snow, rain and temperature score points.',
                      style: FeelType.body(look),
                    ),
                  ),
                  const SizedBox(height: 16),
                  f.rise(
                    1560,
                    FeelButton(
                      'Start a league',
                      look: look,
                      height: 64,
                      onTap: _nothing,
                    ),
                  ),
                  const SizedBox(height: 12),
                  f.rise(
                    1640,
                    FeelButton(
                      'I have an invite code',
                      look: look,
                      rank: FeelRank.second,
                      height: 52,
                      onTap: _nothing,
                    ),
                  ),
                  const SizedBox(height: 12),
                  f.rise(
                    1720,
                    Center(
                      child: Text(
                        'Look around first',
                        style: FeelType.small(look)
                            .copyWith(color: look.accentTop),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ],
  );
}
