import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

import '../globe/cast.dart';
import '../game/design/design.dart';
import 'feel_fx.dart';
import 'feel_look.dart';
import 'feel_moment.dart';
import 'feel_parts.dart';
import 'feel_screens.dart';

void _nothing() {}

const _white = Color(0xffffffff);

/// A clock that is past the end of every moment: the frame a board shows.
const _after = 1e9;

/// The best weather of each of my eight cities, in the sample's order.
const _mineWeather = [
  'SNOW',
  'RAIN',
  'RAIN',
  'SNOW',
  'RAIN',
  'RAIN',
  'SNOW',
  'SNOW',
];

/// Direction C, big colour: one of the four boards.
Widget blocksBoard(FeelLook look, FeelBoard board, EdgeInsets inset) =>
    LayoutBuilder(
      builder: (context, box) {
        MomentFrame frame(double ms) =>
            MomentFrame(ms: ms, look: look, size: box.biggest, inset: inset);
        return switch (board) {
          // The welcome is the launch when it is over, and the draft is
          // the pick before it starts.
          FeelBoard.welcome => blocksLaunch(frame(_after)),
          FeelBoard.draft => blocksPick(frame(-1), last: false),
          FeelBoard.celebration => _celebration(look, box.biggest, inset),
          FeelBoard.week => _week(look, box.biggest, inset),
        };
      },
    );

// ---- The parts of the look --------------------------------------------------

/// Words on a block: ink on a colour, and [color] on ink.
TextStyle _word(FeelLook look, double size, {Color? color}) =>
    FeelType.name(look).copyWith(
      fontSize: size,
      color: color ?? look.outline,
      fontVariations: const [FontVariation.weight(900)],
    );

/// A part of [width] by [height] with its centre on a point of the screen.
Widget _put(Offset centre, double width, double height, Widget child) =>
    Positioned(
      left: centre.dx - width / 2,
      top: centre.dy - height / 2,
      width: width,
      height: height,
      child: child,
    );

/// A giant numeral. With a [fill] it is a sticker: the fill, an ink
/// outline, and the same outline lower as a hard shadow. Without one it
/// is plain ink.
Widget _giant(FeelLook look, String text, double size, {Color? fill}) {
  final style = FeelType.number(look, size).copyWith(height: 0.86);
  if (fill == null) {
    return Text(text, style: style.copyWith(color: look.outline));
  }
  Paint edge() => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = size * 0.085
    ..strokeJoin = StrokeJoin.round
    ..color = look.outline;
  return Stack(
    clipBehavior: Clip.none,
    children: [
      Transform.translate(
        offset: Offset(0, size * 0.055),
        child: Text(text, style: style.copyWith(foreground: edge())),
      ),
      Text(text, style: style.copyWith(foreground: edge())),
      Text(text, style: style.copyWith(color: fill)),
    ],
  );
}

/// A word in capitals on a fill, as a sticker: the look's tag at a size
/// that a thumb can read.
Widget _chip(FeelLook look, String text, Color fill, {double size = 13}) =>
    DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(size * 0.7),
        border: Border.all(color: look.outline, width: 2.5),
        boxShadow: [BoxShadow(color: look.outline, offset: const Offset(0, 3))],
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: size * 0.75,
          vertical: size * 0.28,
        ),
        child: Text(
          text,
          maxLines: 1,
          style: FeelType.tag(look)
              .copyWith(fontSize: size, color: look.outline),
        ),
      ),
    );

/// The Earth as a round sticker: the still globe in a circle, with the
/// outline and the hard shadow of every other part.
Widget _planet(FeelLook look, double size) => Stack(
  children: [
    Positioned(
      left: 0,
      top: 5,
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(color: look.outline, shape: BoxShape.circle),
      ),
    ),
    Positioned(
      left: 0,
      top: 0,
      width: size,
      height: size,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: look.outline, width: 3),
        ),
        child: ClipOval(
          // The picture has space round the Earth: a little bigger, and
          // the circle cuts the Earth and not the space.
          child: Transform.scale(
            scale: 1.09,
            child: Image.asset(
              'assets/ui/feel/globe.jpg',
              fit: BoxFit.cover,
              excludeFromSemantics: true,
            ),
          ),
        ),
      ),
    ),
  ],
);

