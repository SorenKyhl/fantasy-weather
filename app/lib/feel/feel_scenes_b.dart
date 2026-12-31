import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

import '../globe/cast.dart';
import '../game/design/design.dart';
import 'feel_fx.dart';
import 'feel_look.dart';
import 'feel_moment.dart';
import 'feel_parts.dart';
import 'feel_scenes_a.dart';
import 'feel_screens.dart';
import 'feel_table.dart';

void _nothing() {}

const _white = Color(0xffffffff);

/// A part at a point of the screen, with its centre on the point.
Widget _at(Offset centre, Widget child) => Positioned(
  left: centre.dx,
  top: centre.dy,
  child: FractionalTranslation(
    translation: const Offset(-0.5, -0.5),
    child: child,
  ),
);

/// [child], which fills the screen, but for a round place of [radius]
/// at [centre]: a 3D model stands there, under the interface.
Widget _clearRound(MomentFrame f, Offset centre, double radius, Widget child) =>
    ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (box) => RadialGradient(
        center: Alignment(
          centre.dx / box.width * 2 - 1,
          centre.dy / box.height * 2 - 1,
        ),
        radius: radius / box.width,
        colors: const [Color(0x00000000), _white],
        stops: const [0.7, 1],
      ).createShader(box),
      child: child,
    );

/// A toy that hops once from [from]: up, thin and tall, and down again.
Widget _hop(MomentFrame f, double from, Widget child, {double high = 14}) {
  final up = math.sin(f.line(from, 240) * math.pi);
  final (x, y) = Fx.squash(f.ms, from + 240, amount: 0.16, length: 300);
  return Transform.translate(
    offset: Offset(0, -high * up),
    child: Squash(x: x - 0.06 * up, y: y + 0.1 * up, child: child),
  );
}

// ---- 7 and 8. Picking a city, and the last pick -----------------------------

