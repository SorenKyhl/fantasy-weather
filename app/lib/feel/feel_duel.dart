// The duel: the week's matchup as a face-off between two managers.
//
// "The week's matchup opens": the two avatars come in from their sides,
// the names slam in, VS hits on the contact of the stare, the scorebar
// grows from the middle at 0.0 to 0.0, and the two sevens deal in under
// their managers.
//
// "The week's result": the places pay out one after the other and the
// two scores race, the bar tips, the last place holds a beat and then
// decides. The winner's side floods the screen, the winner flexes (or I
// slump, with no hard sound), the two shake hands, and one button comes.
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../game/design/design.dart';
import '../globe/cast.dart';
import 'feel_big.dart';
import 'feel_fx.dart';
import 'feel_look.dart';
import 'feel_moment.dart';
import 'feel_parts.dart';
import 'feel_poster.dart';
import 'feel_screens.dart';

const _white = Color(0xffffffff);

/// Their side's colour where the look has none of its own: warm pink.
const _rival = Color(0xffff5c8a);

/// How the week ends for me.
enum DuelEnd { win, loss }

/// The seven places of the week: my city, its points, the weather, their
/// points, their city. I am behind after six, and the last one decides.
const _places = [
  ('Buffalo', 24.3, 'SNOW', 9.5, 'Cleveland'),
  ('Seattle', 15.0, 'RAIN', 21.0, 'Orlando'),
  ('Portland', 12.2, 'RAIN', 27.0, 'New Orleans'),
  ('Salt Lake City', 18.4, 'SNOW', 19.2, 'Sioux Falls'),
  ('Atlanta', 9.6, 'RAIN', 14.4, 'Kansas City'),
  ('Boston', 16.0, 'TEMP', 7.0, 'Phoenix'),
  ('Minneapolis', 11.4, 'SNOW', 6.5, 'Reno'),
];

/// The opening's clock, in milliseconds: the names, VS (the hit), the
/// scorebar, the first place of the deal and the time between two, and
/// the tabs.
const _nameMine = 380.0, _nameTheirs = 480.0, _vs = 700.0;
const _bar = 1150.0, _deal = 1600.0, _dealStep = 120.0, _tabs = 2400.0;

/// The result's clock: the stare, the first place that pays and the time
/// between two, the last place, the end (the hit), the headline, the
/// handshake and the button.
const _stare = 450.0, _pay = 500.0, _payStep = 170.0, _last = 1950.0;
const _end = 2250.0, _headline = 3000.0, _shake = 3830.0, _button = 4050.0;

void _nothing() {}

/// The week's matchup opens.
Widget sceneDuelOpen(MomentFrame f) => _duel(f, null);

/// The week's result.
Widget sceneDuelResult(MomentFrame f, DuelEnd end) => _duel(f, end);

/// When place [i] pays out in the result, and for how long it counts.
double _paysAt(int i) => i == 6 ? _last : _pay + _payStep * i;
double _paysFor(int i) => i == 6 ? 300 : 140;

/// [child] comes in from [dx] to the side and lands at [land].
Widget _from(MomentFrame f, double land, double dx, Widget child) {
  final t = f.line(land - 180, 180);
  if (t <= 0) return Opacity(opacity: 0, child: child);
  final r = Fx.ring(f.ms, land, 300, waves: 2);
  return Transform.translate(
    offset: Offset(dx * (1 - Curves.easeIn.transform(t)) - dx.sign * 10 * r, 0),
    child: child,
  );
}

