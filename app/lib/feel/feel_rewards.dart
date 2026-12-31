import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

import '../game/design/design.dart';
import '../globe/cast.dart';
import 'feel_fx.dart';
import 'feel_look.dart';
import 'feel_moment.dart';
import 'feel_parts.dart';
import 'feel_screens.dart';

// The four reward moments: three levels of celebration, and the ticket.
// A badge is small, a week's trophy is the middle, the season is the top
// and stays rare. Each reward is a 3D clip in the app. Here its still
// stands in, and the scene moves it. The hit of each scene is at the
// clip's own contact time after the cue that starts the clip.

void _nothing() {}

const _white = Color(0xffffffff);
const _clear = Color(0x00000000);

Color _black(double alpha) => Color.fromRGBO(0, 0, 0, alpha.clamp(0, 1));

/// A box of [size] with its centre on [centre]: for an effect, or a part
/// of a known size.
Widget _box(Offset centre, Size size, Widget child) => Positioned.fromRect(
  rect: Rect.fromCenter(center: centre, width: size.width, height: size.height),
  child: child,
);

/// A part of any size with its middle on [centre].
Widget _mid(Offset centre, Widget child) => Positioned(
  left: centre.dx,
  top: centre.dy,
  child: FractionalTranslation(
    translation: const Offset(-0.5, -0.5),
    child: child,
  ),
);

/// One jump from the ground at [from]: thin on the way up, wide when it
/// is down again.
Widget _jump(
  MomentFrame f,
  double from,
  Widget child, {
  double high = 16,
  double length = 260,
}) {
  final air = math.sin(f.line(from, length) * math.pi);
  final (wide, tall) = Fx.squash(
    f.ms,
    from + length,
    amount: 0.18,
    length: 320,
  );
  return Transform.translate(
    offset: Offset(0, -high * air),
    child: Squash(x: wide - 0.07 * air, y: tall + 0.11 * air, child: child),
  );
}

/// The screen goes dark by [dark], but for a spot of light at [centre].
Widget _spot(MomentFrame f, Offset centre, double dark, {double wide = 0.9}) =>
    Positioned.fill(
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(
                centre.dx / f.w * 2 - 1,
                centre.dy / f.h * 2 - 1,
              ),
              radius: wide,
              colors: [_clear, _black(dark)],
              stops: const [0.3, 1],
            ),
          ),
        ),
      ),
    );