/// The button goes down, the city's toy lifts out of its row and flies in
/// an arc to its place in the team, and lands with weight (the hit): a
/// squash, dust, a ring, and a bead of progress. On the [last] pick the
/// eight toys then jump in a wave and the draft ends (a second hit).
Widget scenePick(MomentFrame f, {required bool last}) {
  final look = f.look;
  const hit = 700.0, done = 1500.0;
  final socket = last ? 7 : 3;
  final city = FeelSample.mine[socket];
  // With the 3D mascot the board shows five cities: the model stands
  // where the last two cards are, and a card would hide it.
  final rows = last
      ? const [('Denver', 'SNOW', 3), ('Chicago', 'RAIN', 4)]
      : (f.live ? FeelSample.left.sublist(0, 5) : FeelSample.left);
  final landed = f.ms >= hit;
  final over = last && f.ms >= done;
  final theirs = !last && f.ms >= 1150;
  final down = f.ms < 330 ? f.at(200, 70) : 1 - f.at(330, 220, Fx.overshoot);

  // Where the toy leaves, and where it lands: the board's own measures.
  final table = look.layout == FeelLayout.table;
  final big = table ? 98.0 : 44.0;
  final top = f.inset.top + 64;
  final from = table ? Offset(81, top + 181) : Offset(46, top + 119 + 27);
  final to = Offset(44.9 + socket * (f.w - 89.8) / 7, top + 28);
  final lift = f.at(330, 90);
  final fly = Fx.ease(f.ms, 400, hit, Fx.fall);
  final arc = math.sin(fly * math.pi) * -70;
  // With the 3D toy the picture only leaves its card: it is gone when
  // the model comes down into the tray, through the tray's window.
  final slot = FeelMoment.citySlot(socket);
  final model = f.has(slot);
  final away = model ? f.at(430, 110) : 0.0;
  const tall = 56.0;

  return Stack(
    fit: StackFit.expand,
    children: [
      feelDraftBoard(
        f,
        title: over
            ? 'Draft done'
            : (theirs ? 'Heat Index picks' : 'Your turn'),
        mine: !theirs,
        gold: over,
        picks: landed ? socket + 1 : socket,
        rows: rows,
        picked: f.ms < 330 ? 0 : null,
        shut: (i) => over ? f.at(done, 300) : (i == 0 ? f.at(330, 200) : 0),
        wake: (i) => theirs ? 1 - f.at(1150, 300) : 1,
        beadPulse: Fx.ring(f.ms, 860, 360, waves: 2).abs(),
        tagPulse: Fx.ring(f.ms, 860, 360, waves: 2).abs(),
        arriving: model ? socket : null,
        window: model ? f.at(330, 150) : 0,
        toy: (i, toy) {
          // The 3D toy has its own landing and its own hop in the wave.
          if (model && i == socket) return f.spot(slot, tall);
          // The new toy takes the hit. On the last pick, all eight then
          // hop in a wave from the left.
          final own = i == socket
              ? switch (Fx.squash(f.ms, hit)) {
                  (final x, final y) => Squash(x: x, y: y, child: toy),
                }
              : toy;
          return last ? _hop(f, 900.0 + 60 * i, own) : own;
        },
        action: over
            ? f.pop(
                1900,
                FeelButton(
                  'See my team',
                  look: look,
                  rank: FeelRank.reward,
                  onTap: _nothing,
                ),
              )
            : Stack(
                alignment: Alignment.center,
                children: [
                  FeelButton(
                    theirs || landed ? 'Pick a city' : 'Pick $city',
                    look: look,
                    down: landed ? f.at(hit, 200) : down,
                    onTap: landed ? null : _nothing,
                  ),
                  f.finger(140, 340),
                ],
              ),
      ),
      // The landing: dust that rolls out low, and a ring on the ground.
      _at(
        to + const Offset(0, 16),
        SizedBox(
          width: 200,
          height: 80,
          child: Stack(
            children: [
              Burst(
                t: f.line(hit, 480),
                kind: BurstKind.dust,
                colors: const [_white, Color(0xffb4c0d6)],
                count: 16,
                reach: 70,
              ),
              ShockRing(
                t: f.line(hit, 380),
                color: look.accentTop,
                radius: 60,
                flat: 0.34,
              ),
            ],
          ),
        ),
      ),
      if (f.ms >= 330 && !landed && away < 1)
        _at(
          Offset(
            lerpDouble(from.dx, to.dx, fly)!,
            lerpDouble(from.dy, to.dy, fly)! + arc - 10 * lift,
          ),
          Transform.rotate(
            angle: 0.5 * math.sin(fly * math.pi),
            child: Transform.scale(
              scale: (1 + 0.25 * lift) * lerpDouble(1, 36 / big, fly)!,
              child: Opacity(
                opacity: 1 - away,
                child: CityToy(city, size: big),
              ),
            ),
          ),
        ),
      if (!last && look.layout != FeelLayout.blocks)
        // Variable reward: how big the mascot's cheer is depends on how
        // good the pick is. This city is a great one (cue pickGreat). A
        // good one gets a fist pump and no confetti (pickGood), a small
        // one a clap (pickSmall). The stand-in is the still, which hops.
        Positioned(
          right: 14,
          bottom: f.inset.bottom + 66,
          width: 150,
          height: 170,
          child: ClipRect(
            child: Stack(
              alignment: Alignment.bottomCenter,
              children: [
                if (f.live)
                  f.mascot(112)
                else
                  Transform.translate(
                    offset: Offset(
                      0,
                      130 *
                          (1 -
                              f.at(hit + 40, 240, Fx.overshoot) +
                              f.at(1300, 220)),
                    ),
                    child: _hop(f, hit + 300, f.mascot(112), high: 34),
                  ),
                Burst(
                  // The confetti of the cheer: with the 3D mascot, on
                  // the take's contact (the cue at 1000).
                  t: f.line(f.live ? 1000 : hit + 420, 900),
                  colors: [look.accentTop, look.reward, _white],
                  count: 26,
                  reach: 90,
                  origin: const Alignment(0, 0.1),
                ),
              ],
            ),
          ),
        ),
      if (last) ...[
        Positioned.fill(
          child: switch (Rays(
            turn: f.ms / 10000,
            color: look.reward,
            strength: 0.7 * f.at(done, 300),
          )) {
            // The rays are round the 3D mascot and the 3D toy, and not
            // over them.
            final rays when f.live && f.ms >= done => _clearRound(
              f,
              Offset(f.w / 2, f.h - f.inset.bottom - 190),
              170,
              model ? _clearRound(f, to - const Offset(0, 8), 46, rays) : rays,
            ),
            final rays => rays,
          },
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: f.inset.bottom + 70,
          child: Center(
            child: f.live
                ? f.mascot(240)
                : Transform.translate(
                    offset: Offset(
                      0,
                      320 * (1 - f.at(done, 420, Fx.overshoot)),
                    ),
                    child: _hop(f, 2000, f.mascot(240), high: 30),
                  ),
          ),
        ),
        Positioned.fill(
          child: Burst(
            t: f.line(done, 1600),
            colors: [look.accentTop, look.reward, _white, FeelWeather.rain],
            count: 110,
            reach: 380,
            origin: const Alignment(0, -0.55),
          ),
        ),
      ],
    ],
  );
}

