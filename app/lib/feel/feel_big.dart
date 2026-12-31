// "A city scores big": one of my cities gets a big hit of weather, on
// This week. The small everyday version is "The first point".
//
// Anticipation: the city's place lights and the others step back, its toy
// goes onto a stage, and the weather builds over it. The hit, at the
// contact of the 3D take: the weather comes down on the toy, and the
// points slam out of the city. Follow-through: gold chips fly to my score,
// the score counts up, and I take the lead.
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../game/design/design.dart';
import '../globe/cast.dart';
import 'feel_fx.dart';
import 'feel_look.dart';
import 'feel_moment.dart';
import 'feel_parts.dart';
import 'feel_poster.dart';
import 'feel_screens.dart';
import 'feel_table.dart';

const _white = Color(0xffffffff);

/// The weather of a big score: its word, the place of the lineup and the
/// city that scores, the picture of what comes down, its colour, and how
/// many of the toy's heights the 3D take needs over the toy's feet.
enum BigWeather {
  snow('SNOW', 0, CastModel.snowDump, FeelWeather.snow, 2.51),
  rain('RAIN', 1, CastModel.rainBurst, FeelWeather.rain, 2.04),
  heat('HEAT', 2, CastModel.heatShimmer, FeelWeather.temp, 1.6),
  cold('COLD', 2, CastModel.coldSnap, Color(0xffbfe9ff), 1.3);

  const BigWeather(this.word, this.row, this.prop, this.color, this.reach);

  final String word;
  final int row;
  final CastModel prop;
  final Color color;
  final double reach;

  /// The city that scores.
  String get city => FeelSample.games[row].$1;

  /// The 3D take of the city's toy, and the idle of that toy.
  String get take => 'big${name[0].toUpperCase()}${name.substring(1)}City';
  String get idle => 'idle${city.replaceAll(' ', '')}';
}

/// What the city scores, and the two scores before it: I am behind, and
/// the hit takes me past them.
const _gain = 12.4, _before = 92.1, _theirs = 98.7;

/// The clock of the scene, in milliseconds: the place lights, the toy
/// goes to the stage, the weather builds, what comes down starts, the
/// hit, the first chip leaves, the chip that takes the lead lands.
const _light = 150.0, _out = 260.0, _build = 450.0, _fall = 825.0;
const _hit = 1300.0, _leave = 1650.0, _flip = 2130.0;
const _chips = 6;

/// When chip [i] leaves the number, and when it lands on my score.
double _leaves(int i) => _leave + 60 * i;
double _lands(int i) => _leaves(i) + 300;

/// A part of any size with its middle on [centre].
Widget _mid(Offset centre, Widget child) => Positioned(
  left: centre.dx,
  top: centre.dy,
  child: FractionalTranslation(
    translation: const Offset(-0.5, -0.5),
    child: child,
  ),
);

Widget _box(Offset centre, Size size, Widget child) => Positioned.fromRect(
  rect: Rect.fromCenter(center: centre, width: size.width, height: size.height),
  child: child,
);