/// A pool of the reward's light on the ground at [centre].
Widget _pool(MomentFrame f, Offset centre, double strength, double wide) =>
    _box(
      centre,
      Size.square(wide),
      IgnorePointer(
        child: Transform.scale(
          scaleY: 0.4,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  f.look.reward.withValues(alpha: 0.6 * strength.clamp(0, 1)),
                  f.look.reward.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
      ),
    );

/// A stand with its oval top on [foot]. [bump] makes it a little bigger
/// for a beat.
Widget _stand(
  MomentFrame f,
  Offset foot,
  double size, {
  required bool lit,
  double bump = 0,
}) => Positioned(
  left: foot.dx - size * 0.55,
  top: foot.dy - size * 0.88,
  child: Transform.scale(
    scale: 1 + 0.06 * bump,
    alignment: const Alignment(0, 0.63),
    child: FeelStand(
      look: f.look,
      size: size,
      lit: lit,
      child: const SizedBox.shrink(),
    ),
  ),
);

/// The rays of a reward, round [centre].
Widget _rays(MomentFrame f, Offset centre, double strength, {double by = 1}) =>
    _box(
      centre,
      Size.square(f.w * 1.7),
      Rays(turn: f.ms / 11000, color: f.look.reward, strength: strength * by),
    );

/// A still of a reward of [size], with the foot of its square at [foot].
/// It is [up] over its place, [turn] is its spin as a width, and it takes
/// the squash of ([wide], [tall]).
Widget _reward(
  CastModel model,
  Offset foot,
  double size, {
  double up = 0,
  double turn = 1,
  double wide = 1,
  double tall = 1,
  double scale = 1,
  double show = 1,
}) => Positioned(
  left: foot.dx - size / 2,
  top: foot.dy - size,
  child: Opacity(
    opacity: show,
    child: Transform.translate(
      offset: Offset(0, -up),
      child: Squash(
        x: wide * turn * scale,
        y: tall * scale,
        child: CastArt(model, size: size),
      ),
    ),
  ),
);

Widget _button(MomentFrame f, double from, String text, {Widget? over}) =>
    Positioned(
      left: 22,
      right: 22,
      bottom: f.inset.bottom + 20,
      child: f.pop(
        from,
        Stack(
          alignment: Alignment.center,
          children: [
            FeelButton(
              text,
              look: f.look,
              rank: FeelRank.reward,
              onTap: _nothing,
            ),
            ?over,
          ],
        ),
      ),
    );

// ---- 13. A week's trophy (the middle level) ---------------------------------

/// The screen dims, the stand lights up on a drum of three, and the
/// trophy jumps out and lands on the stand (the hit): rays, a ring on the
/// ground, sparks. Then its plate, the headline and the button.
Widget sceneTrophy(MomentFrame f) {
  final look = f.look;
  const start = 640.0, hit = start + 480;
  const drum = [250.0, 400.0, 550.0];
  // The size at which the 3D clip stays on the screen (lane cast).
  final big = math.min(262.0, f.w * 0.77);
  final foot = Offset(f.w / 2, f.h * 0.585);
  final landed = f.ms >= hit;

  // The clip's stand-in: up out of the stand with two turns, and down.
  final way = f.line(start, hit - start);
  final rise = Fx.out.transform((way / 0.62).clamp(0, 1));
  final drop = Fx.fall.transform(((way - 0.62) / 0.38).clamp(0, 1));
  final spin = math.cos((1 - Fx.out.transform(way)) * math.pi * 4);
  final (wide, tall) = Fx.squash(f.ms, hit, amount: 0.26, length: 460);
  final beat = [for (final at in drum) Fx.ring(f.ms, at, 150, waves: 1).abs()]
      .reduce(math.max);
  final dark = 0.62 * f.at(0, 320) - 0.2 * f.at(hit, 400);
  final middle = foot - Offset(0, big * 0.45);

  return Stack(
    fit: StackFit.expand,
    children: [
      ColoredBox(color: look.ground),
      // What was won, small: the week's result.
      Positioned(
        left: 22,
        right: 22,
        top: f.inset.top + 16,
        child: Column(
          children: [
            Text('Week 4', style: FeelType.small(look)),
            const SizedBox(height: 4),
            FeelTitle(const ['You won'], look: look, size: 24, center: true),
            const SizedBox(height: 4),
            Text(
              '106.9 to 104.6',
              style: FeelType.number(look, 17).copyWith(color: look.soft),
            ),
          ],
        ),
      ),
      _spot(f, foot - const Offset(0, 70), dark, wide: 0.95 - 0.25 * dark),
      _rays(f, middle, f.at(hit, 260)),
      _pool(f, foot + const Offset(0, 14), f.at(200, 260) + 0.4 * beat, 420),
      _stand(f, foot, 236, lit: f.ms >= 200, bump: beat),
      _box(
        foot,
        const Size(520, 220),
        Stack(
          fit: StackFit.expand,
          children: [
            ShockRing(
              t: f.line(hit, 460),
              color: look.reward,
              radius: 250,
              flat: 0.3,
            ),
            Burst(
              t: f.line(hit, 520),
              kind: BurstKind.dust,
              colors: [_white, look.soft],
              count: 14,
              reach: 150,
            ),
          ],
        ),
      ),
      _reward(
        CastModel.weekTrophy,
        foot + Offset(0, big * 0.07),
        big,
        up: 130 * (rise - drop),
        turn: landed ? 1 : spin,
        wide: wide,
        tall: tall,
        scale: 0.3 + 0.7 * rise,
        show: f.ms < start ? 0 : f.at(start, 60),
      ),
      _box(
        middle,
        Size.square(f.w),
        Burst(
          t: f.line(hit, 640),
          kind: BurstKind.sparks,
          colors: [look.reward, _white, look.accentTop],
          count: 34,
          reach: 250,
        ),
      ),
      // Its plate, on the front of the stand.
      _mid(
        foot + const Offset(0, 58),
        f.pop(
          1500,
          Transform.rotate(
            angle: -0.04,
            child: Transform.scale(
              scale: 1.6,
              child: FeelTag('WEEK 4', look: look, color: look.reward),
            ),
          ),
        ),
      ),
      Positioned(
        left: 16,
        right: 16,
        top: foot.dy + 96,
        child: f.rise(
          1750,
          FeelTitle(
            const ['Week 4', 'is yours.'],
            look: look,
            size: 44,
            center: true,
            gold: true,
          ),
          by: 26,
        ),
      ),
      _button(f, 2300, 'See the week'),
    ],
  );
}

// ---- 14. Winning the season (the top level, rare) ---------------------------

/// The eight toys of the team jump one after the other while the screen
/// goes dark to one spot of light. The season trophy comes down into the
/// spot and lands (the hit): the toys are thrown up, confetti from both
/// sides, twice. Then the title, the team, the mascot and the button.
Widget sceneSeason(MomentFrame f) {
  final look = f.look;
  const start = 1250.0, hit = start + 850;
  // The size at which the 3D clip stays on the screen (lane cast).
  final big = math.min(256.0, f.w * 0.61);
  final foot = Offset(f.w / 2, f.h * 0.5);
  final landed = f.ms >= hit;
  final middle = foot - Offset(0, big * 0.45);

  // The clip's stand-in: the light opens first, then the trophy falls
  // through it with one turn.
  final fall = Fx.ease(f.ms, hit - 400, hit, Fx.fall);
  final spin = math.cos((1 - fall) * math.pi * 2);
  final (wide, tall) = Fx.squash(f.ms, hit, amount: 0.3, length: 560);
  final beam = f.at(start, 380) * (1 - f.at(hit, 500));
  final dark = 0.8 * f.line(0, start) - 0.42 * f.at(hit, 500);
  final sink = Fx.ring(f.ms, hit, 420, waves: 2) * 10;

  // The team: a row in front of the stand.
  const toy = 46.0;
  final row = foot.dy + 104;
  Widget city(int i) {
    final own = _jump(
      f,
      300.0 + 110 * i,
      CityToy(FeelSample.mine[i], size: toy),
      high: 22,
    );
    // The hit throws them up, the middle first, and they cheer after.
    final thrown = _jump(
      f,
      hit + 26 * (i - 3.5).abs(),
      own,
      high: 46 - 5 * (i - 3.5).abs(),
      length: 340,
    );
    // Under the light they wait low.
    final low = f.at(start + 200, 200) * (1 - f.at(hit - 60, 60));
    return _box(
      Offset(f.w / 2 + (i - 3.5) * 47, row),
      const Size.square(toy),
      Squash(
        x: 1 + 0.08 * low,
        y: 1 - 0.14 * low,
        child: _jump(f, 3450.0 + 55 * i, thrown, high: 18),
      ),
    );
  }

  final mascotIn = f.line(3100, 300);
  return Stack(
    fit: StackFit.expand,
    children: [
      ColoredBox(color: look.ground),
      _spot(f, foot - const Offset(0, 40), dark, wide: 1.0 - 0.5 * dark),
      // The light from above, before the trophy.
      Positioned(
        left: foot.dx - 130,
        width: 260,
        top: 0,
        height: foot.dy + 20,
        child: Opacity(
          opacity: beam,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  look.reward.withValues(alpha: 0),
                  look.reward.withValues(alpha: 0.3),
                  look.reward.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
      ),
      _rays(f, middle, f.at(hit, 260), by: 1.5),
      _pool(f, foot + const Offset(0, 16), beam + f.at(hit, 200), 520),
      _stand(f, foot + Offset(0, sink), 280, lit: f.ms >= start),
      _box(
        foot,
        const Size(700, 300),
        Stack(
          fit: StackFit.expand,
          children: [
            for (final late in const [0.0, 140.0])
              ShockRing(
                t: f.line(hit + late, 560),
                color: late == 0 ? _white : look.reward,
                radius: 330,
                flat: 0.3,
              ),
            Burst(
              t: f.line(hit, 640),
              kind: BurstKind.dust,
              colors: [_white, look.soft],
              count: 22,
              reach: 220,
            ),
          ],
        ),
      ),
      if (f.ms >= hit - 400)
        _reward(
          CastModel.seasonTrophy,
          foot + Offset(0, big * 0.055 + sink),
          big,
          up: (foot.dy + 60) * (1 - fall),
          turn: landed ? 1 : spin,
          wide: landed ? wide : 0.94,
          tall: landed ? tall : 1.08,
        ),
      _box(
        middle,
        Size.square(f.w),
        Burst(
          t: f.line(hit, 760),
          kind: BurstKind.sparks,
          colors: [look.reward, _white, look.accentTop],
          count: 52,
          reach: 300,
        ),
      ),
      for (var i = 0; i < 8; i++) city(i),
      // The mascot jumps in beside the trophy, and hops.
      if (f.ms >= 3100)
        Positioned(
          left: -6,
          top: foot.dy - 96,
          child: Transform.translate(
            offset: Offset(
              -170 * (1 - Fx.out.transform(mascotIn)),
              -70 * math.sin(mascotIn * math.pi),
            ),
            child: _jump(f, 3800, switch (Fx.squash(
              f.ms,
              3400,
              amount: 0.22,
              length: 340,
            )) {
              (final x, final y) => Squash(
                x: x,
                y: y,
                child: const CastArt(CastModel.mascot, size: 132),
              ),
            }, high: 40),
          ),
        ),
      Positioned(
        left: 12,
        right: 12,
        top: row + 34,
        child: Column(
          children: [
            Opacity(
              opacity: f.at(2500, 90),
              child: Transform.scale(
                scale:
                    1.5 -
                    0.5 * Fx.ease(f.ms, 2500, 2660, Fx.fall) +
                    0.06 * Fx.ring(f.ms, 2660, 400, waves: 2),
                child: FeelTitle(
                  const ['Season', 'champion.'],
                  look: look,
                  size: 46,
                  center: true,
                  gold: true,
                ),
              ),
            ),
            const SizedBox(height: 10),
            f.rise(2850, Text('Porch Forecasters', style: FeelType.name(look))),
            const SizedBox(height: 3),
            f.rise(2980, Text('9 wins, 2 losses', style: FeelType.small(look))),
          ],
        ),
      ),
      // Confetti from both sides at the hit, and again from higher up.
      for (final (at, high, seed) in const [(0.0, 0.25, 3), (400.0, -0.35, 5)])
        for (final side in const [-1.0, 1.0])
          Positioned.fill(
            child: Burst(
              t: f.line(hit + at, 2200),
              colors: [
                look.accentTop,
                look.reward,
                _white,
                FeelWeather.snow,
                FeelWeather.temp,
              ],
              count: 110,
              reach: 520,
              seed: seed + (side > 0 ? 0 : 8),
              origin: Alignment(side * 1.05, high),
            ),
          ),
      _button(f, 3950, 'See the season'),
    ],
  );
}

// ---- 15. Earning a badge (the small level) ----------------------------------

/// A badge, its name, what it was for, when its clip starts, and how long
/// after that the clip has its contact.
const _badges = [
  (
    model: CastModel.snowBadge,
    name: 'Snow day',
    line: 'A city of yours got 6 in of snow.',
    start: 150.0,
    hit: 375.0,
  ),
  (
    model: CastModel.upsetBadge,
    name: 'Upset',
    line: 'You beat the team in first place.',
    start: 1450.0,
    hit: 335.0,
  ),
  (
    model: CastModel.lineupBadge,
    name: 'Best lineup',
    line: 'Your 7 were your 7 best.',
    start: 2750.0,
    hit: 518.0,
  ),
];

/// How long a badge's plate stays, and how long the badge takes to the
/// shelf after that.
const _badgeStay = 960.0, _badgeHome = 300.0;

/// Three badges, one after the other, in the play of a week. Each is a
/// plate that drops from the top with its badge (a small hit), and then
/// the badge goes down to a shelf where the three collect.
Widget sceneBadges(MomentFrame f) {
  final look = f.look;
  const big = 86.0, small = 50.0;
  final top = f.inset.top + 10;
  final onPlate = Offset(16 + 12 + big / 2 - 4, top + 12 + 34);
  final shelf = Offset(f.w / 2, f.h - f.inset.bottom - 22 - 36);
  Offset slot(int i) => shelf + Offset((i - 1) * 66.0, 0);
  final shelfIn = f.at(_badges.first.start + 500, 320);

  Widget plate(int i) {
    final badge = _badges[i];
    final leave = badge.start + _badgeStay;
    if (f.ms < badge.start || f.ms > leave + 220) return const SizedBox();
    final drop = f.at(badge.start, 220, Fx.overshoot);
    final gone = f.at(leave, 220, Curves.easeIn);
    final dip = Fx.ring(f.ms, badge.start + badge.hit, 300, waves: 2) * 5;
    return Positioned(
      left: 16,
      right: 16,
      top: top,
      child: Opacity(
        opacity: math.min(1, drop * 3) * (1 - gone),
        child: Transform.translate(
          offset: Offset(0, -150 * (1 - drop) - 40 * gone + dip),
          child: FeelPanel(
            look: look,
            padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
            child: SizedBox(
              height: 68,
              child: Row(
                children: [
                  const SizedBox(width: big),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          badge.name,
                          maxLines: 1,
                          style: FeelType.name(look).copyWith(
                            color: look.depth == FeelDepth.sticker
                                ? look.outline
                                : look.ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          badge.line,
                          maxLines: 2,
                          style: FeelType.body(look).copyWith(
                            fontSize: 14,
                            color: look.depth == FeelDepth.sticker
                                ? look.well
                                : look.soft,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> badge(int i) {
    final it = _badges[i];
    final hit = it.start + it.hit;
    final leave = it.start + _badgeStay, home = leave + _badgeHome;
    if (f.ms < hit - 200) return const [];
    // The clip's stand-in: down onto the plate from near the eye.
    final slam = Fx.ease(f.ms, hit - 200, hit, Fx.fall);
    final go = Fx.ease(f.ms, leave, home, Fx.fall);
    final at = Offset.lerp(onPlate, slot(i), go)!;
    final size = lerpDouble(big, small, go)!;
    final (wide, tall) = Fx.squash(f.ms, home, amount: 0.3, length: 300);
    final ringing = 0.2 * Fx.ring(f.ms, hit, 380, waves: 2);
    return [
      _box(
        onPlate,
        const Size.square(220),
        Stack(
          fit: StackFit.expand,
          children: [
            ShockRing(t: f.line(hit, 340), color: look.reward, radius: 62),
            Burst(
              t: f.line(hit, 460),
              kind: BurstKind.sparks,
              colors: [look.reward, _white],
              count: 12,
              reach: 84,
              seed: 4 + i,
            ),
          ],
        ),
      ),
      _box(
        at - Offset(40 * math.sin(go * math.pi), 0),
        Size.square(size),
        Opacity(
          opacity: f.at(hit - 200, 70),
          child: Transform.rotate(
            angle: -0.6 * (1 - slam) + 0.5 * math.sin(go * math.pi),
            child: Transform.scale(
              scale: 2 - slam + ringing,
              child: Squash(
                x: wide,
                y: tall,
                child: CastArt(it.model, size: size),
              ),
            ),
          ),
        ),
      ),
    ];
  }

  return Stack(
    fit: StackFit.expand,
    children: [
      ColoredBox(color: look.ground),
      // The week's screen behind, as plain shapes. The play goes on.
      Positioned(
        left: 22,
        right: 22,
        top: f.inset.top + 22,
        child: Opacity(
          opacity: 0.4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FeelTitle(const ['This week'], look: look, size: 32),
              const SizedBox(height: 16),
              for (final tall in const [150.0, 64.0, 64.0, 64.0, 64.0]) ...[
                FeelPanel(
                  look: look,
                  well: true,
                  child: SizedBox(height: tall - 28),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      ),
      // The shelf, where the three collect.
      Positioned(
        left: shelf.dx - 112,
        width: 224,
        top: shelf.dy - 36,
        height: 72,
        child: Opacity(
          opacity: shelfIn,
          child: Transform.translate(
            offset: Offset(0, 30 * (1 - shelfIn)),
            child: FeelPanel(
              look: look,
              padding: EdgeInsets.zero,
              radius: 36,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < 3; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: FeelPanel(
                        look: look,
                        well: true,
                        radius: 25,
                        padding: EdgeInsets.zero,
                        child: const SizedBox.square(dimension: small),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      for (var i = 0; i < 3; i++) plate(i),
      for (var i = 0; i < 3; i++) ...badge(i),
      for (final (i, it) in _badges.indexed)
        _box(
          slot(i),
          const Size.square(120),
          ShockRing(
            t: f.line(it.start + _badgeStay + _badgeHome, 300),
            color: look.accentTop,
            radius: 44,
          ),
        ),
    ],
  );
}

// ---- 16. The invite ticket --------------------------------------------------

const _code = 'K7M2QX';

/// The ticket's text box, as shares of the ticket's square.
const _codeBox = Rect.fromLTWH(0.16, 0.42, 0.48, 0.16);

/// The league's name is at the top. The ticket flies in turning and lands
/// flat (the hit). The code prints into it, one key at a time. Then a
/// finger shares it: the ticket lifts and flies off to a friend, and a
/// small copy of the code stays.
Widget sceneTicket(MomentFrame f) {
  final look = f.look;
  const start = 300.0, hit = start + 450, print = start + 900;
  const down = 2700.0, up = 2850.0, off = 3100.0, gone = 3450.0;
  // The size at which the 3D clip stays on the screen (lane cast).
  final side = math.min(260.0, f.w * 0.62);
  final rest = Offset(f.w / 2, f.h * 0.43);

  // The clip's stand-in: in from the top right with one turn, flat at the
  // hit.
  final fly = Fx.ease(f.ms, start, hit, Fx.fall);
  final settle = Fx.ring(f.ms, hit, 380, waves: 2);
  final lift = f.at(up, 250);
  final away = Fx.ease(f.ms, off, gone, Curves.easeIn);
  final landed = f.ms >= hit;
  final centre =
      rest +
      Offset(f.w * 0.75, -f.h * 0.42) * (1 - fly) +
      Offset(0, -70 * math.sin(fly * math.pi)) +
      Offset((f.w + side) * away, -26 * lift - 150 * away);
  final press = f.ms < up ? f.at(down, 70) : 1 - f.at(up, 220, Fx.overshoot);
  final shadow = (landed ? 1.0 : 0.0) * (1 - away);

  final ticket = SizedBox.square(
    dimension: side,
    child: Stack(
      children: [
        CastArt(CastModel.inviteTicket, size: side),
        Positioned(
          left: _codeBox.left * side,
          top: _codeBox.top * side,
          width: _codeBox.width * side,
          height: _codeBox.height * side,
          child: Row(
            children: [
              for (final (i, key) in _code.split('').indexed)
                Expanded(
                  child: Center(
                    child: switch (f.line(print + 90.0 * i, 200)) {
                      final t => Opacity(
                        opacity: math.min(1, t * 5),
                        child: Transform.scale(
                          scale: 1.7 - 0.7 * Fx.overshoot.transform(t),
                          child: Text(
                            key,
                            style: FeelType.number(look, side * 0.066),
                          ),
                        ),
                      ),
                    },
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  return Stack(
    fit: StackFit.expand,
    children: [
      ColoredBox(color: look.ground),
      Positioned(
        left: 16,
        right: 16,
        top: f.inset.top + 30,
        child: FeelTitle(
          const ['Porch', 'Forecasters'],
          look: look,
          size: 38,
          center: true,
        ),
      ),
      // Where the ticket lies: its shadow, which gets longer as it lifts.
      if (shadow > 0)
        _box(
          rest + Offset(6 * lift + (f.w + side) * away * 0.9, 10 + 26 * lift),
          Size(side * 0.8, side * 0.36),
          // The fade is in the colour: a blurred shadow takes no opacity
          // layer on Android.
          DecoratedBox(
            decoration: BoxDecoration(
              color: look.depth == FeelDepth.sticker
                  ? look.well.withValues(alpha: shadow * (1 - 0.4 * lift))
                  : null,
              borderRadius: BorderRadius.circular(22),
              boxShadow: look.depth == FeelDepth.sticker
                  ? null
                  : [
                      BoxShadow(
                        color: _black(0.4 * shadow * (1 - 0.4 * lift)),
                        blurRadius: 30,
                      ),
                    ],
            ),
          ),
        ),
      _box(
        rest,
        Size(f.w, 360),
        Stack(
          fit: StackFit.expand,
          children: [
            ShockRing(
              t: f.line(hit, 420),
              color: look.accentTop,
              radius: 250,
              flat: 0.5,
            ),
            Burst(
              t: f.line(hit, 560),
              kind: BurstKind.sparks,
              colors: [look.accentTop, _white, look.reward],
              count: 26,
              reach: 240,
            ),
          ],
        ),
      ),
      // The copy that stays when the ticket is gone.
      _mid(
        rest,
        f.pop(
          gone - 120,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('INVITE CODE', style: FeelType.small(look)),
              const SizedBox(height: 16),
              Transform.scale(
                scale: 2.4,
                child: FeelTag(_code, look: look, color: look.reward),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
      if (f.ms >= start && away < 1)
        _box(
          centre,
          Size.square(side),
          Opacity(
            opacity: f.at(start, 60),
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..rotateZ(-2.6 * (1 - fly) - 0.03 - 0.1 * lift + 0.55 * away)
                ..scaleByDouble(
                  (1.8 - 0.8 * fly + 0.05 * settle + 0.1 * lift) *
                      (landed ? 1 : math.cos((1 - fly) * math.pi * 2)),
                  1.8 - 0.8 * fly - 0.05 * settle + 0.1 * lift,
                  1,
                  1,
                ),
              child: ticket,
            ),
          ),
        ),
      Positioned(
        left: 16,
        right: 16,
        top: rest.dy + side * 0.36,
        child: f.rise(
          1900,
          FeelTitle(
            const ['Hand it to a friend.'],
            look: look,
            size: 27,
            center: true,
            color: look.ink,
          ),
        ),
      ),
      Positioned(
        left: 22,
        right: 22,
        bottom: f.inset.bottom + 20,
        child: f.pop(
          2150,
          Stack(
            alignment: Alignment.center,
            children: [
              FeelButton(
                'Share the code',
                look: look,
                down: press,
                onTap: _nothing,
              ),
              f.finger(down - 60, up + 20),
            ],
          ),
        ),
      ),
    ],
  );
}
