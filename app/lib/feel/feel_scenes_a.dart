import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../globe/cast.dart';
import '../game/design/design.dart';
import 'feel_fx.dart';
import 'feel_look.dart';
import 'feel_moment.dart';
import 'feel_parts.dart';
import 'feel_screens.dart';
import 'feel_table.dart';

void _nothing() {}

const _white = Color(0xffffffff);

/// A step of the way in: the beads of progress, the step's parts, and its
/// one action at the foot.
Widget feelStep(
  MomentFrame f, {
  required int step,
  required List<Widget> children,
  required Widget action,
  double beadPulse = 0,
}) => ColoredBox(
  color: f.look.ground,
  child: Padding(
    padding: EdgeInsets.fromLTRB(22, f.inset.top + 18, 22, f.inset.bottom + 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FeelBeads(look: f.look, done: step, of: 5, pulse: beadPulse),
        ),
        const SizedBox(height: 26),
        ...children,
        const Spacer(),
        action,
      ],
    ),
  ),
);

/// A cast still that lands at [hit]: it falls, squashes, and rings back.
Widget _lands(MomentFrame f, Widget child, double hit, {double amount = 0.28}) {
  final (x, y) = Fx.squash(f.ms, hit, amount: amount);
  return Squash(x: x, y: y, child: child);
}

// ---- 1. First launch --------------------------------------------------------