/// One of my cities scores big. See the top of this file.
Widget sceneBigScore(MomentFrame f, BigWeather weather) {
  final look = f.look;
  final poster = look.layout == FeelLayout.poster;
  final table = look.layout == FeelLayout.table;
  final live = f.has(FeelMomentView.hero);
  final row = weather.row;

  // ---- Where things are: the board's own measures.
  final top = poster ? f.inset.top : f.inset.top + 8;
  final headBottom = poster
      ? top + posterHeadsTall
      : top + (table ? FeelFaceOff.height : 104);
  final tabs = poster ? posterTabsTall(f.inset.bottom) : 83 + f.inset.bottom;
  const plate = 76.0;
  // The poster shows two places where three leave the stage too low.
  final places = poster && f.h - tabs - headBottom - 3 * (plate + 7) < 250
      ? 2
      : 3;
  // A weather whose place is not shown takes the last one.
  final shown = math.min(row, places - 1);
  final sheetTop = poster
      ? f.h - tabs - places * (plate + 7) - 4
      : f.h - tabs - (table ? 232 : 182);
  final pitch = poster ? plate + 7 : (table ? 70.0 : 52.0);
  final rowAt = Offset(
    poster ? 56 : (table ? 45 : 34),
    sheetTop + (poster ? plate / 2 : (table ? 45 : 36)) + pitch * shown,
  );
  final score = poster
      ? Offset(f.w / 4, top + 180)
      : (table ? Offset(84, top + 50) : Offset(60, top + 54));
  // The stage: between the scores and the places. The toy is as tall as
  // the snow's take lets it be, which needs the most room over the toy.
  final tall = ((sheetTop - headBottom - 26) / 2.6).clamp(48.0, 124.0);
  final foot = Offset(f.w * 0.27, sheetTop - 18);
  final heart = foot - Offset(0, tall * 0.5);
  final number = Offset(f.w * 0.7, foot.dy - tall * 0.86);
  final tag = Offset(f.w / 2, headBottom + 16);

  // ---- The clock.
  final lit = f.at(_light, 160);
  final build = f.line(_build, _hit - _build);
  final landed = f.ms >= _hit;
  final rest = f.at(2500, 400);
  final mood = (landed ? 1 - f.at(_hit + 250, 500) * 0.55 : build) * (1 - rest);
  final back = lit * (1 - rest);
  final away = f.at(_out, 70);
  var mine = _before;
  for (var i = 0; i < _chips; i++) {
    mine += _gain / _chips * f.at(_lands(i), 140);
  }
  final bump = [
    for (var i = 0; i < _chips; i++)
      Fx.ring(f.ms, _lands(i), 260, waves: 1).abs(),
  ].reduce(math.max);
  final points =
      FeelSample.games[row].$2 - _gain * (1 - f.at(_hit, 300, Curves.easeOut));
  final lead = f.ms >= _flip;

  // ---- The places of the lineup.
  Widget place(int i) {
    final index = i == shown ? row : i;
    final game = switch (FeelSample.games[index]) {
      final game when index == row => (
        game.$1,
        points,
        game.$3,
        game.$4,
        game.$5,
      ),
      final game => game,
    };
    final mineHere = index == row;
    final gone = mineHere ? away : 0.0;
    final child = poster
        ? SizedBox(
            height: plate,
            child: posterFaceOff(look, game, away: gone),
          )
        : (table
              ? FeelMatch(look: look, game: game, away: gone)
              : FeelGameRow(look: look, game: game, away: gone));
    if (!mineHere) return Opacity(opacity: 1 - 0.62 * back, child: child);
    // The place that scores: a rim in its weather's colour, and it jumps.
    return Transform.scale(
      scale:
          1 +
          0.05 * Fx.ring(f.ms, _light, 320, waves: 2).abs() +
          0.07 * Fx.ring(f.ms, _hit, 360, waves: 2).abs(),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(look.radius),
          border: Border.all(
            color: weather.color.withValues(alpha: back),
            width: 3,
          ),
        ),
        child: child,
      ),
    );
  }

  // ---- Under the board: the stage and what happens on it.
  final stage = <Widget>[
    // The weather's colour floods in from the top, round the toy.
    Positioned.fill(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _FloodPainter(
            weather.color,
            mood,
            0.5 * back,
            live
                ? Rect.fromLTRB(
                    foot.dx - tall * 1.05,
                    foot.dy - tall * 2.7,
                    foot.dx + tall * 1.05,
                    foot.dy + tall * 0.3,
                  )
                : null,
          ),
        ),
      ),
    ),
    // The weather gathers over the toy.
    if (build > 0 && !landed)
      Positioned.fill(
        child: IgnorePointer(
          child: CustomPaint(
            painter: _GatherPainter(
              weather,
              f.ms - _build,
              build,
              Rect.fromLTRB(0, headBottom, f.w, foot.dy),
              heart,
            ),
          ),
        ),
      ),
    // A pool of the weather's light under the toy.
    _box(
      foot + const Offset(0, 6),
      Size(tall * 2.6, tall * 0.9),
      IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.all(
              Radius.elliptical(tall * 1.3, tall * 0.45),
            ),
            gradient: RadialGradient(
              colors: [
                weather.color.withValues(
                  alpha: (0.25 + 0.45 * mood) * f.at(_out, 200),
                ),
                weather.color.withValues(alpha: 0),
              ],
            ),
          ),
        ),
      ),
    ),
    if (!live) ..._pictures(f, weather, foot, tall, rowAt, poster),
    if (live)
      Positioned(
        left: foot.dx - tall / 2,
        top: foot.dy - tall,
        width: tall,
        height: tall,
        child: f.spot(FeelMomentView.hero, tall),
      ),
    // The hit: the weather flies off the toy, and a ring on the ground.
    _box(
      heart,
      Size.square(f.w * 1.2),
      Burst(
        t: f.line(_hit, 950),
        kind: BurstKind.snow,
        colors: [weather.color, _white],
        count: 70,
        reach: 190,
      ),
    ),
    _box(
      foot,
      Size(tall * 4.4, tall * 1.6),
      Stack(
        fit: StackFit.expand,
        children: [
          ShockRing(
            t: f.line(_hit, 440),
            color: weather.color,
            radius: tall * 2,
            flat: 0.3,
          ),
          Burst(
            t: f.line(_hit, 520),
            kind: BurstKind.dust,
            colors: const [_white, Color(0xffbfe9ff)],
            count: 18,
            reach: tall * 1.5,
          ),
        ],
      ),
    ),
  ];

  // ---- Over the board: the points, the chips, and the lead.
  final slam = f.line(_hit, 220);
  final spent = f.at(_leave, 360, Curves.easeIn);
  final over = <Widget>[
    if (landed && spent < 1)
      _mid(
        Offset.lerp(heart, number, Fx.out.transform(slam))!,
        Opacity(
          opacity: math.min(1, slam * 6) * (1 - spent),
          child: Transform.rotate(
            angle: -0.07,
            child: Transform.scale(
              scale:
                  (0.3 +
                      0.7 * Fx.overshoot.transform(slam) +
                      0.1 * Fx.ring(f.ms, _hit + 220, 300, waves: 2)) *
                  (1 - 0.5 * spent),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  feelGold(look, '+${_gain.toStringAsFixed(1)}', 68),
                  const SizedBox(height: 2),
                  Opacity(
                    opacity: f.at(_hit + 200, 160),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        poster
                            ? posterChip(weather.word, weather.color)
                            : FeelTag(
                                weather.word,
                                look: look,
                                color: weather.color,
                              ),
                        const SizedBox(width: 6),
                        Text(
                          weather.city,
                          style: poster
                              ? posterPlain(15)
                              : FeelType.name(look).copyWith(fontSize: 15),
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
    // The chips: gold, from the points to my score, each in its own arc.
    Positioned.fill(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _ChipsPainter(f.ms, number, score, look.reward),
        ),
      ),
    ),
    for (var i = 0; i < _chips; i++)
      _box(
        score,
        const Size(200, 150),
        Burst(
          t: f.line(_lands(i), 420),
          kind: BurstKind.sparks,
          colors: [look.reward, _white],
          count: 9,
          reach: 70,
          seed: 3 + i,
        ),
      ),
    // I take the lead.
    _box(
      tag,
      const Size(300, 200),
      Stack(
        fit: StackFit.expand,
        children: [
          ShockRing(t: f.line(_flip, 420), color: look.reward, radius: 110),
          Burst(
            t: f.line(_flip, 900),
            colors: [look.reward, _white, look.accentTop],
            count: 34,
            reach: 130,
          ),
        ],
      ),
    ),
    if (lead)
      _mid(
        tag,
        f.pop(
          _flip,
          Transform.rotate(
            angle: -0.05,
            child: poster
                ? posterChip('YOU LEAD', look.reward, size: 17)
                : Transform.scale(
                    scale: 1.7,
                    child: FeelTag('YOU LEAD', look: look, color: look.reward),
                  ),
          ),
          length: 260,
        ),
      ),
  ];

  if (poster) {
    final open = Fx.ease(f.ms, _light, _out + 70, Fx.overshoot);
    final up = f.at(_fall - 180, 220) - f.at(2400, 320);
    return Stack(
      fit: StackFit.expand,
      children: [
        PosterSky(
          horizon: (foot.dy - tall * 0.2) / f.h,
          // The window opens as the model comes, and it is high only
          // while the weather is over the toy.
          window: live
              ? Rect.fromLTRB(
                  foot.dx - tall * 0.98 * open,
                  foot.dy - tall * (1.22 + 1.4 * up) * open,
                  foot.dx + tall * 0.98 * open,
                  foot.dy + tall * 0.22 * open,
                )
              : null,
        ),
        PosterRays(
          centre: heart,
          color: weather.color,
          strength: (0.3 + 0.7 * mood) * f.at(_out, 200),
          grow: landed
              ? 0.6 + 0.4 * Fx.ease(f.ms, _hit, _hit + 260, Fx.overshoot)
              : 0.6,
          turn: f.ms / 40000,
          inner: live ? tall * 2.7 : 0,
        ),
        ...stage,
        // The heads, on the split, down to where the stage starts.
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: headBottom,
          child: ClipRect(
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Color(0xb3ffffff), width: 3),
                ),
              ),
              child: OverflowBox(
                alignment: Alignment.topCenter,
                maxHeight: f.h,
                child: SizedBox(
                  height: f.h,
                  child: PosterSplit(Offset(f.w / 2, top + 84)),
                ),
              ),
            ),
          ),
        ),
        ...posterHeads(look, f.w, top, mine: mine, theirs: _theirs, bump: bump),
        for (var i = 0; i < places; i++)
          Positioned(
            left: 12,
            right: 12,
            top: sheetTop + pitch * i,
            child: place(i),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Opacity(
            opacity: 1 - 0.5 * back,
            child: posterTabs(look, f.inset.bottom),
          ),
        ),
        ...over,
      ],
    );
  }
  return Stack(
    fit: StackFit.expand,
    children: [
      // With the 3D toy the live globe is behind the board.
      if (!f.live) const FeelBackdrop(rise: 0.4, scale: 1.7),
      ...stage,
      Column(
        children: [
          SizedBox(height: top),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: table
                ? FeelFaceOff(
                    look: look,
                    mine: mine,
                    theirs: _theirs,
                    bump: bump,
                  )
                : FeelScore(
                    look: look,
                    mine: mine,
                    theirs: _theirs,
                    bump: bump,
                  ),
          ),
          const Spacer(),
          FeelPanel(
            look: look,
            sheet: true,
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
            child: Column(
              children: [
                for (var i = 0; i < places; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: place(i),
                  ),
              ],
            ),
          ),
          FeelTabs(look: look, bottom: f.inset.bottom),
        ],
      ),
      ...over,
    ],
  );
}