/// A toy that jumps once from [from]: up, thin and tall, and down again.
Widget _jump(MomentFrame f, double from, Widget child, {double high = 16}) {
  const air = 240.0;
  final up = math.sin(f.line(from, air) * math.pi);
  final (wide, tall) = Fx.squash(f.ms, from + air, amount: 0.16, length: 300);
  return Transform.translate(
    offset: Offset(0, -high * up),
    child: Squash(x: wide - 0.06 * up, y: tall + 0.1 * up, child: child),
  );
}

// ---- Welcome, and the first launch ------------------------------------------

/// Direction C: the first launch. The teal block comes down, the mascot
/// falls onto the edge between the blocks (the hit) and the ink block
/// takes the weight, then the words, the three toys and the buttons
/// arrive. Its last frame is the welcome board.
Widget blocksLaunch(MomentFrame f) {
  final look = f.look;
  const hit = 850.0;
  // The ink block holds the words and the actions: its height is theirs.
  final foot = 382 + f.inset.bottom;
  final edge = f.h - foot;
  // The teal block's parts are drawn for 434 points under the status bar.
  final s = math.min(1.0, (edge - f.inset.top) / 434);
  final wipe = f.at(0, 450);
  final dip = Fx.ring(f.ms, hit, 380, waves: 2) * 8;
  final fall = Fx.ease(f.ms, 500, hit, Fx.fall);
  final falling = f.ms > 500 && f.ms < hit;
  final (sx, sy) = Fx.squash(f.ms, hit, amount: 0.3, length: 520);
  final planet = math.min(f.w * 0.78, 328 * s);
  final centre = Offset(f.w / 2, edge - 30 * s - planet / 2);
  final mascot = 290 * s;
  final toy = 104 * s;
  return ColoredBox(
    color: look.ground,
    child: Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 0,
          top: 0,
          right: 0,
          height: (edge + dip) * wipe,
          child: ColoredBox(color: look.accent),
        ),
        _put(
          centre + const Offset(0, 2.5),
          planet,
          planet + 5,
          f.pop(180, _planet(look, planet), length: 420),
        ),
        // The three toys at 10, 12 and 2 on the planet's rim.
        for (final (i, (city, tag)) in const [
          ('Buffalo', 'SNOW'),
          ('Seattle', 'RAIN'),
          ('Phoenix', 'TEMP'),
        ].indexed)
          _put(
            centre +
                Offset(
                      -math.cos(math.pi / 6) * (1 - i),
                      i == 1 ? -1 : -math.sin(math.pi / 6),
                    ) *
                    (planet / 2) +
                const Offset(0, 10),
            toy + 40,
            toy + 24,
            f.pop(
              1300.0 + 80 * i,
              Column(
                children: [
                  switch (Fx.squash(f.ms, 1380.0 + 80 * i, amount: 0.18)) {
                    (final x, final y) => Squash(
                      x: x,
                      y: y,
                      child: CityToy(city, size: toy),
                    ),
                  },
                  Transform.translate(
                    offset: const Offset(0, -8),
                    child: _chip(look, tag, FeelWeather.of(tag), size: 12),
                  ),
                ],
              ),
            ),
          ),
        Positioned(
          left: 22,
          right: 22,
          top: edge + dip + 24,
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
                    size: 48,
                    color: i == 2 ? look.reward : look.ink,
                  ),
                ),
              const SizedBox(height: 8),
              f.rise(
                1260,
                SizedBox(
                  height: 20,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Real snow, rain and temperature score points.',
                      style: FeelType.body(look),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              f.rise(
                1560,
                FeelButton('Start a league', look: look, onTap: _nothing),
              ),
              const SizedBox(height: 10),
              f.rise(
                1640,
                FeelButton(
                  'I have an invite code',
                  height: 52,
                  rank: FeelRank.second,
                  look: look,
                  onTap: _nothing,
                ),
              ),
              const SizedBox(height: 12),
              f.rise(
                1720,
                Center(
                  child: Text(
                    'Look around first',
                    style: _word(look, 14, color: look.accent),
                  ),
                ),
              ),
            ],
          ),
        ),
        // The landing: dust that rolls out along the edge.
        _put(
          Offset(f.w / 2, edge + dip + 6),
          340,
          90,
          Burst(
            t: f.line(hit, 520),
            kind: BurstKind.dust,
            colors: const [_white, Color(0xffc3cfe6)],
            count: 24,
            reach: 160,
            origin: const Alignment(0, 0.4),
          ),
        ),
        // The mascot stands in front of the planet with its feet over the
        // edge: it is on the blocks, not in a picture.
        Positioned(
          left: (f.w - mascot) / 2,
          top:
              edge +
              14 * s -
              0.88 * mascot +
              dip -
              (1 - fall) * (edge + mascot),
          width: mascot,
          height: mascot,
          child: Opacity(
            opacity: f.ms < 500 ? 0 : 1,
            child: Squash(
              // Long and thin in the fall, wide and low on the hit.
              x: falling ? 0.92 : sx,
              y: falling ? 1.1 : sy,
              child: CastArt(CastModel.mascot, size: mascot),
            ),
          ),
        ),
      ],
    ),
  );
}