/// The globe comes up, the mascot drops in and lands on the sheet's edge
/// (the hit), the sheet takes the weight, and the words, the toys and the
/// buttons arrive in that order.
Widget sceneLaunch(MomentFrame f) {
  final look = f.look;
  if (look.layout == FeelLayout.table) return tableLaunch(f);
  const hit = 850.0;
  final globe = f.at(0, 900);
  final sheet = f.at(150, 500);
  final fall = Fx.ease(f.ms, 500, hit, Fx.fall);
  final falling = f.ms > 500 && f.ms < hit;
  final (sx, sy) = Fx.squash(f.ms, hit, amount: 0.3, length: 520);
  // The sheet takes the weight: down, and back.
  final dip = Fx.ring(f.ms, hit, 380, waves: 2) * 8;
  return Stack(
    fit: StackFit.expand,
    children: [
      Opacity(
        opacity: globe,
        child: Transform.translate(
          offset: Offset(0, 70 * (1 - globe)),
          child: const FeelBackdrop(rise: 0.4),
        ),
      ),
      Column(
        children: [
          SizedBox(height: f.inset.top + 36),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final (i, (city, tag)) in const [
                ('Buffalo', 'SNOW'),
                ('Seattle', 'RAIN'),
                ('Phoenix', 'TEMP'),
              ].indexed)
                f.pop(
                  1300.0 + 80 * i,
                  Column(
                    children: [
                      FeelStand(
                        look: look,
                        size: 76,
                        child: _lands(
                          f,
                          CityToy(city, size: 68),
                          1380.0 + 80 * i,
                          amount: 0.18,
                        ),
                      ),
                      const SizedBox(height: 6),
                      FeelTag(tag, look: look),
                    ],
                  ),
                ),
            ],
          ),
          const Spacer(),
          Transform.translate(
            offset: Offset(0, 22 + dip - (1 - fall) * f.h * 0.75),
            child: SizedBox(
              width: 300,
              height: 230,
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  Burst(
                    t: f.line(hit, 520),
                    kind: BurstKind.dust,
                    colors: const [_white, Color(0xffb4c0d6)],
                    count: 22,
                    reach: 150,
                    origin: const Alignment(0, 0.86),
                  ),
                  Opacity(
                    opacity: f.ms < 500 ? 0 : 1,
                    child: Squash(
                      // Long and thin in the fall, wide and low on the hit.
                      x: falling ? 0.92 : sx,
                      y: falling ? 1.1 : sy,
                      child: const CastArt(CastModel.mascot, size: 230),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Transform.translate(
            offset: Offset(0, dip + (1 - sheet) * 420),
            child: FeelPanel(
              look: look,
              sheet: true,
              padding: EdgeInsets.fromLTRB(22, 30, 22, f.inset.bottom + 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                        color: i == 2 ? look.accentTop : look.ink,
                      ),
                    ),
                  const SizedBox(height: 10),
                  f.rise(
                    1260,
                    Text(
                      'Real snow, rain and temperature score points.',
                      style: FeelType.body(look),
                    ),
                  ),
                  const SizedBox(height: 18),
                  f.rise(
                    1560,
                    FeelButton('Start a league', look: look, onTap: _nothing),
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

// ---- 2. Signing in ----------------------------------------------------------

/// The button goes down under the finger and waits. When the account is
/// in (the hit), the button turns gold, the mascot jumps, a bead of
/// progress lights, and the page leaves for the next one.
Widget sceneSignIn(MomentFrame f) {
  final look = f.look;
  const hit = 900.0;
  final signed = f.ms >= hit;
  final down = f.ms < 420 ? f.at(300, 70) : 1 - f.at(420, 220, Fx.overshoot);
  // Anticipation: the mascot crouches before the jump, then lands.
  final crouch = f.at(780, 120) * (1 - f.at(hit, 60));
  final up = math.sin(f.line(hit, 350) * math.pi);
  final (sx, sy) = Fx.squash(f.ms, 1250, amount: 0.2);
  final leave = f.at(1560, 300, Curves.easeIn);
  final next = f.at(1760, 360);
  return Stack(
    fit: StackFit.expand,
    children: [
      ColoredBox(color: look.ground),
      Opacity(
        opacity: 1 - leave,
        child: Transform.translate(
          offset: Offset(-50 * leave, 0),
          child: feelStep(
            f,
            step: signed ? 3 : 2,
            beadPulse: Fx.ring(f.ms, 1000, 400, waves: 2).abs(),
            action: Stack(
              alignment: Alignment.center,
              children: [
                FeelButton(
                  signed ? 'You’re in' : 'Continue with Google',
                  look: look,
                  rank: signed ? FeelRank.reward : FeelRank.first,
                  down: down,
                  onTap: _nothing,
                ),
                f.finger(240, 430),
              ],
            ),
            children: [
              SizedBox(
                height: 230,
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    Burst(
                      t: f.line(hit, 600),
                      kind: BurstKind.sparks,
                      colors: [look.reward, look.accentTop, _white],
                      count: 20,
                      reach: 150,
                      origin: const Alignment(0, 0.1),
                    ),
                    FeelStand(
                      look: look,
                      size: 170,
                      lit: signed,
                      child: Transform.translate(
                        offset: Offset(0, -54 * up),
                        child: Squash(
                          x: sx + 0.1 * crouch - 0.06 * up,
                          y: sy - 0.14 * crouch + 0.1 * up,
                          child: const CastArt(CastModel.mascot, size: 160),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              FeelTitle(
                const ['Sign in,', 'play with', 'friends.'],
                look: look,
                center: true,
              ),
              const SizedBox(height: 12),
              Text(
                'You only need an account to start or join a league.',
                textAlign: TextAlign.center,
                style: FeelType.body(look),
              ),
            ],
          ),
        ),
      ),
      if (next > 0)
        Opacity(
          opacity: next,
          child: Transform.translate(
            offset: Offset(60 * (1 - next), 0),
            child: _you(f, chosen: 0, big: const SizedBox()),
          ),
        ),
    ],
  );
}

// ---- 3. Choosing a character ------------------------------------------------

const _characters = [
  CastModel.snowmanAvatar,
  CastModel.penguinAvatar,
  CastModel.sunAvatar,
  CastModel.bearAvatar,
  CastModel.boltAvatar,
  CastModel.yetiAvatar,
];

/// The "Who’s playing?" step. [big] is drawn on the large stand.
Widget _you(
  MomentFrame f, {
  required int chosen,
  required Widget big,
  double Function(int index)? dip,
  Widget? over,
}) {
  final look = f.look;
  return feelStep(
    f,
    step: 3,
    action: FeelButton('Continue', look: look, onTap: _nothing),
    children: [
      FeelTitle(const ['Who’s', 'playing?'], look: look),
      const SizedBox(height: 8),
      Center(
        child: FeelStand(
          look: look,
          size: 150,
          lit: true,
          child: SizedBox(width: 140, height: 140, child: big),
        ),
      ),
      const SizedBox(height: 14),
      Stack(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final (i, model) in _characters.indexed)
                FeelStand(
                  look: look,
                  size: 48,
                  lit: i == chosen,
                  child: Squash(
                    x: 1 + 0.2 * (dip?.call(i) ?? 0),
                    y: 1 - 0.25 * (dip?.call(i) ?? 0),
                    child: CastArt(model, size: 46),
                  ),
                ),
            ],
          ),
          ?over,
        ],
      ),
      const SizedBox(height: 18),
      for (final (label, value) in const [
        ('NAME', 'Sam'),
        ('TEAM NAME', 'Squall Line'),
      ]) ...[
        Text(label, style: FeelType.tag(look).copyWith(color: look.soft)),
        const SizedBox(height: 6),
        FeelPanel(
          look: look,
          well: true,
          padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
          child: Text(value, style: FeelType.name(look)),
        ),
        const SizedBox(height: 12),
      ],
    ],
  );
}

/// The tapped character crouches, the one on the stand hops off, and the
/// new one drops onto the stand (the hit). Twice, so the film shows that
/// every choice answers the same way.
Widget sceneCharacter(MomentFrame f) {
  final look = f.look;
  // Each choice: the tap, and the landing 320 ms later.
  const taps = [300.0, 1300.0];
  final chosen = f.ms < 620 ? 0 : (f.ms < 1620 ? 1 : 2);
  Widget big(int k) {
    final model = _characters[k];
    // When this character comes, and when it goes.
    final come = k == 0 ? -1000.0 : taps[k - 1] + 80;
    final go = k == 2 ? 100000.0 : taps[k] + 80;
    if (f.ms < come || f.ms > go + 160) return const SizedBox();
    final out = f.at(go, 160, Curves.easeIn);
    final fall = Fx.ease(f.ms, come, come + 240, Fx.fall);
    final (sx, sy) = Fx.squash(f.ms, come + 240, amount: 0.3);
    return Opacity(
      opacity: (1 - out) * math.min(1, (f.ms - come) / 60),
      child: Transform.translate(
        offset: Offset(-70 * out, -120 * (1 - fall) - 30 * math.sin(out * 3)),
        child: Squash(
          x: sx * (1 - 0.3 * out),
          y: sy * (1 - 0.3 * out),
          child: CastArt(model, size: 140),
        ),
      ),
    );
  }

  return Stack(
    fit: StackFit.expand,
    children: [
      _you(
        f,
        chosen: chosen,
        dip: (i) => switch (i) {
          1 => f.at(taps[0], 80) * (1 - f.at(taps[0] + 80, 200)),
          2 => f.at(taps[1], 80) * (1 - f.at(taps[1] + 80, 200)),
          _ => 0,
        },
        big: Stack(
          alignment: Alignment.bottomCenter,
          clipBehavior: Clip.none,
          children: [
            for (final hit in const [620.0, 1620.0])
              Positioned.fill(
                child: OverflowBox(
                  maxWidth: 320,
                  maxHeight: 200,
                  alignment: const Alignment(0, 2.2),
                  child: ShockRing(
                    t: f.line(hit, 420),
                    color: look.accentTop,
                    radius: 130,
                    flat: 0.32,
                  ),
                ),
              ),
            big(0),
            big(1),
            big(2),
          ],
        ),
        over: Positioned.fill(
          child: Align(
            alignment: Alignment(f.ms < 1000 ? -0.6 : -0.2, 0.2),
            child: f.ms < 1000 ? f.finger(240, 420) : f.finger(1240, 1420),
          ),
        ),
      ),
    ],
  );
}

// ---- 4. Creating a league ---------------------------------------------------

const _leagueName = 'Porch Forecasters';
const _code = 'K7M2QX';

/// The lobby's head and its invite code: the league's name, and the code
/// as six keys in a tray.
Widget _codePanel(MomentFrame f, double Function(int index) key) {
  final look = f.look;
  return FeelPanel(
    look: look,
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'INVITE CODE',
          style: FeelType.tag(look).copyWith(color: look.soft),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final (i, letter) in _code.split('').indexed)
              FeelPanel(
                look: look,
                well: true,
                radius: 12,
                padding: EdgeInsets.zero,
                child: SizedBox(
                  width: 46,
                  height: 56,
                  child: Center(
                    child: Opacity(
                      opacity: math.min(1, key(i) * 4),
                      child: Transform.translate(
                        offset: Offset(0, -16 * (1 - key(i))),
                        child: Text(
                          letter,
                          style: FeelType.number(
                            look,
                            28,
                          ).copyWith(color: look.reward),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

/// The form goes back, the league's name comes down like a stamp (the
/// hit), and the invite code clicks in key by key.
Widget sceneLeague(MomentFrame f) {
  final look = f.look;
  const hit = 560.0;
  final down = f.ms < 270 ? f.at(150, 70) : 1 - f.at(270, 220, Fx.overshoot);
  final away = f.at(330, 200, Curves.easeIn);
  final stamp = Fx.ease(f.ms, 380, hit, Fx.fall);
  final settle = Fx.ring(f.ms, hit, 360, waves: 2);
  return Stack(
    fit: StackFit.expand,
    children: [
      ColoredBox(color: look.ground),
      if (away < 1)
        Opacity(
          opacity: 1 - away,
          child: Transform.scale(
            scale: 1 - 0.06 * away,
            child: feelStep(
              f,
              step: 4,
              action: Stack(
                alignment: Alignment.center,
                children: [
                  FeelButton(
                    'Create league',
                    look: look,
                    down: down,
                    onTap: _nothing,
                  ),
                  f.finger(90, 280),
                ],
              ),
              children: [
                FeelTitle(const ['Name', 'your', 'league.'], look: look),
                const SizedBox(height: 20),
                Text(
                  'LEAGUE NAME',
                  style: FeelType.tag(look).copyWith(color: look.soft),
                ),
                const SizedBox(height: 6),
                FeelPanel(
                  look: look,
                  well: true,
                  padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
                  child: Text(_leagueName, style: FeelType.name(look)),
                ),
              ],
            ),
          ),
        ),
      if (f.ms >= 380)
        Padding(
          padding: EdgeInsets.fromLTRB(
            22,
            f.inset.top + 18,
            22,
            f.inset.bottom + 12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: FeelBeads(
                  look: look,
                  done: 5,
                  of: 5,
                  pulse: Fx.ring(f.ms, 620, 400, waves: 2).abs(),
                ),
              ),
              const SizedBox(height: 40),
              SizedBox(
                height: 150,
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    Burst(
                      t: f.line(hit, 600),
                      kind: BurstKind.sparks,
                      colors: [look.accentTop, _white, look.reward],
                      count: 26,
                      reach: 190,
                    ),
                    Opacity(
                      opacity: f.at(380, 90),
                      child: Transform.rotate(
                        angle: -0.05,
                        child: Transform.scale(
                          // From far above the page, down onto it, and a
                          // small ring as it sits.
                          scale: 2.3 - 1.3 * stamp + 0.06 * settle,
                          child: FeelTitle(
                            const ['Porch', 'Forecasters'],
                            look: look,
                            size: 42,
                            center: true,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Center(
                child: f.pop(
                  720,
                  FeelTag('LEAGUE CREATED', look: look, color: look.reward),
                ),
              ),
              const SizedBox(height: 28),
              f.rise(
                820,
                _codePanel(f, (i) => f.at(1000.0 + 70 * i, 200, Fx.overshoot)),
              ),
              const Spacer(),
              f.rise(
                1700,
                FeelButton('Share the code', look: look, onTap: _nothing),
              ),
            ],
          ),
        ),
    ],
  );
}

// ---- 5. A friend joins ------------------------------------------------------

/// A seat dips, a friend's character pops up into it, and the count
/// climbs. When the last seat is taken (the hit), the start button lifts
/// and lights.
Widget sceneFriend(MomentFrame f) {
  final look = f.look;
  const arrivals = [600.0, 1500.0, 2400.0];
  const hit = 2540.0;
  const friends = [
    (CastModel.penguinAvatar, 'Dew Point'),
    (CastModel.bearAvatar, 'Heat Index'),
    (CastModel.sunAvatar, 'Cold Front'),
  ];
  final here = 1 + arrivals.where((at) => f.ms >= at).length;
  final full = f.ms >= hit;
  final open = 4 - here;
  Widget seat(int i) {
    if (i == 0) {
      return _seat(
        f,
        const CastArt(CastModel.snowmanAvatar, size: 60),
        'You',
        lit: true,
      );
    }
    final at = arrivals[i - 1];
    final (model, name) = friends[i - 1];
    final up = f.line(at, 320);
    // The seat dips before its guest comes: anticipation.
    final dip = f.at(at - 140, 140) * (1 - f.at(at, 200)) * 4;
    return Transform.translate(
      offset: Offset(0, dip),
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: OverflowBox(
              maxWidth: 130,
              maxHeight: 130,
              child: ShockRing(
                t: f.line(at, 420),
                color: look.accentTop,
                radius: 52,
              ),
            ),
          ),
          _seat(
            f,
            f.ms < at
                ? const SizedBox(width: 60, height: 60)
                : Opacity(
                    opacity: math.min(1, up * 5),
                    child: Transform.translate(
                      offset: Offset(0, 26 * (1 - Fx.overshoot.transform(up))),
                      child: _lands(
                        f,
                        CastArt(model, size: 60),
                        at + 220,
                        amount: 0.16,
                      ),
                    ),
                  ),
            f.ms < at ? 'Open' : name,
            lit: f.ms >= at,
          ),
        ],
      ),
    );
  }

  return ColoredBox(
    color: look.ground,
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        22,
        f.inset.top + 18,
        22,
        f.inset.bottom + 12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FeelTitle(const ['Porch', 'Forecasters'], look: look, size: 34),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(child: Text('Teams', style: FeelType.name(look))),
              Transform.scale(
                scale:
                    1 +
                    0.35 *
                        arrivals
                            .map((at) => Fx.ring(f.ms, at + 160, 300).abs())
                            .reduce(math.max),
                child: FeelTag(
                  '$here OF 4',
                  look: look,
                  color: full ? look.reward : look.second,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FeelPanel(
            look: look,
            well: true,
            padding: const EdgeInsets.fromLTRB(6, 16, 6, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [for (var i = 0; i < 4; i++) seat(i)],
            ),
          ),
          const SizedBox(height: 18),
          _codePanel(f, (_) => 1),
          const Spacer(),
          Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: OverflowBox(
                  maxHeight: 300,
                  child: Burst(
                    t: f.line(hit, 700),
                    kind: BurstKind.sparks,
                    colors: [look.accentTop, _white, look.reward],
                    count: 28,
                    reach: 210,
                  ),
                ),
              ),
              FeelButton(
                full
                    ? 'Start the draft'
                    : 'Waiting for $open more ${open == 1 ? 'team' : 'teams'}',
                look: look,
                // Off, it sits down in its lip. Ready, it lifts past its
                // rest place and settles.
                down: 1 - f.at(hit, 320, Fx.overshoot),
                onTap: full ? _nothing : null,
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

Widget _seat(MomentFrame f, Widget who, String name, {required bool lit}) =>
    Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FeelStand(look: f.look, size: 64, lit: lit, child: who),
        const SizedBox(height: 6),
        Text(
          name,
          style: FeelType.small(f.look)
              .copyWith(color: lit ? f.look.ink : f.look.soft),
        ),
      ],
    );

// ---- 6. Your turn -----------------------------------------------------------

/// The draft board, as the turn and the pick moments need it.
/// The middle of the place [index] in the draft's tray of [width], and
/// how far under the tray's top a toy's foot is.
double feelSocket(double width, int index) =>
    8 + 20.9 + index * (width - 16 - 41.8) / 7;
const feelSocketFoot = 46.0;

Widget feelDraftBoard(
  MomentFrame f, {
  required String title,
  required bool mine,
  required int picks,
  required List<(String, String, int)> rows,
  double Function(int row)? wake,
  double Function(int row)? shut,
  int? picked,
  Widget Function(int socket, Widget toy)? toy,
  double beadPulse = 0,
  double tagPulse = 0,
  bool gold = false,
  int? arriving,
  double window = 0,
  required Widget action,
}) {
  final look = f.look;
  final table = look.layout == FeelLayout.table;
  final tray = FeelPanel(
    look: look,
    well: true,
    tint: gold
        ? Color.alphaBlend(look.reward.withValues(alpha: 0.2), look.well)
        : null,
    padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
    child: Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < 8; i++)
              FeelStand(
                look: look,
                size: 38,
                lit: i < picks,
                child: i < picks || i == arriving
                    ? switch (CityToy(FeelSample.mine[i], size: 36)) {
                        final plain => toy == null ? plain : toy(i, plain),
                      }
                    : Text('${i + 1}', style: FeelType.small(look)),
              ),
          ],
        ),
        const SizedBox(height: 8),
        FeelBeads(look: look, done: picks, of: 8, pulse: beadPulse),
      ],
    ),
  );
  return ColoredBox(
    // With the 3D mascot the live globe is the ground.
    color: f.live ? const Color(0x00000000) : look.ground,
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        f.inset.top + 14,
        16,
        f.inset.bottom + 10,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 38,
            child: Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: FeelTitle(
                      [title],
                      look: look,
                      size: 32,
                      gold: gold,
                      color: mine ? null : look.soft,
                    ),
                  ),
                ),
                Transform.scale(
                  scale: 1 + 0.35 * tagPulse,
                  child: FeelTag(
                    picks >= 8 ? '8 OF 8' : 'PICK ${picks + 1} OF 8',
                    look: look,
                    color: look.reward,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // The 3D toy of the place that [arriving] names stands under the
          // tray: the tray has a window there, open at its top, down to
          // the stand's front.
          if (arriving != null && window > 0)
            FeelWindows(
              child: CustomPaint(
                foregroundPainter: FeelWindowPainter(
                  (box) => RRect.fromRectAndCorners(
                    Rect.fromCenter(
                      center: Offset(
                        feelSocket(box.width, arriving),
                        feelSocketFoot / 2 - 4,
                      ),
                      width: 54,
                      height: feelSocketFoot + 8,
                    ),
                    bottomLeft: const Radius.circular(8),
                    bottomRight: const Radius.circular(8),
                  ),
                  open: window,
                  sill: look.accentTop,
                ),
                child: tray,
              ),
            )
          else
            tray,
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Cities left', style: FeelType.name(look)),
              if (!table)
                Text(
                  'USUALLY, A WEEK',
                  style: FeelType.tag(look).copyWith(color: look.soft),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.topCenter,
                maxHeight: double.infinity,
                child: table
                    ? FeelCardGrid(
                        look: look,
                        rows: rows,
                        picked: picked,
                        taken: shut,
                        wake: wake,
                        quiet: gold,
                      )
                    : Column(
                        children: [
                          for (final (i, (city, tag, usual)) in rows.indexed)
                            ClipRect(
                              child: Align(
                                heightFactor: 1 - (shut?.call(i) ?? 0),
                                child: Opacity(
                                  opacity:
                                      (0.4 + 0.6 * (wake?.call(i) ?? 1)) *
                                      (1 - (shut?.call(i) ?? 0)),
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: FeelCityRow(
                                      look: look,
                                      city: city,
                                      tag: tag,
                                      usual: usual,
                                      picked: i == picked,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          action,
        ],
      ),
    ),
  );
}

/// The board waits, dim, on another team. It draws back for a moment
/// (anticipation), a gold banner slams in from the left (the hit), the
/// rows wake one by one, and the pick button lifts.
Widget sceneTurn(MomentFrame f) {
  final look = f.look;
  const hit = 720.0;
  final mine = f.ms >= 1700;
  final back = f.at(300, 200) * (1 - f.at(hit, 260));
  final fly = Fx.ease(f.ms, 500, hit, Fx.fall);
  final settle = Fx.ring(f.ms, hit, 380, waves: 2);
  final leave = f.at(1500, 300, Curves.easeInOut);
  return Stack(
    fit: StackFit.expand,
    children: [
      ColoredBox(color: look.ground),
      Transform.scale(
        scale: 1 - 0.03 * back,
        child: feelDraftBoard(
          f,
          title: mine ? 'Your turn' : 'Dew Point picks',
          mine: mine,
          picks: 3,
          rows: FeelSample.left,
          wake: (i) => f.at(820.0 + 45 * i, 260),
          action: FeelButton(
            'Pick a city',
            look: look,
            down: 1 - f.at(1150, 320, Fx.overshoot),
            onTap: f.ms >= 1150 ? _nothing : null,
          ),
        ),
      ),
      IgnorePointer(
        child: ColoredBox(
          color: Color.fromRGBO(
            0,
            0,
            0,
            0.35 * back + 0.3 * (1 - leave) * f.at(hit, 1),
          ),
        ),
      ),
      if (f.ms >= 500 && leave < 1)
        Align(
          alignment: Alignment(0, -0.12 - 0.72 * leave),
          child: Opacity(
            opacity: 1 - f.at(1650, 150),
            child: Transform.translate(
              offset: Offset(-f.w * (1 - fly) + 14 * settle, 0),
              child: Transform.rotate(
                angle: -0.07 * (1 - leave),
                child: Transform.scale(
                  scale: 1 - 0.45 * leave,
                  child: SizedBox(
                    width: f.w * 0.86,
                    height: 150,
                    child: Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: OverflowBox(
                            maxWidth: f.w * 1.6,
                            maxHeight: f.w * 1.6,
                            child: Rays(
                              turn: f.ms / 9000,
                              color: look.reward,
                              strength: f.at(hit, 200) * (1 - leave),
                            ),
                          ),
                        ),
                        Burst(
                          t: f.line(hit, 700),
                          kind: BurstKind.sparks,
                          colors: [look.reward, _white, look.accentTop],
                          count: 30,
                          reach: 230,
                        ),
                        FeelPanel(
                          look: look,
                          tint: look.reward,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 26,
                            vertical: 16,
                          ),
                          child: FeelTitle(
                            const ['Your turn'],
                            look: look,
                            size: 46,
                            color: const Color(0xff2a1c00),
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
    ],
  );
}