/// The pictures that stand in for the 3D take: the toy leaves its place
/// for the stage, looks up as the weather builds, and what comes down
/// lands on it (the hit), sits, and lifts off again.
List<Widget> _pictures(
  MomentFrame f,
  BigWeather weather,
  Offset foot,
  double tall,
  Offset rowAt,
  bool poster,
) {
  final look = f.look;
  final fly = Fx.ease(f.ms, _out, _out + 260, Curves.easeInOut);
  final flying = f.ms >= _out && fly < 1;
  final (wide, high) = Fx.squash(f.ms, _hit, amount: 0.34, length: 520);
  // It gets low and shakes a little before the hit.
  final dread = f.ms < _hit ? f.at(1000, 300, Curves.easeIn) : 0.0;
  final (lx, ly) = Fx.squash(f.ms, _out + 260, amount: 0.2, length: 300);
  final small = poster ? 56.0 : 44.0;
  // What comes down: it pops in over the stage, falls, and sits on the
  // toy. Then it lifts off.
  final drop = Fx.ease(f.ms, _fall + 90, _hit, Fx.fall);
  final off = f.at(2000, 300, Curves.easeIn);
  final cloud = tall * 1.2;
  final stand = tall * 1.25;
  return [
    if (f.ms >= _out)
      if (poster)
        Positioned(
          left: foot.dx - stand / 2,
          top: PosterStand.top(foot.dy, stand, 0),
          child: f.pop(
            _out,
            PosterStand(
              width: stand,
              size: 0,
              rim: weather.color,
              lit: f.at(_out + 260, 160),
            ),
          ),
        )
      else
        Positioned(
          left: foot.dx - stand * 0.55,
          top: foot.dy - stand * 0.88,
          child: f.pop(
            _out,
            FeelStand(
              look: look,
              size: stand,
              lit: f.ms >= _out + 260,
              child: const SizedBox.shrink(),
            ),
          ),
        ),
    if (flying)
      _mid(
        Offset.lerp(rowAt, foot - Offset(0, tall * 0.4), fly)! +
            Offset(0, -70 * math.sin(fly * math.pi)),
        Transform.rotate(
          angle: -0.5 * math.sin(fly * math.pi),
          child: CityToy(weather.city, size: small + (tall - small) * fly),
        ),
      ),
    if (f.ms >= _out && !flying)
      Positioned(
        left: foot.dx - tall / 2 + 1.6 * dread * math.sin(f.ms / 23),
        top: foot.dy - tall * 0.9,
        child: Squash(
          x: (f.ms < _hit ? lx : wide) + 0.05 * dread,
          y: (f.ms < _hit ? ly : high) - 0.08 * dread,
          child: CityToy(weather.city, size: tall),
        ),
      ),
    if (f.ms >= _fall && off < 1)
      Positioned(
        left: foot.dx - cloud / 2,
        top:
            foot.dy -
            tall * 2.55 +
            (tall * 2.55 - tall * 0.78 - cloud * 0.62) * drop -
            tall * 0.9 * off +
            (f.ms >= _hit ? tall * 0.1 * (high - 1) * 3 : 0),
        child: Opacity(
          opacity: 1 - off,
          child: f.pop(
            _fall,
            Squash(
              x: f.ms < _hit ? 0.94 + 0.06 * (1 - drop) : wide,
              y: f.ms < _hit ? 1.06 - 0.06 * (1 - drop) : high,
              child: CastArt(weather.prop, size: cloud),
            ),
            length: 160,
          ),
        ),
      ),
  ];
}