// ---- 9. You have 8 cities ---------------------------------------------------

/// The sheet comes up, the mascot lands on its edge, and the eight toys
/// drop onto the shelf one by one while the count climbs. The eighth is
/// the hit: confetti, light behind the mascot, and a jump.
Widget sceneEight(MomentFrame f) {
  final look = f.look;
  const land = 800.0, hit = 1880.0;
  double drop(int i) => 1110.0 + 110 * i;
  final count = [for (var i = 0; i < 8; i++) drop(i)]
      .where((at) => f.ms >= at)
      .length;
  final sheet = f.at(0, 450);
  final fall = Fx.ease(f.ms, 520, land, Fx.fall);
  final falling = f.ms > 520 && f.ms < land;
  final (sx, sy) = Fx.squash(f.ms, land, amount: 0.3, length: 480);
  final dip = Fx.ring(f.ms, land, 360, waves: 2) * 8;
  // The count jumps a little at each toy, and most at the eighth.
  final tick = [for (var i = 0; i < 8; i++) Fx.ring(f.ms, drop(i), 200).abs()]
      .reduce(math.max);
  final rays = Align(
    alignment: const Alignment(0, -0.3),
    child: SizedBox.square(
      dimension: f.w * 1.5,
      child: OverflowBox(
        maxWidth: f.w * 1.5,
        child: Rays(
          turn: f.ms / 12000,
          color: look.reward,
          strength: f.at(hit, 300),
        ),
      ),
    ),
  );
  final panel = FeelPanel(
    look: look,
    sheet: true,
    padding: EdgeInsets.fromLTRB(20, 30, 20, f.inset.bottom + 12),
    child: _eightSheet(f, count, tick),
  );
  return Stack(
    fit: StackFit.expand,
    children: [
      // With the 3D models the live globe is behind, and the rays are
      // round the mascot.
      if (!f.live) const FeelBackdrop(rise: 0.36),
      if (!f.live) rays,
      Column(
        children: [
          if (f.live)
            // The rays end at the sheet: no ray lies in a window of the
            // case. They are round the 3D mascot, which stands on the edge
            // of the sheet and comes up with it. Its jump and its landing
            // are its own.
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.bottomCenter,
                  children: [
                    Positioned.fill(
                      child: ClipRect(
                        child: _clearRound(
                          f,
                          Offset(f.w / 2, box.maxHeight - 127),
                          165,
                          OverflowBox(
                            maxHeight: f.h,
                            alignment: Alignment.topCenter,
                            child: SizedBox(height: f.h, child: rays),
                          ),
                        ),
                      ),
                    ),
                    Transform.translate(
                      offset: Offset(0, dip + (1 - sheet) * 460),
                      child: f.mascot(250),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            const Spacer(),
            Transform.translate(
              offset: Offset(0, 22 + dip - (1 - fall) * f.h * 0.7),
              child: Opacity(
                opacity: f.ms < 520 ? 0 : 1,
                child: _hop(
                  f,
                  hit,
                  Squash(
                    x: falling ? 0.92 : sx,
                    y: falling ? 1.1 : sy,
                    child: const CastArt(CastModel.mascot, size: 250),
                  ),
                  high: 44,
                ),
              ),
            ),
          ],
          Transform.translate(
            offset: Offset(0, dip + (1 - sheet) * 460),
            // Each 3D toy shows through a window of the case.
            child: f.live ? FeelWindows(child: panel) : panel,
          ),
        ],
      ),
      Positioned.fill(
        child: Burst(
          t: f.line(hit, 1500),
          colors: [look.accentTop, look.reward, _white, FeelWeather.temp],
          count: 120,
          reach: 400,
          origin: const Alignment(0, -0.1),
        ),
      ),
    ],
  );
}

/// What the sheet of "You have 8 cities" holds: the count, the eight
/// toys, the line and the button.
Widget _eightSheet(MomentFrame f, int count, double tick) {
  final look = f.look;
  const hit = 1880.0;
  double drop(int i) => 1110.0 + 110 * i;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      f.rise(
        900,
        FeelTitle(
          const ['You have'],
          look: look,
          center: true,
          color: look.ink,
        ),
      ),
      Opacity(
        opacity: f.at(1050, 120),
        child: Transform.scale(
          scale: 1 + 0.16 * tick + 0.2 * Fx.ring(f.ms, hit, 420),
          child: FeelTitle(
            ['$count ${count == 1 ? 'city' : 'cities'}.'],
            look: look,
            center: true,
            gold: count == 8,
          ),
        ),
      ),
      const SizedBox(height: 14),
      switch ((int i, Widget toy) {
        final at = drop(i);
        final (x, y) = Fx.squash(f.ms, at, length: 340);
        return Opacity(
          opacity: f.ms < at - 170 ? 0 : 1,
          child: Transform.translate(
            offset: Offset(0, -90 * (1 - Fx.ease(f.ms, at - 170, at, Fx.fall))),
            child: Squash(x: x, y: y, child: toy),
          ),
        );
      }) {
        final drops =>
          look.layout == FeelLayout.table
              ? FeelCase(
                  look: look,
                  // A 3D toy stands in its window of the case:
                  // its drop, its hop and its idle are its own.
                  open: f.live,
                  toy: (i, toy) => f.has(FeelMoment.citySlot(i))
                      ? f.spot(FeelMoment.citySlot(i), 62)
                      : drops(i, toy),
                )
              : FeelShelf(look: look, cities: FeelSample.mine, toy: drops),
      },
      const SizedBox(height: 14),
      f.rise(
        2250,
        Text(
          'Choose the 7 that count by Mon 12 PM.',
          textAlign: TextAlign.center,
          style: FeelType.body(look),
        ),
      ),
      const SizedBox(height: 18),
      f.pop(2500, FeelButton('Choose my 7', look: look, onTap: _nothing)),
    ],
  );
}