Widget _duel(MomentFrame f, DuelEnd? end) {
  final look = f.look;
  final poster = look.layout == FeelLayout.poster;
  final open = end == null;
  final won = end != DuelEnd.loss;
  final live = f.has(FeelMomentView.match);

  // ---- Where things are. The pair of the 3D take stands on one anchor
  // in the middle: 0.27 of the width tall, 1.38 of that over its foot.
  final top = f.inset.top + 6;
  final tall = (f.w * 0.27).floorToDouble();
  final foot = Offset(f.w / 2, top + 24 + tall * 1.38);
  final namesTop = foot.dy + tall * 0.14 + 2;
  final vsAt = Offset(f.w / 2, namesTop + 18);
  final scoreTop = namesTop + 38;
  final headBottom = scoreTop + 42;
  final tabsTall = poster
      ? posterTabsTall(f.inset.bottom)
      : 83 + f.inset.bottom;
  final bottom = f.h - (open ? tabsTall : f.inset.bottom + 10);
  final pitch = ((bottom - headBottom - 4) / 7).clamp(26.0, 64.0);
  final zone = RRect.fromLTRBR(
    6,
    top + 22,
    f.w - 6,
    foot.dy + tall * 0.14,
    const Radius.circular(26),
  );

  // ---- The clock.
  final ended = !open && f.ms >= _end;
  var mine = 0.0, theirs = 0.0;
  var bump = 0.0;
  if (!open) {
    for (final (i, place) in _places.indexed) {
      final paid = f.at(_paysAt(i), _paysFor(i), Curves.easeOut);
      // A loss has the last place the other way round.
      final swap = i == 6 && !won;
      mine += (swap ? place.$4 : place.$2) * paid;
      theirs += (swap ? place.$2 : place.$4) * paid;
      bump = math.max(bump, Fx.ring(f.ms, _paysAt(i), 240, waves: 1).abs());
    }
    bump = math.max(bump, Fx.ring(f.ms, _end, 420, waves: 2).abs());
  }
  // The bar and the seam tip to the side that leads, and the winner's
  // side takes the screen at the end.
  final tip = (0.5 + (mine - theirs) / 200 * 4).clamp(0.2, 0.8);
  final flood = ended ? f.at(_end, 420, Fx.out) : 0.0;
  final seam = tip + ((won ? 1.3 : -0.3) - tip) * flood;
  final sides = open ? f.at(0, 320, Fx.out) : 1.0;
  final grow = open ? f.at(_bar, 350, Fx.out) : 1.0;
  final away = ended ? f.at(_end, 260) : 0.0;
  final hold = !open && f.ms >= _pay + _payStep * 6 && f.ms < _end
      ? f.at(_pay + _payStep * 6, 200)
      : 0.0;
  final mineColor = poster ? posterCool : look.accent;
  final theirColor = poster ? posterWarm : _rival;

  TextStyle plain(double size, {Color color = _white}) => poster
      ? posterPlain(size, color: color)
      : FeelType.name(look).copyWith(fontSize: size, color: color);
  Widget number(String text, double size, {bool gold = false}) => poster
      ? PosterWords.one(
          text,
          gold ? PosterInk.gold : PosterInk.white,
          size: size,
          depth: 0.7,
        )
      : (gold
            ? feelGold(look, text, size)
            : Text(
                text,
                style: FeelType.number(look, size).copyWith(color: _white),
              ));

  // ---- The two managers: pictures, where the 3D pair does not play.
  Widget avatar(bool left) {
    final dir = left ? 1.0 : -1.0;
    final size = tall * 1.34;
    final lean = open
        ? Fx.ring(f.ms, _vs, 420, waves: 2).abs()
        : Fx.ring(f.ms, _stare, 380, waves: 2).abs() +
              Fx.ring(f.ms, _shake, 520, waves: 3).abs() * 1.3;
    final winner = left == won;
    final cheer = ended
        ? Fx.ring(f.ms, _end, 620, waves: 3).abs() * (1 - f.at(_shake - 300))
        : 0.0;
    final droop = ended && !winner ? f.at(_end, 300) * (1 - f.at(3300)) : 0.0;
    return Positioned(
      left: f.w / 2 - dir * tall * 0.82 - size / 2 + dir * 16 * lean,
      top: foot.dy + tall * 0.12 - size - (winner ? 16 * cheer : 0) + 8 * droop,
      child: Transform.translate(
        offset: Offset(-dir * f.w * 0.7 * (1 - sides), 0),
        child: Transform.scale(
          scale: 1 + (winner ? 0.12 * cheer : 0) - 0.06 * droop,
          alignment: Alignment.bottomCenter,
          child: Opacity(
            opacity: 1 - 0.2 * droop,
            child: CastArt(
              left ? CastModel.bearAvatar : CastModel.yetiAvatar,
              size: size,
            ),
          ),
        ),
      ),
    );
  }

  // ---- A manager's name and record, under the avatar.
  Widget name(bool left) {
    final child = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(left ? 'You' : FeelSample.them, style: plain(15)),
        ),
        Text(
          left ? '3–0' : '2–1',
          style: plain(12, color: const Color(0xccffffff)),
        ),
      ],
    );
    return Positioned(
      left: left ? 8 : f.w / 2 + 30,
      width: f.w / 2 - 38,
      top: namesTop,
      height: 36,
      child: open
          ? _from(
              f,
              left ? _nameMine : _nameTheirs,
              (left ? -1 : 1) * f.w * 0.6,
              child,
            )
          : child,
    );
  }

  // ---- The scorebar: the two scores, and a bar that tips.
  Widget score(bool left) {
    final value = left ? mine : theirs;
    final leads = !open && (left ? mine > theirs : theirs > mine);
    return Positioned(
      left: left ? 10 : null,
      right: left ? null : 10,
      top: scoreTop,
      width: 92,
      height: 40,
      child: f.pop(
        open ? _bar + 150 : -1000,
        Transform.scale(
          scale: 1 + 0.16 * bump * (leads || ended ? 1 : 0.4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: left ? Alignment.centerLeft : Alignment.centerRight,
            child: number(
              value.toStringAsFixed(1),
              32,
              gold: ended && left == won && f.ms >= _end,
            ),
          ),
        ),
      ),
    );
  }

  // ---- One place of the week.
  Widget place(int i) {
    final (city, points, tag, theirPoints, theirCity) = _places[i];
    final swap = i == 6 && !won;
    final a = swap ? theirPoints : points, b = swap ? points : theirPoints;
    final toy = pitch - 8;
    final size = (pitch * 0.26).clamp(10.5, 14.0);
    final ink = poster ? _white : look.ink;
    final dealt = _deal + _dealStep * i;
    final paid = open ? 0.0 : f.at(_paysAt(i), _paysFor(i), Curves.easeOut);
    final done = !open && f.ms >= _paysAt(i);
    Widget cityToy(String city, double land) {
      if (!open) return CityToy(city, size: toy);
      final (x, y) = Fx.squash(f.ms, land, amount: 0.22, length: 300);
      return Opacity(
        opacity: f.ms >= land ? 1 : 0,
        child: Squash(
          x: x,
          y: y,
          child: CityToy(city, size: toy),
        ),
      );
    }

    // Where a place is high enough, the city stands over its points.
    final stacked = pitch >= 46;
    Widget pointsOf(double value, bool wins) => Text(
      open ? '' : (done ? (value * paid).toStringAsFixed(1) : '–'),
      textAlign: TextAlign.center,
      style: FeelType.number(look, stacked ? size + 5 : size + 3).copyWith(
        color: !done || wins ? ink : ink.withValues(alpha: 0.55),
        height: 1,
      ),
    );
    Widget cityName(String city, bool left) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: left ? Alignment.centerLeft : Alignment.centerRight,
      child: Text(
        city,
        style: plain(stacked && !open ? size - 1.5 : size, color: ink),
      ),
    );
    Widget side(String city, double value, bool wins, bool left) => Expanded(
      child: stacked
          ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: left
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.end,
              children: [
                cityName(city, left),
                if (!open) pointsOf(value, wins),
              ],
            )
          : Row(
              children: [
                if (!left)
                  SizedBox(width: size * 3.3, child: pointsOf(value, wins)),
                Expanded(child: cityName(city, left)),
                if (left)
                  SizedBox(width: size * 3.3, child: pointsOf(value, wins)),
              ],
            ),
    );

    final pulse = open
        ? 0.0
        : Fx.ring(f.ms, _paysAt(i), 260, waves: 1).abs() +
              (i == 6 ? 0.5 * hold * (0.5 + 0.5 * math.sin(f.ms / 45)) : 0);
    final row = DecoratedBox(
      decoration: BoxDecoration(
        color: poster ? posterNight.withValues(alpha: 0.82) : look.well,
        borderRadius: BorderRadius.circular(math.min(look.radius, pitch / 3)),
        border: Border.all(
          color: i == 6 && hold > 0
              ? look.reward.withValues(alpha: hold)
              : (done
                    ? (a > b ? mineColor : theirColor).withValues(alpha: 0.9)
                    : _white.withValues(alpha: poster ? 0.22 : 0.08)),
          width: 2,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          children: [
            cityToy(city, dealt),
            const SizedBox(width: 6),
            side(city, a, a > b, true),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: FeelWeather.of(tag),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  child: Text(
                    tag,
                    style: FeelType.tag(look).copyWith(
                      fontSize: size - 2,
                      color: const Color(0xff10162c),
                    ),
                  ),
                ),
              ),
            ),
            side(theirCity, b, b > a, false),
            const SizedBox(width: 6),
            cityToy(theirCity, dealt + 60),
          ],
        ),
      ),
    );
    return Positioned(
      left: 10,
      right: 10,
      top: headBottom + 4 + pitch * i + 30 * away,
      height: pitch - 4,
      child: Opacity(
        opacity: (1 - away) * (hold > 0 && i < 6 ? 1 - 0.45 * hold : 1),
        child: Transform.scale(
          scale: 1 + 0.04 * pulse,
          child: open ? f.pop(dealt - 120, row, length: 200) : row,
        ),
      ),
    );
  }

  // ---- The toys of the deal on their way from a manager to a place.
  Iterable<Widget> flights() sync* {
    if (!open) return;
    for (var i = 0; i < 7; i++) {
      for (final left in const [true, false]) {
        final land = _deal + _dealStep * i + (left ? 0 : 60);
        final t = f.line(land - 220, 220);
        if (t <= 0 || t >= 1) continue;
        final dir = left ? -1.0 : 1.0;
        final from = Offset(f.w / 2 + dir * tall * 0.82, foot.dy - tall * 0.4);
        final to = Offset(
          left ? 16 + (pitch - 8) / 2 + 2 : f.w - 18 - (pitch - 8) / 2,
          headBottom + 4 + pitch * i + (pitch - 4) / 2,
        );
        final at =
            Offset.lerp(from, to, Curves.easeIn.transform(t))! +
            Offset(dir * 26 * math.sin(t * math.pi), 0);
        yield Positioned(
          left: at.dx - (pitch - 8) / 2,
          top: at.dy - (pitch - 8) / 2,
          child: Opacity(
            opacity: math.min(1, t * 4),
            child: Transform.rotate(
              angle: dir * (1 - t) * 0.9,
              child: CityToy(
                left ? _places[i].$1 : _places[i].$5,
                size: (pitch - 8) * (0.6 + 0.4 * t),
              ),
            ),
          ),
        );
      }
    }
  }

  // ---- The end of the week: the headline, the line under it, a button.
  final results = <Widget>[];
  if (ended) {
    final a = mine.toStringAsFixed(1), b = theirs.toStringAsFixed(1);
    final middle = (headBottom + bottom) / 2;
    final big = math.min(46.0, f.w * 0.115);
    results.addAll([
      Positioned.fromRect(
        rect: Rect.fromCenter(
          center: Offset(f.w / 2, middle - 40),
          width: f.w,
          height: f.w,
        ),
        child: Burst(
          t: f.line(_end, 1300),
          colors: won
              ? [look.reward, _white, mineColor]
              : const [_white, Color(0xffc9c4ff)],
          kind: won ? BurstKind.confetti : BurstKind.snow,
          count: won ? 70 : 22,
          reach: 260,
        ),
      ),
      Positioned(
        left: 12,
        right: 12,
        top: middle - big * 1.55,
        child: posterSlam(
          f,
          _headline,
          poster
              ? PosterWords(
                  won
                      ? const [
                          [('You won', PosterInk.white)],
                          [('the week', PosterInk.gold)],
                        ]
                      : const [
                          [('Good game', PosterInk.white)],
                        ],
                  size: big,
                )
              : FeelTitle(
                  won ? const ['You won', 'the week'] : const ['Good game'],
                  look: look,
                  size: big * 0.9,
                  center: true,
                  gold: won,
                  color: won ? null : _white,
                ),
        ),
      ),
      Positioned(
        left: 16,
        right: 16,
        top: middle + big * 0.75,
        child: f.rise(
          _headline + 160,
          Text(
            won
                ? '$a to $b over ${FeelSample.them}'
                : '${FeelSample.them} won the week, $b to $a',
            textAlign: TextAlign.center,
            style: plain(15),
          ),
        ),
      ),
      Positioned(
        left: 24,
        right: 24,
        bottom: f.inset.bottom + 14,
        child: f.rise(
          _button,
          poster
              ? const PosterButton('Set next week’s 7', onTap: _nothing)
              : FeelButton('Set next week’s 7', look: look, onTap: _nothing),
        ),
      ),
    ]);
  }

  return Stack(
    fit: StackFit.expand,
    children: [
      // The two sides. With the 3D pair the live globe shows in the
      // pair's place, and nothing opaque lies there.
      if (poster)
        Opacity(
          opacity: sides,
          child: PosterSplit(vsAt, seamAt: seam, window: live ? zone : null),
        )
      else ...[
        if (!f.live) const FeelBackdrop(rise: 0.36, scale: 1.7),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _WashPainter(
                mineColor,
                theirColor,
                seam,
                sides * (0.5 + 0.3 * flood),
                live ? zone : null,
              ),
            ),
          ),
        ),
      ],
      if (!live) ...[avatar(true), avatar(false)],
      if (live)
        Positioned(
          left: foot.dx - tall / 2,
          top: foot.dy - tall,
          width: tall,
          height: tall,
          child: f.spot(FeelMomentView.match, tall),
        ),
      // The week, over the pair.
      Positioned(
        left: 0,
        right: 0,
        top: top,
        child: Center(
          child: Opacity(
            opacity: sides,
            child: poster
                ? posterChip('WEEK 4', _white)
                : FeelTag('WEEK 4', look: look, color: look.accentTop),
          ),
        ),
      ),
      name(true),
      name(false),
      // The bar grows from the middle.
      Positioned(
        left: 108,
        right: 108,
        top: scoreTop + 12,
        height: 16,
        child: Transform.scale(
          scaleX: grow,
          child: Opacity(
            opacity: math.min(1, grow * 4),
            child: CustomPaint(
              painter: _BarPainter(mineColor, theirColor, tip),
            ),
          ),
        ),
      ),
      score(true),
      score(false),
      for (var i = 0; i < 7; i++)
        if (away < 1) place(i),
      ...flights(),
      // VS: the hit of the opening, and of a week I won.
      if (won)
        Positioned.fromRect(
          rect: Rect.fromCenter(center: vsAt, width: 320, height: 320),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ShockRing(
                t: f.line(open ? _vs : _end, 460),
                color: look.reward,
                radius: 150,
              ),
              Burst(
                t: f.line(open ? _vs : _end, 700),
                kind: BurstKind.sparks,
                colors: [look.reward, _white],
                count: 30,
                reach: 150,
              ),
            ],
          ),
        ),
      Positioned.fromRect(
        rect: Rect.fromCenter(center: vsAt, width: 120, height: 60),
        child: Center(
          child: posterSlam(
            f,
            open ? _vs : -1000,
            poster
                ? PosterWords.one('VS', PosterInk.gold, size: 40)
                : feelGold(look, 'VS', 34),
          ),
        ),
      ),
      if (open)
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Transform.translate(
            offset: Offset(0, tabsTall * (1 - f.at(_tabs, 300, Fx.out))),
            child: poster
                ? posterTabs(look, f.inset.bottom)
                : FeelTabs(look: look, bottom: f.inset.bottom),
          ),
        ),
      ...results,
    ],
  );
}