/// The points that slam out of the city: big, gold, with an edge under
/// them, in the look's own lettering.
Widget feelGold(FeelLook look, String text, double size) {
  if (look.layout == FeelLayout.poster) {
    return PosterWords.one(text, PosterInk.gold, size: size);
  }
  final style = FeelType.number(look, size).copyWith(color: look.reward);
  Paint line(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeJoin = StrokeJoin.round
    ..color = color;
  final dark = look.depth == FeelDepth.sticker
      ? look.outline
      : const Color(0xff1a1204);
  return Stack(
    children: [
      Transform.translate(
        offset: Offset(0, size * 0.08),
        child: Text(
          text,
          style: style.copyWith(foreground: line(dark, size * 0.2)),
        ),
      ),
      Text(text, style: style.copyWith(foreground: line(dark, size * 0.2))),
      Transform.translate(
        offset: Offset(0, size * 0.06),
        child: Text(text, style: style.copyWith(color: look.rewardLip)),
      ),
      Text(text, style: style),
    ],
  );
}

/// The weather's colour over the screen, from the top, and a shade: both
/// leave the place of the toy clear, where a 3D model may stand.
class _FloodPainter extends CustomPainter {
  const _FloodPainter(this.color, this.flood, this.shade, this.clear);

  final Color color;
  final double flood, shade;
  final Rect? clear;

  @override
  void paint(Canvas canvas, Size size) {
    if (flood <= 0 && shade <= 0) return;
    final all = Offset.zero & size;
    // Round the toy's place: clear in it, full a little way out.
    final hole = RadialGradient(
      colors: const [Color(0x00ffffff), _white],
      stops: const [0.5, 1],
    ).createShader(Rect.fromCircle(center: Offset.zero, radius: 1.8));
    canvas.saveLayer(all, Paint());
    if (shade > 0) {
      canvas.drawRect(all, Paint()..color = Color.fromRGBO(4, 6, 24, shade));
    }
    if (flood > 0) {
      canvas.drawRect(
        all,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: 0.62 * flood),
              color.withValues(alpha: 0.16 * flood),
            ],
            stops: [0, 0.35 + 0.65 * flood],
          ).createShader(all),
      );
    }
    if (clear case final clear?) {
      canvas
        ..translate(clear.center.dx, clear.center.dy)
        ..scale(clear.width / 2, clear.height / 2)
        ..drawRect(
          Rect.fromCircle(center: Offset.zero, radius: 40),
          Paint()
            ..shader = hole
            ..blendMode = BlendMode.dstIn,
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FloodPainter old) =>
      old.flood != flood ||
      old.shade != shade ||
      old.clear != clear ||
      old.color != color;
}