// ---- The draft, the pick, and the last pick ---------------------------------

/// One card of the deck: the whole surface is the city's weather, with
/// one giant toy and one giant number on it.
Widget _card(
  FeelLook look,
  Size size,
  (String, String, int) entry, {
  required double toy,
  bool empty = false,
}) {
  final (city, tag, usual) = entry;
  final fill = FeelWeather.of(tag);
  return SizedBox.fromSize(
    size: size,
    child: FeelPanel(
      look: look,
      tint: fill,
      radius: 28,
      padding: EdgeInsets.zero,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            left: 18,
            top: 18,
            child: _chip(look, tag, _white, size: 14),
          ),
          // The place where the toy stands: a flat mark on the card.
          Positioned(
            left: 0,
            right: 0,
            top: _toyAt(size, toy) + toy * 0.3,
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Color.lerp(fill, look.outline, 0.22),
                  borderRadius: BorderRadius.all(
                    Radius.elliptical(toy, toy * 0.24),
                  ),
                ),
                child: SizedBox(width: toy * 0.74, height: toy * 0.2),
              ),
            ),
          ),
          if (!empty)
            Positioned(
              left: 0,
              right: 0,
              top: _toyAt(size, toy) - toy / 2,
              child: Center(child: CityToy(city, size: toy)),
            ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 12,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(city, maxLines: 1, style: _word(look, 34)),
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _giant(look, '$usual', 110),
                    const SizedBox(width: 12),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: SizedBox(
                        width: 110,
                        child: Text(
                          'points in a usual week',
                          style: _word(look, 17).copyWith(height: 1.15),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// How far under a card's top its toy's centre is.
double _toyAt(Size card, double toy) => 46 + (card.height - 46 - 186) / 2;

/// Direction C: picking a city, and with [last] the last pick. The button
/// goes down, the toy lifts out of the front card and flies in an arc to
/// its stand (the hit), the card it left flies off, and the next card of
/// the deck comes forward. On the last pick the eight toys then hop in a
/// wave and the card area turns gold (the second hit). Before its clock
/// starts it is the draft board.
Widget blocksPick(MomentFrame f, {required bool last}) {
  final look = f.look;
  const hit = 700.0, done = 1500.0;
  final slot = last ? 7 : 3;
  final city = FeelSample.mine[slot];
  final deck = last
      ? const [('Denver', 'SNOW', 3), ('Chicago', 'RAIN', 4)]
      : FeelSample.left;
  final still = f.ms < 0;
  final gone = f.ms >= 330;
  final landed = f.ms >= hit;
  final over = last && f.ms >= done;
  final theirs = !last && f.ms >= 1150;
  final counted = f.ms >= 860;
  final down = f.ms < 330 ? f.at(200, 70) : 1 - f.at(330, 220, Fx.overshoot);

  // The board's measures: the strip of stands, the deck, the button.
  const pad = 14.0;
  final stand = math.min(44.0, (f.w - 2 * pad) / 8.9);
  final top = f.inset.top + 6;
  final rowTop = top + 94;
  final buttonTop = f.h - f.inset.bottom - 10 - 58;
  final deckTop = rowTop + 66;
  final deckBottom = buttonTop - 40;
  final card = Size(f.w - 92, deckBottom - deckTop - 30);
  final middle = Offset(f.w / 2, (deckTop + deckBottom) / 2);
  final toy = math.min(220.0, card.height - 46 - 186);
  final step = (f.w - 2 * pad - stand * 1.1) / 7;
  final seat = Offset(
    pad + stand * 0.55 + slot * step,
    rowTop + stand * 0.95 - (stand - 2) / 2,
  );

  // The toy's way: out of the card, an arc, and onto its stand.
  final from = middle + Offset(0, _toyAt(card, toy) - card.height / 2);
  final lift = f.at(330, 90);
  final fly = Fx.ease(f.ms, 400, hit, Fx.fall);
  final arc = math.sin(fly * math.pi) * -70;

  // The deck: the front card is flat, the two behind it lean each way.
  final forward = Fx.ease(f.ms, 330, hit, Fx.overshoot);
  final leave = Fx.ease(f.ms, 330, 600, Curves.easeIn);
  double lean(int depth) => depth == 0 ? 0 : (depth.isOdd ? 0.09 : -0.09);
  Widget behind(int i) => Transform.rotate(
    angle: lerpDouble(lean(i), lean(i - 1), forward)!,
    child: _card(look, card, deck[i], toy: toy),
  );

  final gold = over ? Fx.ease(f.ms, done, done + 220, Fx.overshoot) : 0.0;
  final goldBottom = buttonTop - 18;

  return ColoredBox(
    color: look.ground,
    child: Stack(
      fit: StackFit.expand,
      children: [
        // The deck, from the back to the front.
        for (var i = math.min(3, deck.length - 1); i > 0; i--)
          if (i < 3 || gone) _put(middle, card.width, card.height, behind(i)),
        if (leave < 1)
          _put(
            middle + Offset(-f.w * 1.15 * leave, -50 * leave),
            card.width,
            card.height,
            Transform.rotate(
              angle: -0.45 * leave,
              child: _card(look, card, deck.first, toy: toy, empty: gone),
            ),
          ),
        if (!over)
          Positioned(
            left: 0,
            right: 0,
            top: deckBottom + 6,
            child: Center(
              child: Text(
                '1 of ${deck.length - (gone ? 1 : 0)}',
                style: _word(look, 14, color: look.soft),
              ),
            ),
          ),

        // The draft is done: the card area is one gold block.
        if (over) ...[
          Positioned(
            left: 0,
            right: 0,
            top: deckTop - 12,
            height: goldBottom - deckTop + 12,
            child: Transform(
              alignment: Alignment.bottomCenter,
              transform: Matrix4.identity()..scaleByDouble(1, gold, 1, 1),
              child: ClipRect(
                child: ColoredBox(
                  color: look.reward,
                  child: Rays(
                    turn: f.ms / 10000,
                    color: _white,
                    strength: f.at(done, 300),
                  ),
                ),
              ),
            ),
          ),
          // The count, as the one giant number of the block.
          Positioned(
            left: 0,
            right: 0,
            top: deckTop + (goldBottom - deckTop - 250) * 0.3,
            child: Center(
              child: f.pop(done, _giant(look, '8', 180, fill: _white)),
            ),
          ),
          // The mascot comes up from behind the block's lower edge.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: goldBottom + 12,
            child: ClipRect(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Transform.translate(
                  offset: Offset(
                    0,
                    0.12 * 270 + 380 * (1 - f.at(done, 420, Fx.overshoot)),
                  ),
                  child: _jump(
                    f,
                    2000,
                    const CastArt(CastModel.mascot, size: 270),
                    high: 34,
                  ),
                ),
              ),
            ),
          ),
        ],

        // The strip: how far the draft is, whose turn, and my eight stands.
        Positioned(
          left: pad,
          top: top,
          child: Transform.scale(
            scale: 1 + 0.3 * Fx.ring(f.ms, 860, 360, waves: 2).abs(),
            alignment: Alignment.centerLeft,
            child: _chip(
              look,
              counted
                  ? (slot == 7 ? '8 OF 8' : 'PICK ${slot + 2} OF 8')
                  : 'PICK ${slot + 1} OF 8',
              look.reward,
            ),
          ),
        ),
        Positioned(
          left: pad,
          right: pad,
          top: top + 32,
          height: 56,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: FeelTitle(
              [
                if (over)
                  'Draft done'
                else
                  theirs ? 'Heat Index picks' : 'Your turn',
              ],
              look: look,
              size: 50,
              color: over ? look.reward : (theirs ? look.soft : look.accent),
            ),
          ),
        ),
        Positioned(
          left: pad,
          right: pad,
          top: rowTop,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < 8; i++)
                FeelStand(
                  look: look,
                  size: stand,
                  lit: i < slot || (i == slot && landed),
                  child: i < slot || (i == slot && landed)
                      ? switch (CityToy(FeelSample.mine[i], size: stand - 2)) {
                          final plain => switch (i == slot
                              ? switch (Fx.squash(f.ms, hit)) {
                                  (final x, final y) => Squash(
                                    x: x,
                                    y: y,
                                    child: plain,
                                  ),
                                }
                              : plain) {
                            // On the last pick the eight hop in a wave.
                            final own =>
                              last ? _jump(f, 900.0 + 60 * i, own) : own,
                          },
                        }
                      : Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: Text(
                            '${i + 1}',
                            style: FeelType.number(
                              look,
                              17,
                            ).copyWith(color: look.soft),
                          ),
                        ),
                ),
            ],
          ),
        ),

        // The one action.
        Positioned(
          left: pad,
          right: pad,
          top: buttonTop,
          child: over
              ? f.pop(
                  1900,
                  FeelButton(
                    'See my team',
                    rank: FeelRank.reward,
                    look: look,
                    onTap: _nothing,
                  ),
                )
              : Stack(
                  alignment: Alignment.center,
                  children: [
                    FeelButton(
                      theirs || landed ? 'Pick a city' : 'Pick $city',
                      look: look,
                      onTap: landed ? null : _nothing,
                      down: still ? null : (landed ? f.at(hit, 200) : down),
                    ),
                    f.finger(140, 340),
                  ],
                ),
        ),

        // The landing: dust that rolls out low, and a ring on the stand.
        _put(
          seat + const Offset(0, 16),
          220,
          90,
          Stack(
            fit: StackFit.expand,
            children: [
              Burst(
                t: f.line(hit, 480),
                kind: BurstKind.dust,
                colors: const [_white, Color(0xffc3cfe6)],
                count: 18,
                reach: 80,
              ),
              ShockRing(
                t: f.line(hit, 380),
                color: look.accent,
                radius: 66,
                flat: 0.34,
              ),
            ],
          ),
        ),
        if (gone && !landed)
          _put(
            Offset(
              lerpDouble(from.dx, seat.dx, fly)!,
              lerpDouble(from.dy, seat.dy, fly)! + arc - 12 * lift,
            ),
            toy,
            toy,
            Transform.rotate(
              angle: 0.5 * math.sin(fly * math.pi),
              child: Transform.scale(
                scale:
                    (1 + 0.2 * lift) * lerpDouble(1, (stand - 2) / toy, fly)!,
                child: CityToy(city, size: toy),
              ),
            ),
          ),
        if (last)
          Positioned.fill(
            child: Burst(
              t: f.line(done, 1600),
              colors: [look.accent, _white, FeelWeather.rain, look.outline],
              count: 110,
              reach: 380,
              origin: const Alignment(0, -0.1),
            ),
          ),
      ],
    ),
  );
}