// ---- 10. Choosing your 7 ----------------------------------------------------

/// A tap picks one city up, a tap on the bench trades the two: they fly
/// past each other and land together (the hit). The one that now sits out
/// slumps, and "Saved" pops in.
Widget sceneSeven(MomentFrame f) {
  final look = f.look;
  const first = 300.0, second = 700.0, hit = 1100.0;
  const out = 6;
  final swapped = f.ms >= hit;
  final held = f.at(first, 120) * (1 - f.at(second + 60, 100));
  final fly = Fx.ease(f.ms, second + 60, hit, Curves.easeInOut);
  final flying = f.ms > second + 60 && !swapped;
  // The lineup is two rows of four, and the bench is under it.
  final cell = (f.w - 44 - 20) / 4;
  final grid = Offset(22 + 10, f.inset.top + 150);
  Offset place(int i) =>
      grid + Offset(cell * (i % 4 + 0.5), 100.0 * (i ~/ 4) + 44);
  final bench = Offset(f.w / 2, grid.dy + 330);

  Widget cellOf(int i, String city, {bool sits = false}) {
    final mine = i == out;
    final (x, y) = Fx.squash(f.ms, hit, amount: 0.24);
    return SizedBox(
      width: cell,
      height: 100,
      child: Column(
        children: [
          FeelStand(
            look: look,
            size: 62,
            lit: !sits && (mine ? held > 0 || swapped : true),
            child: Opacity(
              opacity: (mine || sits) && flying ? 0 : 1,
              child: Squash(
                // Picked up: bigger and a little wobble. Landed on the
                // bench: low and leaning.
                x: (mine || sits ? x : 1) + (mine ? 0.12 * held : 0),
                y:
                    ((mine || sits ? y : 1) + (mine ? 0.12 * held : 0)) *
                    (sits && swapped ? 0.88 : 1),
                turn:
                    (mine ? 0.08 * held * math.sin(f.ms / 40) : 0) +
                    (sits && swapped ? 0.12 : 0),
                child: CityToy(city, size: 56),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(city, maxLines: 1, style: FeelType.small(look)),
        ],
      ),
    );
  }

  final cities = [...FeelSample.mine.take(7)];
  final benched = FeelSample.mine[swapped ? out : 7];
  if (swapped) cities[out] = FeelSample.mine[7];

  return Stack(
    fit: StackFit.expand,
    children: [
      ColoredBox(color: look.ground),
      Padding(
        padding: EdgeInsets.fromLTRB(22, f.inset.top + 18, 22, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: FeelTitle(const ['Next week'], look: look, size: 32),
                ),
                f.pop(1500, FeelTag('SAVED', look: look, color: look.reward)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Choose by Mon 12 PM',
              style: FeelType.small(look).copyWith(color: look.reward),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text('Counts next week', style: FeelType.name(look)),
                ),
                FeelTag('7 OF 8', look: look, color: look.accent),
              ],
            ),
            const SizedBox(height: 10),
            FeelPanel(
              look: look,
              well: true,
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 6),
              child: Column(
                children: [
                  for (var row = 0; row < 2; row++)
                    Row(
                      children: [
                        for (var i = row * 4; i < row * 4 + 4; i++)
                          i < 7 ? cellOf(i, cities[i]) : SizedBox(width: cell),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text('Sits out', style: FeelType.name(look)),
            const SizedBox(height: 10),
            FeelPanel(
              look: look,
              well: true,
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 6),
              child: Center(child: cellOf(-1, benched, sits: true)),
            ),
          ],
        ),
      ),
      if (flying)
        for (final (city, a, b, high) in [
          (FeelSample.mine[out], place(out), bench, -60.0),
          (FeelSample.mine[7], bench, place(out), 60.0),
        ])
          _at(
            Offset.lerp(a, b, fly)! +
                Offset(high * math.sin(fly * math.pi), -8),
            Transform.rotate(
              angle: high / 150 * math.sin(fly * math.pi),
              child: CityToy(city, size: 56),
            ),
          ),
      _at(
        place(out) + const Offset(0, 28),
        SizedBox(
          width: 180,
          height: 70,
          child: ShockRing(
            t: f.line(hit, 400),
            color: look.accentTop,
            radius: 70,
            flat: 0.34,
          ),
        ),
      ),
      _at(place(out), f.finger(first - 60, first + 120)),
      _at(bench, f.finger(second - 60, second + 120)),
    ],
  );
}

// ---- 11. The first point ----------------------------------------------------

/// The week's board with the scores that a moment gives it.
Widget _weekBoard(
  MomentFrame f, {
  required double mine,
  required double theirs,
  double bump = 0,
  double Function(int row)? points,
  double dim = 0,
  Widget? crown,
  Offset? spot,
}) {
  final look = f.look;
  final table = look.layout == FeelLayout.table;
  return Stack(
    fit: StackFit.expand,
    children: [
      // With the 3D mascot the live globe is behind the board.
      if (!f.live) const FeelBackdrop(rise: 0.4, scale: 1.7),
      Column(
        children: [
          SizedBox(height: f.inset.top + 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (table)
                  FeelFaceOff(
                    look: look,
                    mine: mine,
                    theirs: theirs,
                    bump: bump,
                  )
                else
                  FeelScore(look: look, mine: mine, theirs: theirs, bump: bump),
                ?crown,
              ],
            ),
          ),
          const Spacer(),
          FeelPanel(
            look: look,
            sheet: true,
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
            child: Column(
              children: [
                // With the 3D mascot the sheet has three places: the
                // mascot stands on its edge, over the globe.
                for (final (i, game)
                    in FeelSample.games.take(f.live ? 3 : 5).indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: switch (points == null
                        ? game
                        : (game.$1, points(i), game.$3, 0.0, game.$5)) {
                      final shown =>
                        table
                            ? FeelMatch(look: look, game: shown)
                            : FeelGameRow(look: look, game: shown),
                    },
                  ),
              ],
            ),
          ),
          FeelTabs(look: look, bottom: f.inset.bottom),
        ],
      ),
      if (dim > 0)
        IgnorePointer(
          child: switch (spot) {
            // No shade lies over a 3D model: the dark is round it.
            final spot? => DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(
                    spot.dx / f.w * 2 - 1,
                    spot.dy / f.h * 2 - 1,
                  ),
                  radius: 0.9,
                  colors: [
                    const Color(0x00000000),
                    Color.fromRGBO(0, 0, 0, dim),
                  ],
                  stops: const [0.34, 0.66],
                ),
              ),
            ),
            null => ColoredBox(color: Color.fromRGBO(0, 0, 0, dim)),
          },
        ),
    ],
  );
}