/// The weather gathers: flakes, drops, sparks of heat or shards of ice
/// come from the edges of [field] to the toy at [to], more and more.
class _GatherPainter extends CustomPainter {
  const _GatherPainter(this.weather, this.ms, this.build, this.field, this.to);

  final BigWeather weather;
  final double ms, build;
  final Rect field;
  final Offset to;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(17);
    final paint = Paint()..strokeCap = StrokeCap.round;
    const count = 54;
    for (var i = 0; i < count; i++) {
      final x = field.left + random.nextDouble() * field.width;
      final period = 420 + random.nextDouble() * 380;
      final phase = random.nextDouble();
      final big = 0.7 + random.nextDouble() * 0.9;
      final aim = to + Offset((random.nextDouble() - 0.5) * 70, -20);
      // More of them as the weather builds.
      if (i / count > build * 1.15) continue;
      final p = (ms / period + phase) % 1;
      // Heat comes up from the ground. The others come down.
      final from = Offset(
        x,
        weather == BigWeather.heat ? field.bottom : field.top - 10,
      );
      final at =
          Offset.lerp(from, aim, math.pow(p, 1.4).toDouble())! +
          Offset(math.sin(p * 7 + i) * 9 * (1 - p), 0);
      final alpha = math.sin(p * math.pi).clamp(0.0, 1.0) * 0.95;
      paint.color = (i.isEven ? _white : weather.color).withValues(
        alpha: alpha,
      );
      switch (weather) {
        case BigWeather.snow:
          canvas.drawCircle(at, 2.6 * big, paint);
        case BigWeather.rain:
          final way = (aim - from) / (aim - from).distance;
          canvas.drawLine(
            at,
            at + way * 13 * big,
            paint..strokeWidth = 2.6 * big,
          );
        case BigWeather.heat:
          canvas.drawOval(
            Rect.fromCenter(center: at, width: 5 * big, height: 9 * big),
            paint,
          );
        case BigWeather.cold:
          canvas
            ..save()
            ..translate(at.dx, at.dy)
            ..rotate(math.pi / 4 + p * 3)
            ..drawRect(
              Rect.fromCenter(
                center: Offset.zero,
                width: 5.5 * big,
                height: 5.5 * big,
              ),
              paint,
            )
            ..restore();
      }
    }
  }

  @override
  bool shouldRepaint(_GatherPainter old) => old.ms != ms;
}