// ---- You have 8 cities ------------------------------------------------------

/// A gold block with the count as one giant number and the mascot under
/// it, and an ink block with the eight toys, each on its weather.
Widget _celebration(FeelLook look, Size size, EdgeInsets inset) {
  final tile = (size.width - 32 - 30) / 4;
  final foot = 18 + 2 * (tile + 5) + 10 + 12 + 20 + 14 + 58 + 10 + inset.bottom;
  final edge = size.height - foot;
  // The gold block's parts are drawn for 487 points under the status bar.
  final s = math.min(1.0, (edge - inset.top) / 487);
  final mascot = 310 * s;
  return ColoredBox(
    color: look.ground,
    child: Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 0,
          top: 0,
          right: 0,
          height: edge,
          child: ColoredBox(color: look.reward),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: inset.top + 12 * s,
          child: Column(
            children: [
              FeelTitle(
                const ['You have'],
                look: look,
                size: 48 * s,
                color: look.ink,
              ),
              SizedBox(height: 30 * s),
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  _giant(look, '8', 190 * s, fill: _white),
                  SizedBox(width: 14 * s),
                  FeelTitle(
                    const ['cities.'],
                    look: look,
                    size: 60 * s,
                    color: look.ink,
                  ),
                ],
              ),
            ],
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          top: edge + 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var row = 0; row < 2; row++) ...[
                if (row == 1) const SizedBox(height: 10),
                Row(
                  children: [
                    for (var i = row * 4; i < row * 4 + 4; i++) ...[
                      if (i % 4 > 0) const SizedBox(width: 10),
                      Expanded(
                        child: FeelPanel(
                          look: look,
                          tint: FeelWeather.of(_mineWeather[i]),
                          padding: EdgeInsets.zero,
                          child: SizedBox(
                            height: tile,
                            child: Center(
                              child: CityToy(
                                FeelSample.mine[i],
                                size: math.min(68, tile - 14),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                height: 20,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Choose the 7 that count by Mon 12 PM.',
                    style: FeelType.body(look),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              FeelButton('Choose my 7', look: look, onTap: _nothing),
            ],
          ),
        ),
        // The mascot's feet are over the edge between the blocks.
        Positioned(
          left: (size.width - mascot) / 2,
          top: edge + 12 - 0.88 * mascot,
          child: CastArt(CastModel.mascot, size: mascot),
        ),
      ],
    ),
  );
}

// ---- This week --------------------------------------------------------------

/// The score as two blocks, mine in teal and theirs in white, with the
/// tug of war on the join. Under them, on ink, one tile for each place of
/// the lineup, and the three tabs as keys.
Widget _week(FeelLook look, Size size, EdgeInsets inset) {
  const mine = 106.9, theirs = 104.6;
  const share = mine / (mine + theirs);
  final join = inset.top + 150;
  const white = 136.0;
  const planet = 150.0;
  final barRight = size.width - 20 - planet - 16;
  final knob = 20 + (barRight - 20) * share;
  final quiet = look.outline.withValues(alpha: 0.62);
  return ColoredBox(
    color: look.ground,
    child: Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 0,
          top: 0,
          right: 0,
          height: join,
          child: ColoredBox(color: look.accent),
        ),
        Positioned(
          left: 0,
          top: join,
          right: 0,
          height: white,
          child: const ColoredBox(color: _white),
        ),
        Positioned(
          left: 20,
          top: inset.top + 4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('You', style: _word(look, 20)),
              const SizedBox(height: 6),
              _giant(look, mine.toStringAsFixed(1), 72),
            ],
          ),
        ),
        Positioned(
          left: 20,
          top: join + 26,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(FeelSample.them, style: _word(look, 20, color: quiet)),
              const SizedBox(height: 6),
              Text(
                theirs.toStringAsFixed(1),
                style: FeelType.number(
                  look,
                  72,
                ).copyWith(height: 0.86, color: quiet),
              ),
            ],
          ),
        ),
        // The tug of war: my share of the points, on the join.
        Positioned(
          left: 20,
          top: join - 9,
          width: barRight - 20,
          height: 18,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: look.outline, width: 2.5),
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: share,
                child: Padding(
                  padding: const EdgeInsets.all(2.5),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: look.reward,
                      borderRadius: const BorderRadius.horizontal(
                        left: Radius.circular(7),
                      ),
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        ),
        _put(
          Offset(knob, join + 1.5),
          30,
          33,
          Stack(
            children: [
              for (final (y, fill) in [(3.0, look.outline), (0.0, _white)])
                Positioned(
                  left: 0,
                  top: y,
                  width: 30,
                  height: 30,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: fill,
                      shape: BoxShape.circle,
                      border: Border.all(color: look.outline, width: 2.5),
                    ),
                  ),
                ),
            ],
          ),
        ),
        _put(
          Offset(knob, join - 32),
          90,
          30,
          Center(
            child: _chip(
              look,
              '+${(mine - theirs).toStringAsFixed(1)}',
              look.reward,
              size: 14,
            ),
          ),
        ),
        _put(
          Offset(size.width - 20 - planet / 2, join + 2.5),
          planet,
          planet + 5,
          _planet(look, planet),
        ),
        Positioned(
          left: 16,
          right: 16,
          top: join + white + 14,
          bottom: 0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final game in FeelSample.games)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _game(look, game),
                  ),
                ),
              const SizedBox(height: 2),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (i, (icon, text)) in const [
                    (GameIcon.week, 'This week'),
                    (GameIcon.cities, 'My cities'),
                    (GameIcon.league, 'League'),
                  ].indexed) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(child: _key(look, icon, text, on: i == 0)),
                  ],
                ],
              ),
              SizedBox(height: inset.bottom > 0 ? inset.bottom - 8 : 8),
            ],
          ),
        ),
      ],
    ),
  );
}