/// The two sides as light over what is behind: mine from the left, theirs
/// from the right, to a seam at [seam] of the width. [hole] stays clear.
class _WashPainter extends CustomPainter {
  const _WashPainter(
    this.mine,
    this.theirs,
    this.seam,
    this.strength,
    this.hole,
  );

  final Color mine, theirs;
  final double seam, strength;
  final RRect? hole;

  @override
  void paint(Canvas canvas, Size size) {
    if (strength <= 0) return;
    final all = Offset.zero & size;
    final at = seam.clamp(0.02, 0.98);
    canvas
      ..saveLayer(all, Paint())
      ..drawRect(
        all,
        Paint()
          ..shader = LinearGradient(
            colors: [
              mine.withValues(alpha: strength),
              mine.withValues(alpha: strength * 0.3),
              theirs.withValues(alpha: strength * 0.3),
              theirs.withValues(alpha: strength),
            ],
            stops: [0, math.max(0.01, at - 0.14), math.min(0.99, at + 0.14), 1],
          ).createShader(all),
      );
    // The light starts under the place of the 3D pair, with a soft edge.
    if (hole case final hole?) {
      canvas.drawRect(
        all,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: const [Color(0x00ffffff), _white],
            stops: [
              (hole.bottom - 12) / size.height,
              (hole.bottom + 70) / size.height,
            ],
          ).createShader(all),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WashPainter old) =>
      old.seam != seam || old.strength != strength || old.hole != hole;
}

/// The scorebar: my colour from the left to [tip] of the width, theirs
/// from there, and a white mark where they meet.
class _BarPainter extends CustomPainter {
  const _BarPainter(this.mine, this.theirs, this.tip);

  final Color mine, theirs;
  final double tip;

  @override
  void paint(Canvas canvas, Size size) {
    final all = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    final x = size.width * tip;
    canvas
      ..drawRRect(all.inflate(2), Paint()..color = const Color(0xcc0b1030))
      ..save()
      ..clipRRect(all)
      ..drawRect(Rect.fromLTRB(0, 0, x, size.height), Paint()..color = mine)
      ..drawRect(
        Rect.fromLTRB(x, 0, size.width, size.height),
        Paint()..color = theirs,
      )
      ..drawRect(
        Rect.fromLTRB(0, 0, size.width, size.height * 0.4),
        Paint()..color = const Color(0x40ffffff),
      )
      ..restore()
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x, size.height / 2),
            width: 6,
            height: size.height + 8,
          ),
          const Radius.circular(3),
        ),
        Paint()..color = _white,
      );
  }

  @override
  bool shouldRepaint(_BarPainter old) => old.tip != tip;
}