/// Snow falls in Buffalo: its row jumps, a gold chip with the points
/// leaves the row and flies to my score, and the score takes it (the
/// hit): it grows, counts up, and I take the lead. Then a smaller one
/// from Seattle, a tone higher.
Widget scenePoint(MomentFrame f) {
  final look = f.look;
  // When each chip leaves its row, lands, its row, and its points.
  const gains = [(500.0, 1000.0, 0, 1.5), (1500.0, 1950.0, 3, 0.4)];
  var mine = 0.0;
  for (final (_, lands, _, worth) in gains) {
    mine += worth * f.at(lands, 260);
  }
  final table = look.layout == FeelLayout.table;
  final pitch = table ? 70.0 : 52.0;
  final sheetTop = f.h - 83 - f.inset.bottom - (table ? 372 : 286);
  final score = table
      ? Offset(84, f.inset.top + 58)
      : Offset(60, f.inset.top + 62);
  return Stack(
    fit: StackFit.expand,
    children: [
      _weekBoard(
        f,
        mine: mine,
        theirs: 0.6,
        bump: gains
            .map((gain) => Fx.ring(f.ms, gain.$2, 420, waves: 2).abs())
            .reduce(math.max),
        points: (row) => gains
            .where((gain) => gain.$3 == row && f.ms >= gain.$1)
            .fold(0, (sum, gain) => sum + gain.$4),
      ),
      for (final (leaves, lands, row, worth) in gains) ...[
        if (f.ms >= leaves && f.ms < lands)
          switch (Fx.ease(f.ms, leaves + 120, lands, Curves.easeIn)) {
            final fly => _at(
              Offset.lerp(
                    Offset(150, sheetTop + 36.0 + pitch * row),
                    score,
                    fly,
                  )! +
                  Offset(70 * math.sin(fly * math.pi), 0),
              f.pop(
                leaves,
                Transform.scale(
                  scale: 1.5 - 0.5 * fly,
                  child: FeelTag(
                    '+${worth.toStringAsFixed(1)}',
                    look: look,
                    color: look.reward,
                  ),
                ),
                length: 160,
              ),
            ),
          },
        _at(
          Offset(60, sheetTop + 36.0 + pitch * row),
          SizedBox(
            width: 220,
            height: 160,
            child: Burst(
              t: f.line(leaves, 900),
              kind: BurstKind.snow,
              colors: [row == 0 ? FeelWeather.snow : FeelWeather.rain, _white],
              count: 26,
              reach: 90,
            ),
          ),
        ),
        _at(
          score,
          SizedBox(
            width: 220,
            height: 160,
            child: Stack(
              children: [
                Burst(
                  t: f.line(lands, 520),
                  kind: BurstKind.sparks,
                  colors: [look.reward, _white],
                  count: 16,
                  reach: 90,
                ),
                ShockRing(
                  t: f.line(lands, 380),
                  color: look.reward,
                  radius: 60,
                ),
              ],
            ),
          ),
        ),
      ],
    ],
  );
}