/// The gold chips on their way from the points to my score: each in an
/// arc of its own, with a short tail.
class _ChipsPainter extends CustomPainter {
  const _ChipsPainter(this.ms, this.from, this.to, this.gold);

  final double ms;
  final Offset from, to;
  final Color gold;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < _chips; i++) {
      final t = Fx.span(ms, _leaves(i), _lands(i));
      if (t <= 0 || t >= 1) continue;
      // Out to the side first, then fast into the score.
      Offset at(double t) {
        final way = Curves.easeIn.transform(t);
        final side = math.sin(t * math.pi) * (40 + 14 * (i % 3));
        return Offset.lerp(from + Offset((i - 2.5) * 16, 8), to, way)! +
            Offset(-side * 0.5, -side);
      }

      for (final (back, alpha) in const [(0.12, 0.25), (0.06, 0.5)]) {
        canvas.drawCircle(
          at(math.max(0, t - back)),
          7,
          Paint()..color = gold.withValues(alpha: alpha),
        );
      }
      final c = at(t);
      canvas
        ..drawCircle(
          c + const Offset(0, 2),
          10,
          Paint()..color = const Color(0xff8a5a00),
        )
        ..drawCircle(c, 10, Paint()..color = gold)
        ..drawCircle(
          c - const Offset(0, 2.5),
          6,
          Paint()..color = const Color(0x99ffffff),
        )
        ..drawCircle(c, 5.5, Paint()..color = gold);
    }
  }

  @override
  bool shouldRepaint(_ChipsPainter old) => old.ms != ms;
}