/// One place of the lineup as a tile: my toy and theirs at the two ends,
/// the two names, and the two scores on a chip in the place's weather.
Widget _game(FeelLook look, (String, double, String, double, String) game) {
  final (mine, my, tag, their, theirs) = game;
  final ahead = my >= their;
  final quiet = look.outline.withValues(alpha: 0.55);
  Widget name(String city, Alignment side) => Expanded(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: side,
      child: Text(city, maxLines: 1, style: _word(look, 14)),
    ),
  );
  Widget score(double points, {required bool lead}) => Text(
    points.toStringAsFixed(1),
    style: FeelType.number(
      look,
      24,
    ).copyWith(color: lead ? look.outline : quiet),
  );
  return FeelPanel(
    look: look,
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: Row(
      children: [
        CityToy(mine, size: 56),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                children: [
                  name(mine, Alignment.centerLeft),
                  const SizedBox(width: 10),
                  name(theirs, Alignment.centerRight),
                ],
              ),
              const SizedBox(height: 3),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: FeelWeather.of(tag),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: look.outline, width: 2.5),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      score(my, lead: ahead),
                      Text(tag, style: _word(look, 11)),
                      score(their, lead: !ahead),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        CityToy(theirs, size: 56),
      ],
    ),
  );
}

/// One tab as a key. The open one is raised, in teal.
Widget _key(FeelLook look, GameIcon icon, String text, {required bool on}) {
  final ink = on ? look.outline : look.soft;
  return FeelPanel(
    look: look,
    well: !on,
    tint: on ? look.accent : null,
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GameIconView(icon, color: ink),
        const SizedBox(height: 2),
        Text(text, style: _word(look, 12, color: ink)),
      ],
    ),
  );
}