// ---- 12. Winning a week -----------------------------------------------------

/// The two scores race up to the finals, the screen goes quiet and dark
/// for a beat (anticipation), and "You won." comes down onto it (the
/// hit): the impact frame, the shake, confetti from both sides, a crown
/// that drops onto my score, and the mascot.
Widget sceneWin(MomentFrame f) {
  final look = f.look;
  const hit = 1400.0;
  final count = f.at(200, 900, Curves.easeOut);
  final slam = Fx.ease(f.ms, 1250, hit, Fx.fall);
  final settle = Fx.ring(f.ms, hit, 420, waves: 2);
  final crown = Fx.ease(f.ms, 1550, 1750, Fx.fall);
  final (cx, cy) = Fx.squash(f.ms, 1750, amount: 0.3, length: 320);
  // The 3D mascot stands on the edge of the sheet of three places.
  const tall = 200.0;
  final edge = f.h - 83 - f.inset.bottom - 232;
  final heart = Offset(f.w / 2, edge - tall * 0.5);
  return Stack(
    fit: StackFit.expand,
    children: [
      _weekBoard(
        f,
        mine: 106.9 * count,
        theirs: 104.6 * count,
        bump: Fx.ring(f.ms, 1750, 400, waves: 2).abs(),
        dim: (f.live ? 0.7 : 0.55) * f.at(1100, 250),
        spot: f.live ? heart : null,
        // The 3D mascot holds the crown itself.
        crown: f.live || f.ms < 1550
            ? null
            : Positioned(
                left: 34,
                top: 18 - 120 * (1 - crown),
                child: Squash(
                  x: cx,
                  y: cy,
                  turn: -0.2,
                  child: Transform.scale(
                    scale: 1.7,
                    child: GameIconView(GameIcon.crown, color: look.reward),
                  ),
                ),
              ),
      ),
      if (f.live) ...[
        // The rays are round the mascot, and not over it.
        Positioned.fromRect(
          rect: Rect.fromCircle(center: heart, radius: f.w * 0.8),
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (box) => const RadialGradient(
              radius: 0.24,
              colors: [Color(0x00000000), _white],
              stops: [0.7, 1],
            ).createShader(box),
            child: Rays(
              turn: f.ms / 11000,
              color: look.reward,
              strength: f.at(hit, 260),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: edge - tall,
          child: Center(child: f.mascot(tall)),
        ),
      ] else ...[
        Align(
          alignment: const Alignment(0, -0.3),
          child: SizedBox.square(
            dimension: f.w * 1.6,
            child: OverflowBox(
              maxWidth: f.w * 1.6,
              child: Rays(
                turn: f.ms / 11000,
                color: look.reward,
                strength: f.at(hit, 260),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: f.h * 0.3,
          child: Center(
            child: Transform.translate(
              offset: Offset(
                0,
                f.h * 0.6 * (1 - f.at(1500, 420, Fx.overshoot)),
              ),
              child: _hop(
                f,
                2050,
                const CastArt(CastModel.mascot, size: 220),
                high: 34,
              ),
            ),
          ),
        ),
      ],
      if (f.ms >= 1250)
        // Under the two scores, on the rope between them, and over the
        // mascot: its place is from the top inset, as the scores' is.
        Positioned(
          left: 0,
          right: 0,
          top: f.inset.top + 138,
          child: Opacity(
            opacity: f.at(1250, 80),
            child: Transform.rotate(
              angle: -0.06,
              child: Transform.scale(
                scale: 2.8 - 1.8 * slam + 0.07 * settle,
                child: Column(
                  children: [
                    FeelTitle(
                      const ['You won.'],
                      look: look,
                      size: 66,
                      center: true,
                      gold: true,
                    ),
                    f.rise(
                      1650,
                      Text('106.9 to 104.6', style: FeelType.number(look, 22)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      for (final side in const [-1.0, 1.0])
        Positioned.fill(
          child: Burst(
            t: f.line(hit, 2000),
            colors: [look.accentTop, look.reward, _white, FeelWeather.snow],
            count: 90,
            reach: 460,
            seed: side > 0 ? 3 : 11,
            origin: Alignment(side * 0.9, 0.5),
          ),
        ),
      Positioned(
        left: 22,
        right: 22,
        bottom: f.inset.bottom + 96,
        child: f.pop(
          2600,
          FeelButton(
            'See the week',
            look: look,
            rank: FeelRank.reward,
            onTap: _nothing,
          ),
        ),
      ),
    ],
  );
}

/// The week as it stands at the end, for the board of a look.
Widget feelWeekStill(MomentFrame f) =>
    _weekBoard(f, mine: 106.9, theirs: 104.6);
