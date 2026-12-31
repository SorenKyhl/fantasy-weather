// Direction D, Poster: the screens in the language of the store posters.
//
// The rules of the look:
// 1. The stage is a night sky: one colour band, stars, and rays of light
//    behind the hero. Words stand on the sky, not in a box.
// 2. A headline is chunky lettering in two colours: white, and teal or
//    gold. It has a lighter top, a darker lower edge and a dark outline.
// 3. A thing you own stands on a round stand with a bright rim and a glow
//    under it. A stand lights up when its toy lands.
// 4. A matchup is a split: yours cool and blue, theirs warm and pink,
//    with a wavy seam and a gold VS.
// 5. A number is white and big, on the sky or on a dark plate.
// 6. A button is a glossy pill on a lip. Teal is the action, gold is the
//    reward.
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

import '../game/design/design.dart';
import '../globe/cast.dart';
import 'feel_fx.dart';
import 'feel_look.dart';
import 'feel_moment.dart';
import 'feel_screens.dart';
import 'feel_sound.dart';

void _nothing() {}

const _white = Color(0xffffffff);

/// The ink of every outline, and the dark of a plate.
const _night = Color(0xff080b2b);

/// Mine, and theirs: the two sides of a matchup.
const _cool = Color(0xff3aa0ff);
const _warm = Color(0xffff5a94);

/// A stand that nothing stands on yet.
const _dull = Color(0xff5b5fa6);

/// Direction D, Poster: one of the four boards.
Widget posterBoard(FeelLook look, FeelBoard board, EdgeInsets inset) =>
    LayoutBuilder(
      builder: (context, box) {
        MomentFrame frame(double ms) =>
            MomentFrame(ms: ms, look: look, size: box.biggest, inset: inset);
        return switch (board) {
          // The welcome is the launch when it is over, and the draft is
          // the pick before it starts.
          FeelBoard.welcome => posterLaunch(frame(1e9)),
          FeelBoard.draft => posterPick(frame(-1), last: false),
          FeelBoard.celebration => _celebration(look, box.biggest, inset),
          FeelBoard.week => _week(look, box.biggest, inset),
        };
      },
    );

// ---- The lettering ----------------------------------------------------------

/// The colours of the poster lettering.
enum PosterInk {
  white(Color(0xffffffff), Color(0xffdde9ff), Color(0xff8fb2f2)),
  teal(Color(0xffa8fff2), Color(0xff19e0c9), Color(0xff089384)),
  gold(Color(0xffffee99), Color(0xffffb81f), Color(0xffd96a00)),
  pink(Color(0xffffc2d8), Color(0xffff5a94), Color(0xffb81d63));

  const PosterInk(this.top, this.face, this.edge);

  /// The light at the top of a letter, its face, and its lower edge.
  final Color top, face, edge;
}

/// Chunky lettering: each line is one or more runs of one colour. A
/// letter has a face that is lighter at the top, a darker lower edge and
/// a dark outline that is thick under it. Drawn once and kept: a headline
/// that moves is moved as a picture.
class PosterWords extends StatelessWidget {
  const PosterWords(
    this.lines, {
    super.key,
    this.size = 44,
    this.sizes,
    this.depth = 1,
    this.start = false,
  });

  /// One line in one colour.
  PosterWords.one(
    String text,
    PosterInk ink, {
    super.key,
    this.size = 44,
    this.depth = 1,
    this.start = false,
  }) : lines = [
         [(text, ink)],
       ],
       sizes = null;

  final List<List<(String, PosterInk)>> lines;

  /// The size of every line, or with [sizes] of each line.
  final double size;
  final List<double>? sizes;

  /// How thick the lower edge and the outline are: 1 for a headline, less
  /// for small words.
  final double depth;

  /// True where the lines start at the left. They are centred otherwise.
  final bool start;

  @override
  Widget build(BuildContext context) {
    final lettering = _Lettering.of(this);
    return Semantics(
      label: [
        for (final line in lines) [for (final run in line) run.$1].join(),
      ].join(' '),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: start ? Alignment.centerLeft : Alignment.center,
        child: RepaintBoundary(
          child: CustomPaint(
            size: lettering.size,
            painter: _LetteringPainter(lettering),
          ),
        ),
      ),
    );
  }
}

/// The laid-out layers of one [PosterWords]. Kept by what it says, so a
/// scene that builds every frame lays its words out once.
class _Lettering {
  _Lettering._(PosterWords words) {
    var y = 0.0;
    var wide = 0.0;
    var pad = 0.0;
    var last = words.size;
    for (final (i, line) in words.lines.indexed) {
      final s = words.sizes?[i] ?? words.size;
      last = s;
      final d = words.depth;
      final style = TextStyle(
        fontFamily: 'Nunito',
        fontSize: s,
        height: 1,
        fontVariations: const [FontVariation.weight(1000)],
        letterSpacing: 0.012 * s,
      );
      TextPainter make(String text, Paint paint) => TextPainter(
        text: TextSpan(
          text: text,
          style: style.copyWith(foreground: paint),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final runs = <_Run>[];
      var x = 0.0;
      for (final (text, ink) in line) {
        final light = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [ink.top, ink.face],
          stops: const [0.28, 0.72],
        ).createShader(Rect.fromLTWH(0, 0, 10, s));
        final outline = make(
          text,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = s * (0.1 + 0.1 * d)
            ..strokeJoin = StrokeJoin.round
            ..color = _night,
        );
        runs.add(
          _Run(
            x,
            outline,
            make(text, Paint()..color = ink.edge),
            make(text, Paint()..shader = light),
            make(
              text,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = s * 0.035
                ..strokeJoin = StrokeJoin.round
                ..shader = light,
            ),
          ),
        );
        x += outline.width;
      }
      _lines.add(_Line(y, x, s, runs));
      wide = math.max(wide, x);
      pad = math.max(pad, s * 0.16);
      y += s * 0.98;
    }
    for (final line in _lines) {
      line.x = pad + (words.start ? 0 : (wide - line.width) / 2);
    }
    _top = last * 0.08;
    _depth = words.depth;
    size = Size(wide + 2 * pad, y + _top + last * (0.1 + 0.16 * words.depth));
  }

  static final _kept = <String, _Lettering>{};

  factory _Lettering.of(PosterWords words) {
    final key =
        '${words.lines}|${words.size}|${words.sizes}|${words.depth}|'
        '${words.start}';
    if (_kept.length > 160) _kept.clear();
    return _kept.putIfAbsent(key, () => _Lettering._(words));
  }

  final _lines = <_Line>[];
  late final double _top, _depth;
  late final Size size;

  void paint(Canvas canvas) {
    // Every outline first: the outline of one letter never lies on the
    // face of the next.
    for (final pass in const [2, 1, 0, -1, -2]) {
      for (final line in _lines) {
        final s = line.size;
        final edge = s * 0.055 * _depth;
        for (final run in line.runs) {
          final at = Offset(line.x + run.x, _top + line.y);
          switch (pass) {
            case 2:
              run.outline.paint(canvas, at + Offset(0, edge + s * 0.07));
            case 1:
              run.outline.paint(canvas, at + Offset(0, edge));
            case 0:
              run.outline.paint(canvas, at);
            case -1:
              run.edge.paint(canvas, at + Offset(0, edge));
            default:
              // The light on a face is its line's own: the canvas moves
              // to the line, and the shader with it.
              canvas
                ..save()
                ..translate(at.dx, at.dy);
              run.stroke.paint(canvas, Offset.zero);
              run.face.paint(canvas, Offset.zero);
              canvas.restore();
          }
        }
      }
    }
  }
}

class _Line {
  _Line(this.y, this.width, this.size, this.runs);

  final double y, width, size;
  final List<_Run> runs;
  double x = 0;
}

class _Run {
  const _Run(this.x, this.outline, this.edge, this.face, this.stroke);

  final double x;
  final TextPainter outline, edge, face, stroke;
}

class _LetteringPainter extends CustomPainter {
  const _LetteringPainter(this.lettering);

  final _Lettering lettering;

  @override
  void paint(Canvas canvas, Size size) => lettering.paint(canvas);

  @override
  bool shouldRepaint(_LetteringPainter old) => old.lettering != lettering;
}

/// Plain words on the sky: white, heavy, with a hard dark shadow that
/// keeps them readable on any colour.
TextStyle _plain(double size, {Color color = _white, double weight = 900}) =>
    TextStyle(
      fontFamily: 'Nunito',
      fontSize: size,
      height: 1.1,
      color: color,
      fontVariations: [FontVariation.weight(weight)],
      decoration: TextDecoration.none,
      shadows: const [Shadow(color: Color(0xcc080b2b), offset: Offset(0, 1.5))],
    );

/// Words in capitals on a pill with a lip: a count, a weather, a lead.
Widget _chip(String text, Color fill, {double size = 12}) => DecoratedBox(
  decoration: BoxDecoration(
    color: Color.lerp(fill, _night, 0.45),
    borderRadius: BorderRadius.circular(size),
    border: Border.all(color: _night, width: 2),
  ),
  child: Padding(
    padding: const EdgeInsets.only(bottom: 2.5),
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(fill, _white, 0.45)!, fill],
          stops: const [0, 0.7],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: size * 0.8,
          vertical: size * 0.2,
        ),
        child: Text(
          text,
          maxLines: 1,
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: size,
            height: 1.15,
            color: _night,
            letterSpacing: 0.5,
            fontVariations: const [FontVariation.weight(1000)],
            decoration: TextDecoration.none,
          ),
        ),
      ),
    ),
  ),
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

// ---- The sky, the rays, the stand, the button -------------------------------

/// Which sky a screen has.
enum PosterTone {
  /// Night over a teal band: the welcome.
  teal([
    Color(0xff070a2a),
    Color(0xff0d2668),
    Color(0xff0f7f96),
    Color(0xff35208f),
    Color(0xff140f4c),
  ], Color(0xff3dffd2)),

  /// Night over a violet and magenta band: the draft.
  violet([
    Color(0xff080a2e),
    Color(0xff1d1a7a),
    Color(0xff6a2cc0),
    Color(0xff8d2aa6),
    Color(0xff1a1158),
  ], Color(0xffff7ad9)),

  /// Night over a warm band: a reward.
  gold([
    Color(0xff0a0a30),
    Color(0xff2a1a80),
    Color(0xff7a2fb4),
    Color(0xffc24a8a),
    Color(0xff22135c),
  ], Color(0xffffc86a));

  const PosterTone(this.sky, this.band);

  final List<Color> sky;

  /// The aurora that crosses the sky.
  final Color band;
}

/// The stage of a screen: a night sky with one colour band, an aurora and
/// stars. It is drawn once, and again only when [window] changes: the
/// round place where a 3D model stands over the live globe. The sky is
/// cut out there, with a rim of light.
class PosterSky extends StatelessWidget {
  const PosterSky({
    super.key,
    this.tone = PosterTone.teal,
    this.horizon = 0.56,
    this.window,
  });

  final PosterTone tone;

  /// Where the colour band is brightest, as a share of the height.
  final double horizon;
  final Rect? window;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.infinite,
      painter: _SkyPainter(tone, horizon, window),
    ),
  );
}

class _SkyPainter extends CustomPainter {
  const _SkyPainter(this.tone, this.horizon, this.window);

  final PosterTone tone;
  final double horizon;
  final Rect? window;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    final window = switch (this.window) {
      final window? when window.width > 2 => window,
      _ => null,
    };
    if (window != null) {
      canvas
        ..save()
        ..clipPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(all)
            ..addOval(window),
        );
    }
    canvas.drawRect(
      all,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: tone.sky,
          stops: [0, horizon * 0.5, horizon, horizon + 0.2, 1],
        ).createShader(all),
    );
    // The glow on the horizon.
    final glow = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * horizon),
      width: size.width * 1.9,
      height: size.height * 0.5,
    );
    canvas.drawOval(
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: [
            tone.band.withValues(alpha: 0.42),
            tone.band.withValues(alpha: 0),
          ],
        ).createShader(glow),
    );
    _aurora(canvas, size, horizon - 0.2, 0.2, tone.band, 0.34, 1.3);
    _aurora(canvas, size, horizon - 0.33, 0.13, tone.sky[2], 0.5, 4.1);
    _stars(canvas, size);
    if (tone == PosterTone.gold) _flakes(canvas, size);
    if (window != null) {
      // The window's edge: a rim of light and a glow round it, as round
      // the planet. Nothing is drawn in the window.
      final ring = window.inflate(window.width * 0.1);
      canvas
        ..restore()
        ..drawPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addOval(ring)
            ..addOval(window),
          Paint()
            ..shader = RadialGradient(
              colors: [
                tone.band.withValues(alpha: 0.6),
                tone.band.withValues(alpha: 0),
              ],
              stops: [window.width / ring.width, 1],
            ).createShader(ring),
        )
        ..drawOval(
          window.inflate(1.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = Color.lerp(tone.band, _white, 0.45)!,
        );
    }
  }

  /// A ribbon of light across the sky: bright in its middle, clear at
  /// its edges, and wavy.
  void _aurora(
    Canvas canvas,
    Size size,
    double at,
    double thick,
    Color color,
    double alpha,
    double phase,
  ) {
    // Soft ovals of light along a wavy line: no edge anywhere.
    const count = 7;
    for (var i = 0; i < count; i++) {
      final oval = Rect.fromCenter(
        center: Offset(
          size.width * i / (count - 1),
          size.height * (at + thick * 0.4 * math.sin(i * 1.1 + phase)),
        ),
        width: size.width * 0.66,
        height: size.height * thick * 1.5,
      );
      canvas.drawOval(
        oval,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: alpha * 0.6),
              color.withValues(alpha: 0),
            ],
          ).createShader(oval),
      );
    }
  }

  /// Confetti that hangs in the sky of a reward.
  void _flakes(Canvas canvas, Size size) {
    final random = math.Random(5);
    final paint = Paint();
    const colors = [
      Color(0xffffd23d),
      Color(0xff19e0c9),
      Color(0xffff5a94),
      Color(0xff3aa0ff),
      _white,
    ];
    for (var i = 0; i < 46; i++) {
      paint.color = colors[i % colors.length].withValues(alpha: 0.9);
      canvas
        ..save()
        ..translate(
          random.nextDouble() * size.width,
          random.nextDouble() * size.height * 0.8,
        )
        ..rotate(random.nextDouble() * 6.3)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: 4 + 5 * random.nextDouble(),
              height: 4,
            ),
            const Radius.circular(1.2),
          ),
          paint,
        )
        ..restore();
    }
  }

  void _stars(Canvas canvas, Size size) {
    final random = math.Random(41);
    final paint = Paint();
    for (var i = 0; i < 110; i++) {
      final at = Offset(
        random.nextDouble() * size.width,
        math.pow(random.nextDouble(), 1.5) * size.height,
      );
      paint.color = _white.withValues(alpha: 0.25 + 0.6 * random.nextDouble());
      canvas.drawCircle(at, 0.5 + 1.1 * random.nextDouble(), paint);
    }
    // A few stars with four points, in white and in gold.
    for (var i = 0; i < 9; i++) {
      final at = Offset(
        (0.06 + 0.88 * random.nextDouble()) * size.width,
        (0.03 + 0.9 * random.nextDouble()) * size.height,
      );
      final r = 4.0 + 5 * random.nextDouble();
      paint.color = (i.isEven ? _white : const Color(0xffffe08a)).withValues(
        alpha: 0.85,
      );
      canvas.drawPath(
        Path()
          ..moveTo(at.dx, at.dy - r)
          ..quadraticBezierTo(at.dx, at.dy, at.dx + r, at.dy)
          ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy + r)
          ..quadraticBezierTo(at.dx, at.dy, at.dx - r, at.dy)
          ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy - r),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_SkyPainter old) =>
      old.tone != tone || old.horizon != horizon || old.window != window;
}

/// Rays of light behind a hero, from [centre] to the edges of the screen:
/// a few blades, wide and narrow in turn. They start [inner] points out,
/// so with a 3D model nothing lies over it.
class PosterRays extends StatelessWidget {
  const PosterRays({
    super.key,
    required this.centre,
    required this.color,
    this.strength = 1,
    this.turn = 0,
    this.inner = 0,
    this.grow = 1,
    this.reach,
  });

  final Offset centre;
  final Color color;
  final double strength, turn, inner, grow;

  /// How far a ray goes. Null goes over the whole screen.
  final double? reach;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(size: Size.infinite, painter: _PosterRaysPainter(this)),
  );
}

class _PosterRaysPainter extends CustomPainter {
  const _PosterRaysPainter(this.rays);

  final PosterRays rays;

  @override
  void paint(Canvas canvas, Size size) {
    if (rays.strength <= 0) return;
    final c = rays.centre;
    final reach = (rays.reach ?? size.longestSide * 0.95) * rays.grow;
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          rays.color.withValues(alpha: 0.46 * rays.strength),
          rays.color.withValues(alpha: 0.14 * rays.strength),
          rays.color.withValues(alpha: rays.reach == null ? 0.04 : 0),
        ],
        stops: const [0, 0.45, 1],
      ).createShader(Rect.fromCircle(center: c, radius: reach));
    const blades = 14;
    final path = Path();
    for (var i = 0; i < blades; i++) {
      final a = (i / blades + rays.turn) * math.pi * 2;
      final half = math.pi / blades * (i.isEven ? 0.62 : 0.36);
      Offset on(double angle, double r) =>
          c + Offset(math.cos(angle), math.sin(angle)) * r;
      path
        ..moveTo(on(a - half, rays.inner).dx, on(a - half, rays.inner).dy)
        ..lineTo(on(a - half, reach).dx, on(a - half, reach).dy)
        ..lineTo(on(a + half, reach).dx, on(a + half, reach).dy)
        ..lineTo(on(a + half, rays.inner).dx, on(a + half, rays.inner).dy)
        ..close();
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_PosterRaysPainter old) =>
      old.rays.turn != rays.turn ||
      old.rays.strength != rays.strength ||
      old.rays.grow != rays.grow ||
      old.rays.centre != rays.centre ||
      old.rays.inner != rays.inner ||
      old.rays.color != rays.color;
}

/// A round stand with a toy on it: a dark disc with a bright rim, a
/// thickness, and a glow under it. [lit] 0 is a stand that waits, dull
/// and without a glow.
class PosterStand extends StatelessWidget {
  const PosterStand({
    super.key,
    required this.width,
    required this.size,
    required this.rim,
    this.lit = 1,
    this.lift = 0,
    this.child,
  });

  /// The stand's width, and the size of what stands on it.
  final double width, size;
  final Color rim;
  final double lit;

  /// How far the toy is held over the stand, in points.
  final double lift;
  final Widget? child;

  /// How high the stand's own box is, and where a toy's feet are in it,
  /// from the lower edge.
  static double deep(double width) => width * 0.4;
  static double feet(double width) => width * 0.25;

  /// The top of the box of a stand whose toy has its feet at [ground].
  static double top(double ground, double width, double size) =>
      ground + feet(width) - (size + width * 0.2);

  @override
  Widget build(BuildContext context) => SizedBox(
    width: math.max(width, size),
    height: size + width * 0.2,
    child: Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.bottomCenter,
      children: [
        Positioned(
          bottom: 0,
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size(width, deep(width)),
              painter: _StandPainter(rim, lit, lift / math.max(1, size)),
            ),
          ),
        ),
        if (child case final child?)
          // The picture's feet are a little over its lower edge.
          Positioned(bottom: feet(width) - size * 0.1 + lift, child: child),
      ],
    ),
  );
}

class _StandPainter extends CustomPainter {
  const _StandPainter(this.rim, this.lit, this.lift);

  final Color rim;
  final double lit, lift;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final thick = w * 0.055;
    final disc = Rect.fromLTWH(w * 0.04, w * 0.02, w * 0.92, w * 0.27);
    final edge = Color.lerp(_dull, rim, lit)!;
    if (lit > 0) {
      final glow = Rect.fromCenter(
        center: disc.center + Offset(0, thick * 1.4),
        width: w * 1.3,
        height: w * 0.5,
      );
      canvas.drawOval(
        glow,
        Paint()
          ..shader = RadialGradient(
            colors: [
              rim.withValues(alpha: 0.6 * lit),
              rim.withValues(alpha: 0),
            ],
          ).createShader(glow),
      );
    }
    // The side of the disc, then its rim, then its dark top.
    final side = Paint()..color = Color.lerp(edge, _night, 0.5)!;
    canvas
      ..drawOval(
        disc.shift(Offset(0, thick + 1.5)).inflate(1.5),
        Paint()..color = _night,
      )
      ..drawOval(disc.shift(Offset(0, thick)), side)
      ..drawRect(
        Rect.fromLTRB(
          disc.left,
          disc.center.dy,
          disc.right,
          disc.center.dy + thick,
        ),
        side,
      )
      ..drawOval(
        disc,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(edge, _white, 0.5)!, edge],
          ).createShader(disc),
      );
    final top = Rect.fromCenter(
      center: disc.center,
      width: disc.width - w * 0.07,
      height: disc.height - w * 0.045,
    );
    canvas.drawOval(
      top,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Color.lerp(const Color(0xff2d3478), rim, 0.22 * lit)!,
            const Color(0xff12153f),
          ],
        ).createShader(top),
    );
    // The toy's shadow on the disc: smaller when the toy is held up.
    final shade = Rect.fromCenter(
      center: disc.center + Offset(0, w * 0.01),
      width: w * (0.52 - 0.5 * lift),
      height: w * (0.13 - 0.12 * lift),
    );
    canvas.drawOval(shade, Paint()..color = const Color(0x73040618));
  }

  @override
  bool shouldRepaint(_StandPainter old) =>
      old.rim != rim || old.lit != lit || old.lift != lift;
}

/// Which of a screen's actions a poster button is.
enum PosterRank {
  /// The one action: teal.
  first(Color(0xff8dfff0), Color(0xff12d6bf), Color(0xff067a70)),

  /// The other action: violet.
  second(Color(0xff8f84ff), Color(0xff5a4bd8), Color(0xff2a2188)),

  /// What a reward leads to: gold.
  reward(Color(0xffffe98a), Color(0xffffb21a), Color(0xffb85c00));

  const PosterRank(this.top, this.face, this.lip);

  final Color top, face, lip;
}

/// The poster's button: a glossy pill on a lip, with a dark outline. It
/// goes down into its lip under a finger at once, and comes back past its
/// place. The same sounds and the same touch as the lab's other buttons.
class PosterButton extends StatefulWidget {
  const PosterButton(
    this.text, {
    super.key,
    required this.onTap,
    this.rank = PosterRank.first,
    this.height = 66,
    this.down,
  });

  final String text;

  /// Null turns the button off: it stays down and dim.
  final VoidCallback? onTap;
  final PosterRank rank;
  final double height;

  /// A moment may hold the button down itself, 0 to 1.
  final double? down;

  @override
  State<PosterButton> createState() => _PosterButtonState();
}

class _PosterButtonState extends State<PosterButton>
    with SingleTickerProviderStateMixin {
  late final _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 70),
    reverseDuration: const Duration(milliseconds: 260),
  );
  bool _inside = false;
  Offset _from = Offset.zero;

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent event) {
    if (widget.onTap == null) return;
    _inside = true;
    _from = event.position;
    Haptics.play(Haptic.select);
    FeelSound.play(Sfx.tap);
    _press.forward();
  }

  void _up(PointerUpEvent event) {
    if (!_inside) return;
    _inside = false;
    _press.reverse();
    final box = context.findRenderObject()! as RenderBox;
    if (!box.size.contains(box.globalToLocal(event.position))) return;
    Haptics.play(Haptic.confirm);
    FeelSound.play(Sfx.press);
    widget.onTap?.call();
  }

  void _cancel() {
    _inside = false;
    _press.reverse();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: _down,
    onPointerUp: _up,
    onPointerMove: (event) {
      if (_inside && (event.position - _from).distance > 12) _cancel();
    },
    onPointerCancel: (_) => _cancel(),
    child: AnimatedBuilder(
      animation: _press,
      builder: (context, _) {
        final forward =
            _press.status == AnimationStatus.forward ||
            _press.status == AnimationStatus.completed;
        final own = forward
            ? Curves.easeOut.transform(_press.value)
            : 1 - Fx.overshoot.transform(1 - _press.value);
        final off = widget.onTap == null;
        final down = off ? 1.0 : (widget.down ?? own);
        const travel = 7.0;
        return Opacity(
          opacity: off ? 0.5 : 1,
          child: SizedBox(
            height: widget.height,
            width: double.infinity,
            child: CustomPaint(
              painter: _ButtonPainter(widget.rank, down, travel),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, travel + 2),
                child: Transform.translate(
                  offset: Offset(0, travel * down),
                  child: Center(
                    child: PosterWords.one(
                      widget.text,
                      PosterInk.white,
                      size: widget.height * 0.34,
                      depth: 0.45,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _ButtonPainter extends CustomPainter {
  const _ButtonPainter(this.rank, this.down, this.travel);

  final PosterRank rank;
  final double down, travel;

  @override
  void paint(Canvas canvas, Size size) {
    const line = 3.0;
    final round = Radius.circular(size.height * 0.36);
    final all = Offset.zero & size;
    final lip = Rect.fromLTRB(
      line,
      line + travel,
      size.width - line,
      size.height - line,
    );
    final face = Rect.fromLTRB(
      line,
      line + travel * down,
      size.width - line,
      size.height - line - travel + travel * down,
    );
    canvas
      // Its shadow on the sky, its outline, its lip, its face.
      ..drawRRect(
        RRect.fromRectAndRadius(all.shift(Offset(0, 6 - 3 * down)), round),
        Paint()..color = const Color(0x52040618),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(0, travel * down, size.width, size.height),
          round,
        ),
        Paint()..color = _night,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(lip, round),
        Paint()..color = rank.lip,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(face, round),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              rank.top,
              rank.face,
              Color.lerp(rank.face, rank.lip, 0.35)!,
            ],
            stops: const [0, 0.5, 1],
          ).createShader(face),
      );
    // The gloss: a band of light on the upper half of the face.
    final gloss = Rect.fromLTRB(
      face.left + 5,
      face.top + 4,
      face.right - 5,
      face.top + face.height * 0.48,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(gloss, Radius.circular(gloss.height * 0.7)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x80ffffff), Color(0x1fffffff)],
        ).createShader(gloss),
    );
  }

  @override
  bool shouldRepaint(_ButtonPainter old) =>
      old.rank != rank || old.down != down;
}

/// The Earth as a planet behind the hero: the still globe in a circle,
/// in the night's colours, with a rim of light.
class _Planet extends StatelessWidget {
  const _Planet(this.size, this.rim);

  final double size;
  final Color rim;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: rim.withValues(alpha: 0.9), width: 3),
          gradient: RadialGradient(
            colors: [
              const Color(0x4d1640c0),
              const Color(0x8c0b1466),
              rim.withValues(alpha: 0.55),
            ],
            stops: const [0.3, 0.86, 1],
          ),
        ),
        child: ClipOval(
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
  );
}

/// How wide the round window of a 3D model is, in the model's heights:
/// all of the model is in it.
const _around = 1.36;

/// [child] slams into its place and lands at [land]: it comes from big,
/// fast, and rings wide and low on the landing.
Widget _slam(MomentFrame f, double land, Widget child) {
  final t = f.line(land - 170, 170);
  if (t <= 0) return Opacity(opacity: 0, child: child);
  if (f.ms > land + 340) return child;
  final big = 1 + 0.9 * (1 - Curves.easeIn.transform(t));
  final r = Fx.ring(f.ms, land, 320, waves: 2);
  return Opacity(
    opacity: math.min(1, t * 3),
    child: Transform.scale(
      scaleX: big * (1 + 0.1 * r),
      scaleY: big * (1 - 0.1 * r),
      child: child,
    ),
  );
}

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

/// Direction D: the first launch. The night sky comes up with the planet
/// and an unlit stand. The mascot falls onto the stand (the hit): the
/// stand lights up, the rays snap on behind it, and the two lines of the
/// headline slam in. Then the three kinds of weather pop onto their
/// stands and the buttons arrive. Its last frame is the welcome board.
///
/// With the 3D mascot over the live globe, the sky leaves a round window
/// where the model stands: no planet, no stand and no ray lies over it.
/// [opened] has the sky there from the start: the title played before.
/// [window] is then the title's own window in the sky.
Widget posterLaunch(MomentFrame f, {bool opened = false, Rect? window}) {
  final look = f.look;
  const hit = 850.0;
  final bottom = f.h - f.inset.bottom;
  final linkTop = bottom - 8 - 20;
  final secondTop = linkTop - 12 - 54;
  final firstTop = secondTop - 12 - 68;
  final bodyTop = firstTop - 12 - 20;
  const kind = 74.0;
  final kindsTop = bodyTop - 14 - (kind + 34);
  final headTop = f.inset.top + 2;
  final stageTop = headTop + 104;
  // The 3D model stands in a round window of the sky, and all of it
  // must be in the window: it is a little smaller than its picture.
  final mascot = math.min(
    (kindsTop - stageTop - 40).clamp(160.0, 330.0),
    f.live ? (f.w - 24) / _around : 330.0,
  );
  final feet = Offset(f.w / 2, kindsTop - 38);
  final heart = feet - Offset(0, mascot * (f.live ? 0.5 : 0.4));
  final open = Fx.ease(f.ms, 180, 600, Fx.overshoot);
  final stand = mascot * 0.84;

  final lit = f.at(hit, 160);
  final fall = f.live ? 1.0 : Fx.ease(f.ms, 500, hit, Fx.fall);
  // The model's take starts in the air, on the screen. Its place comes
  // down from over the screen in the take's first frames.
  final above = f.live ? 370 * (1 - f.line(500, 130)) : 0.0;
  final falling = f.ms > 500 && f.ms < hit;
  final (sx, sy) = Fx.squash(f.ms, hit, amount: 0.3, length: 520);
  final dip = Fx.ring(f.ms, hit, 380, waves: 2) * 7;
  final dark = opened ? 0.0 : 1 - f.at(0, 420);

  return Stack(
    fit: StackFit.expand,
    children: [
      PosterSky(
        horizon: heart.dy / f.h,
        window:
            window ??
            (!f.live
                ? null
                : Rect.fromCircle(
                    center: heart,
                    radius: mascot * _around / 2 * open,
                  )),
      ),
      // The rays snap on at the hit: from short to the whole screen.
      PosterRays(
        centre: heart,
        color: const Color(0xff9dfff0),
        strength: lit,
        grow: 0.45 + 0.55 * Fx.ease(f.ms, hit, hit + 260, Fx.overshoot),
        turn: f.ms / 40000,
        inner: f.live ? mascot * _around / 2 : 0,
      ),
      if (!f.live) ...[
        _put(
          heart,
          mascot * 1.02,
          mascot * 1.02,
          f.pop(
            180,
            _Planet(mascot * 1.02, const Color(0xff5fe9ff)),
            length: 420,
          ),
        ),
        Positioned(
          left: (f.w - stand) / 2,
          top: PosterStand.top(feet.dy, stand, 0) + dip,
          child: f.pop(
            300,
            PosterStand(width: stand, size: 0, rim: look.accent, lit: lit),
          ),
        ),
      ],
      if (dark > 0)
        IgnorePointer(
          child: ColoredBox(color: Ink.space.withValues(alpha: dark)),
        ),
      // The landing: a ring on the stand, dust that rolls out, and sparks.
      _put(
        feet + Offset(0, dip),
        360,
        120,
        Stack(
          fit: StackFit.expand,
          children: [
            ShockRing(
              t: f.line(hit, 420),
              color: look.accentTop,
              radius: 170,
              flat: 0.3,
            ),
            Burst(
              t: f.line(hit, 520),
              kind: BurstKind.dust,
              colors: const [_white, Color(0xffbfe9ff)],
              count: 22,
              reach: 170,
            ),
          ],
        ),
      ),
      if (!f.live)
        _put(
          heart,
          f.w,
          f.w,
          Burst(
            t: f.line(hit, 620),
            kind: BurstKind.sparks,
            colors: [_white, look.reward, look.accentTop],
            count: 26,
            reach: 230,
          ),
        ),
      // The mascot: the hero, with its feet on the stand.
      Positioned(
        left: (f.w - mascot) / 2,
        top:
            feet.dy +
            (f.live ? 12 : mascot * 0.1) -
            mascot +
            dip -
            (1 - fall) * (feet.dy + mascot) -
            above,
        width: mascot,
        height: mascot,
        child: f.live
            ? f.mascot(mascot)
            : Opacity(
                opacity: f.ms < 500 ? 0 : 1,
                child: Squash(
                  x: falling ? 0.92 : sx,
                  y: falling ? 1.1 : sy,
                  child: f.mascot(mascot),
                ),
              ),
      ),
      // The headline: two lines that slam in, one after the other.
      Positioned(
        left: 14,
        right: 14,
        top: headTop,
        height: 104,
        child: Column(
          children: [
            SizedBox(
              height: 50,
              child: _slam(
                f,
                1000,
                PosterWords.one('Draft cities.', PosterInk.white, size: 46),
              ),
            ),
            SizedBox(
              height: 54,
              child: _slam(
                f,
                1080,
                PosterWords.one('Play the weather.', PosterInk.gold, size: 46),
              ),
            ),
          ],
        ),
      ),
      // The three kinds of weather, each a toy on a stand in its colour.
      for (final (i, (city, tag)) in const [
        ('Buffalo', 'SNOW'),
        ('Seattle', 'RAIN'),
        ('Phoenix', 'TEMP'),
      ].indexed)
        _put(
          Offset(f.w * (0.19 + 0.31 * i), kindsTop + (kind + 34) / 2),
          112,
          kind + 34,
          f.pop(
            1300.0 + 80 * i,
            Column(
              children: [
                PosterStand(
                  width: 96,
                  size: kind,
                  rim: FeelWeather.of(tag),
                  lit: f.at(1380.0 + 80 * i, 140),
                  child: switch (Fx.squash(
                    f.ms,
                    1380.0 + 80 * i,
                    amount: 0.18,
                  )) {
                    (final x, final y) => Squash(
                      x: x,
                      y: y,
                      child: CityToy(city, size: kind),
                    ),
                  },
                ),
                Text(
                  tag,
                  style: _plain(13, weight: 1000).copyWith(letterSpacing: 0.8),
                ),
              ],
            ),
          ),
        ),
      Positioned(
        left: 22,
        right: 22,
        top: bodyTop,
        height: 20,
        child: f.rise(
          1160,
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'Real snow, rain and temperature score points.',
              style: _plain(15, weight: 800),
            ),
          ),
        ),
      ),
      Positioned(
        left: 26,
        right: 26,
        top: firstTop,
        child: f.rise(
          1560,
          const PosterButton('Start a league', height: 68, onTap: _nothing),
        ),
      ),
      Positioned(
        left: 26,
        right: 26,
        top: secondTop,
        child: f.rise(
          1640,
          const PosterButton(
            'I have an invite code',
            rank: PosterRank.second,
            height: 54,
            onTap: _nothing,
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: linkTop,
        child: f.rise(
          1720,
          Center(
            child: Text(
              'Look around first',
              style: _plain(14, color: look.accentTop),
            ),
          ),
        ),
      ),
    ],
  );
}

// ---- The draft, the pick, and the last pick ---------------------------------

/// A city that is left: its toy on a stand in its weather's colour, what
/// it usually scores as a big white number, and its name.
Widget _cell((String, String, int) entry, Size size) {
  final (city, tag, usual) = entry;
  final toy = math.min(62.0, size.height - 40);
  return SizedBox.fromSize(
    size: size,
    child: DecoratedBox(
      // A card in its weather's colour, dark enough for a white number.
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: FeelWeather.of(tag).withValues(alpha: 0.75),
          width: 2,
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(FeelWeather.of(tag), _night, 0.5)!,
            const Color(0xf0120e44),
          ],
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 4,
            top: 2,
            child: PosterStand(
              width: toy * 1.12,
              size: toy,
              rim: FeelWeather.of(tag),
              child: CityToy(city, size: toy),
            ),
          ),
          Positioned(
            right: 9,
            top: 6,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                PosterWords.one(
                  '$usual',
                  PosterInk.white,
                  size: 34,
                  depth: 0.5,
                ),
                Text(
                  'A WEEK',
                  style: _plain(9, weight: 1000).copyWith(letterSpacing: 0.6),
                ),
              ],
            ),
          ),
          Positioned(
            left: 8,
            right: 8,
            bottom: 6,
            height: 18,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(city, maxLines: 1, style: _plain(14)),
            ),
          ),
        ],
      ),
    ),
  );
}

/// What the city on the big stand usually scores: a round dark badge with
/// a gold rim, and the number big and white on it.
Widget _badge(int usual, double size) => SizedBox.square(
  dimension: size,
  child: DecoratedBox(
    decoration: BoxDecoration(
      color: _night,
      shape: BoxShape.circle,
      border: Border.all(color: const Color(0xffffc93d), width: 3.5),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        PosterWords.one(
          '$usual',
          PosterInk.white,
          size: size * 0.5,
          depth: 0.5,
        ),
        Transform.translate(
          offset: const Offset(0, -3),
          child: Text(
            'A WEEK',
            style: _plain(
              size * 0.12,
              weight: 1000,
            ).copyWith(letterSpacing: 0.6),
          ),
        ),
      ],
    ),
  ),
);

/// Direction D: picking a city, and with [last] the last pick. The city
/// that is picked stands lifted on the big stand, with rays behind it.
/// The button goes down, the toy flies in an arc to its small stand in my
/// team (the hit): the stand lights up, rays snap on round it, and the
/// next city comes onto the big stand. On the last pick the eight toys
/// then hop in a wave, "Draft done" slams in, gold rays snap on behind
/// the mascot and every stand turns gold (the second hit). Before its
/// clock starts it is the draft board.
///
/// With the 3D mascot over the live globe the sky has a window where the
/// model stands, and no card, stand or ray lies over it.
Widget posterPick(MomentFrame f, {required bool last}) {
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
  final closing = last && f.ms >= done - 170;
  final theirs = !last && f.ms >= 1150;
  final counted = f.ms >= 860;
  final down = f.ms < 330 ? f.at(200, 70) : 1 - f.at(330, 220, Fx.overshoot);

  // The board's measures: the headline, my eight stands, the big stand,
  // the cities that are left, the button.
  const pad = 14.0;
  final top = f.inset.top + 2;
  final rowTop = top + 88;
  final seatWide = (f.w - 2 * pad) / 8;
  final seatToy = seatWide * 0.8;
  final rowBottom = rowTop + seatToy + seatWide * 0.2;
  final buttonTop = f.h - f.inset.bottom - 10 - 66;
  const cellTall = 102.0;
  final cell = Size((f.w - 2 * pad - 16) / 3, cellTall);
  final gridTop = buttonTop - 14 - 2 * cellTall - 8;
  final heroTop = rowBottom + 6;
  final nameTop = gridTop - 12 - 38;
  final toy = (nameTop - heroTop - 44).clamp(110.0, 200.0);
  final big = toy * 1.3;
  final ground = nameTop - 6 - big * 0.12;
  final heart = Offset(f.w / 2, ground - toy * 0.42);
  const held = 24.0;

  // The 3D mascot's place: over the lower cities on a pick, and in the
  // middle of the stage when the draft is done.
  final cheer = last
      ? math.min(f.live ? 270.0 : 310.0, (buttonTop - heroTop) * 0.56)
      : (f.live ? 100.0 : 116.0);
  final cheerFeet = last
      ? Offset(f.w / 2, heroTop + (buttonTop - heroTop) * 0.77)
      : Offset(f.w - pad - cell.width / 2, buttonTop - 22);
  final cheerHeart = cheerFeet - Offset(0, cheer * (f.live ? 0.5 : 0.42));
  // The window of the 3D model opens as the model comes, and on a pick
  // it shuts when the model has left.
  final open = last
      ? Fx.ease(f.ms, 760, 960, Fx.overshoot)
      : Fx.ease(f.ms, 480, 640, Fx.overshoot) - f.at(1940, 50);

  // The toy's way: off the big stand, an arc, and onto its own stand.
  final from = Offset(f.w / 2, ground - toy * 0.4 - held);
  final seat = Offset(
    pad + seatWide * (slot + 0.5),
    rowBottom - PosterStand.feet(seatWide * 0.96) - seatToy * 0.4,
  );
  final lift = f.at(330, 90);
  final fly = Fx.ease(f.ms, 400, hit, Fx.fall);
  final arc = math.sin(fly * math.pi) * -70;

  // The cities that are left, without the one on the big stand.
  // On a pick the next city comes onto the big stand. After the last
  // pick the stand stays empty, and the stage clears for the mascot.
  final next = gone && !last ? 1 : 0;
  final rest = [
    for (final (i, entry) in deck.indexed)
      if (i != next && !(gone && i == 0)) entry,
  ];
  final shown = f.live && !last ? 5 : 6;
  final dim = theirs ? 0.62 + 0.38 * (1 - f.at(1150, 300)) : 1.0;
  final leave = last ? 1 - f.at(hit + 60, 180) : 1.0;
  final lit = f.at(hit, 140);
  final gold = over ? f.at(done, 160) : 0.0;
  final rim = Color.lerp(look.accent, look.reward, gold)!;
  final onStage = deck[next];

  Widget seatAt(int i) {
    final has = i < slot || (i == slot && landed);
    Widget? child;
    if (has) {
      final plain = CityToy(FeelSample.mine[i], size: seatToy) as Widget;
      final own = i == slot
          ? switch (Fx.squash(f.ms, hit)) {
              (final x, final y) => Squash(x: x, y: y, child: plain),
            }
          : plain;
      // On the last pick the eight hop in a wave.
      child = last ? _jump(f, 900.0 + 60 * i, own) : own;
    }
    return SizedBox(
      width: seatWide,
      child: Center(
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            PosterStand(
              width: seatWide * 0.96,
              size: seatToy,
              rim: rim,
              lit: i < slot ? 1 : (i == slot ? lit : 0),
              child: child,
            ),
            if (!has)
              Positioned(
                bottom: seatWide * 0.3,
                child: Text(
                  '${i + 1}',
                  style: _plain(15, color: const Color(0xffc9c4ff)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  return Stack(
    fit: StackFit.expand,
    children: [
      PosterSky(
        tone: PosterTone.violet,
        horizon: heart.dy / f.h + 0.04,
        window: f.live
            ? Rect.fromCircle(
                center: cheerHeart,
                radius: cheer * _around / 2 * open,
              )
            : null,
      ),
      // The rays behind the city on the big stand.
      if (leave > 0)
        PosterRays(
          centre: heart,
          color: FeelWeather.of(onStage.$2),
          strength: 0.8 * leave * dim,
          turn: f.ms / 40000,
          reach: f.w * 0.62,
        ),
      // The draft is done: gold rays over the whole sky, round the mascot.
      if (over)
        PosterRays(
          centre: cheerHeart,
          color: const Color(0xffffe08a),
          strength: f.at(done, 140),
          grow: 0.45 + 0.55 * Fx.ease(f.ms, done, done + 260, Fx.overshoot),
          turn: f.ms / 40000,
          inner: f.live ? cheer * _around / 2 : 0,
        ),

      // The headline, and how far the draft is.
      Positioned(
        left: pad,
        top: top,
        child: Transform.scale(
          scale: 1 + 0.3 * Fx.ring(f.ms, 860, 360, waves: 2).abs(),
          alignment: Alignment.centerLeft,
          child: _chip(
            counted
                ? (slot == 7 ? '8 OF 8' : 'PICK ${slot + 2} OF 8')
                : 'PICK ${slot + 1} OF 8',
            look.reward,
          ),
        ),
      ),
      Positioned(
        left: pad - 6,
        right: pad,
        top: top + 26,
        height: 58,
        child: Align(
          alignment: Alignment.centerLeft,
          child: closing
              ? _slam(
                  f,
                  done,
                  const PosterWords(
                    [
                      [('Draft ', PosterInk.white), ('done', PosterInk.gold)],
                    ],
                    size: 48,
                    start: true,
                  ),
                )
              : theirs
              ? _slam(
                  f,
                  1150 + 170,
                  const PosterWords(
                    [
                      [
                        ('Heat Index ', PosterInk.pink),
                        ('picks', PosterInk.white),
                      ],
                    ],
                    size: 48,
                    start: true,
                  ),
                )
              : const PosterWords(
                  [
                    [('Your ', PosterInk.white), ('turn', PosterInk.teal)],
                  ],
                  size: 48,
                  start: true,
                ),
        ),
      ),

      // My team: eight small stands.
      Positioned(
        left: pad,
        right: pad,
        top: rowTop,
        child: Row(children: [for (var i = 0; i < 8; i++) seatAt(i)]),
      ),

      // The big stand, the city on it, its number and its name.
      if (leave > 0)
        Positioned(
          left: 0,
          right: 0,
          top: heroTop,
          height: gridTop - heroTop,
          child: Opacity(
            opacity: leave * dim,
            child: Transform.scale(
              scale: 0.8 + 0.2 * leave,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: (f.w - big) / 2,
                    top: PosterStand.top(ground, big, toy) - heroTop,
                    child: PosterStand(
                      width: big,
                      size: toy,
                      rim: FeelWeather.of(onStage.$2),
                      lift: gone ? held * f.at(520, 200) : held,
                      child: !gone
                          ? CityToy(onStage.$1, size: toy)
                          : last
                          ? null
                          : f.pop(
                              430,
                              CityToy(onStage.$1, size: toy),
                              length: 280,
                            ),
                    ),
                  ),
                  if (!gone || !last) ...[
                    Positioned(
                      left: f.w / 2 + toy * 0.34,
                      top: ground - heroTop - toy * 0.98,
                      child: Transform.rotate(
                        angle: 0.1,
                        child: f.ms < 330
                            ? _badge(onStage.$3, 84)
                            : f.pop(500, _badge(onStage.$3, 84)),
                      ),
                    ),
                    Positioned(
                      left: pad,
                      right: pad,
                      top: nameTop - heroTop,
                      height: 38,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _chip(onStage.$2, FeelWeather.of(onStage.$2)),
                          const SizedBox(width: 8),
                          Flexible(
                            child: PosterWords.one(
                              onStage.$1,
                              PosterInk.white,
                              size: 30,
                              depth: 0.7,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),

      // The cities that are left.
      if (leave > 0)
        for (final (i, entry) in rest.take(shown).indexed)
          Positioned(
            left: pad + (i % 3) * (cell.width + 8),
            top: gridTop + (i ~/ 3) * (cellTall + 8),
            child: Opacity(opacity: leave * dim, child: _cell(entry, cell)),
          ),

      // The mascot. On a pick it cheers as much as the pick is good: this
      // city is a great one. When the draft is done it is the hero, on a
      // gold stand.
      if (!last && !still)
        Positioned(
          left: cheerFeet.dx - 80,
          top: cheerFeet.dy + 12 - 190,
          width: 160,
          height: 190,
          child: ClipRect(
            child: Stack(
              alignment: Alignment.bottomCenter,
              children: [
                if (f.live)
                  f.mascot(cheer)
                else
                  Transform.translate(
                    offset: Offset(
                      0,
                      150 *
                          (1 -
                              f.at(hit + 40, 240, Fx.overshoot) +
                              f.at(1300, 220)),
                    ),
                    child: _jump(f, hit + 300, f.mascot(cheer), high: 34),
                  ),
                Burst(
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
      if (last && f.ms >= 820) ...[
        if (!f.live)
          Positioned(
            left: (f.w - cheer) / 2,
            top: PosterStand.top(cheerFeet.dy, cheer, 0),
            child: f.pop(
              820,
              PosterStand(
                width: cheer,
                size: 0,
                rim: look.reward,
                lit: f.at(done, 140),
              ),
            ),
          ),
        // It comes onto the stand, gets low while the eight hop, and
        // jumps on the hit.
        Positioned(
          left: (f.w - cheer) / 2,
          top: cheerFeet.dy + (f.live ? 12 : cheer * 0.1) - cheer,
          width: cheer,
          height: cheer,
          child: f.live
              ? f.mascot(cheer)
              : f.pop(
                  900,
                  f.ms < done
                      ? switch (Fx.ease(f.ms, 1300, done, Curves.easeInOut)) {
                          final low => Squash(
                            x: 1 + 0.09 * low,
                            y: 1 - 0.15 * low,
                            child: f.mascot(cheer),
                          ),
                        }
                      : _jump(
                          f,
                          done,
                          _jump(f, 2000, f.mascot(cheer), high: 30),
                          high: 56,
                        ),
                ),
        ),
      ],

      // The one action.
      Positioned(
        left: pad + 8,
        right: pad + 8,
        top: buttonTop,
        child: over
            ? f.pop(
                1900,
                const PosterButton(
                  'See my team',
                  rank: PosterRank.reward,
                  onTap: _nothing,
                ),
              )
            : Stack(
                alignment: Alignment.center,
                children: [
                  PosterButton(
                    theirs || landed ? 'Pick a city' : 'Pick $city',
                    onTap: landed ? null : _nothing,
                    down: still ? null : (landed ? f.at(hit, 200) : down),
                  ),
                  f.finger(140, 340),
                ],
              ),
      ),

      // The landing: rays that snap on round the stand, a ring and dust.
      _put(
        seat + Offset(0, seatToy * 0.4),
        260,
        260,
        Stack(
          fit: StackFit.expand,
          children: [
            PosterRays(
              centre: const Offset(130, 130),
              color: look.accentTop,
              strength: landed ? 1 - f.at(hit + 200, 500) : 0,
              grow: 0.4 + 0.6 * Fx.ease(f.ms, hit, hit + 200, Fx.overshoot),
              reach: 120,
            ),
            Burst(
              t: f.line(hit, 480),
              kind: BurstKind.dust,
              colors: const [_white, Color(0xffc9c4ff)],
              count: 18,
              reach: 80,
            ),
            ShockRing(
              t: f.line(hit, 380),
              color: look.accentTop,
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
              scale: (1 + 0.2 * lift) * lerpDouble(1, seatToy / toy, fly)!,
              child: CityToy(city, size: toy),
            ),
          ),
        ),
      if (last)
        Positioned.fill(
          child: Burst(
            t: f.line(done, 1600),
            colors: [look.accentTop, look.reward, _white, _warm, _cool],
            count: 110,
            reach: 380,
            origin: Alignment(0, (cheerFeet.dy - cheer) / f.h * 2 - 1),
          ),
        ),
    ],
  );
}

// ---- You have 8 cities ------------------------------------------------------

/// The eight toys stand on their stands round the mascot on a gold stand,
/// with gold rays behind it, and the count is the big line of the
/// headline.
Widget _celebration(FeelLook look, Size size, EdgeInsets inset) {
  final w = size.width;
  final bottom = size.height - inset.bottom;
  final buttonTop = bottom - 10 - 68;
  final bodyTop = buttonTop - 12 - 20;
  final headTop = inset.top + 2;
  final stageTop = headTop + 128;
  final tall = bodyTop - 10 - stageTop;
  final s = math.min(1.0, tall / 500);
  final mascot = 236 * s;
  final feet = Offset(w / 2, stageTop + tall * 0.7);
  final heart = feet - Offset(0, mascot * 0.42);
  // Where each toy's feet are on the stage, and how big it is: four at
  // the back, two at the sides, two at the front.
  const places = [
    (0.13, 0.25, 84.0),
    (0.37, 0.19, 84.0),
    (0.63, 0.19, 84.0),
    (0.87, 0.25, 84.0),
    (0.14, 0.6, 98.0),
    (0.86, 0.6, 98.0),
    (0.24, 0.94, 108.0),
    (0.76, 0.94, 108.0),
  ];
  Widget toyAt(int i) {
    final (x, y, big) = places[i];
    final toy = big * s;
    final stand = toy * 1.16;
    return Positioned(
      left: w * x - stand / 2,
      top: PosterStand.top(stageTop + tall * y, stand, toy),
      child: PosterStand(
        width: stand,
        size: toy,
        rim: look.accent,
        child: CityToy(FeelSample.mine[i], size: toy),
      ),
    );
  }

  return Stack(
    fit: StackFit.expand,
    children: [
      PosterSky(tone: PosterTone.gold, horizon: heart.dy / size.height),
      PosterRays(centre: heart, color: const Color(0xffffe08a)),
      Positioned(
        left: 14,
        right: 14,
        top: headTop,
        height: 124,
        child: const PosterWords(
          [
            [('You have', PosterInk.white)],
            [('8 cities.', PosterInk.gold)],
          ],
          sizes: [44, 70],
        ),
      ),
      for (var i = 0; i < 4; i++) toyAt(i),
      Positioned(
        left: (w - mascot) / 2,
        top: PosterStand.top(feet.dy, mascot, 0),
        child: PosterStand(width: mascot, size: 0, rim: look.reward),
      ),
      Positioned(
        left: (w - mascot) / 2,
        top: feet.dy + mascot * 0.1 - mascot,
        child: CastArt(CastModel.mascot, size: mascot),
      ),
      for (var i = 4; i < 8; i++) toyAt(i),
      Positioned(
        left: 22,
        right: 22,
        top: bodyTop,
        height: 20,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'Choose the 7 that count by Mon 12 PM.',
            style: _plain(15, weight: 800),
          ),
        ),
      ),
      Positioned(
        left: 26,
        right: 26,
        top: buttonTop,
        child: const PosterButton('Choose my 7', height: 68, onTap: _nothing),
      ),
    ],
  );
}

// ---- This week --------------------------------------------------------------

/// The two sides of a matchup: mine cool, theirs warm, a wavy seam, and
/// rays from the place of the VS. Drawn once.
class _SplitPainter extends CustomPainter {
  const _SplitPainter(this.centre, {this.seamAt = 0.5, this.window});

  final Offset centre;

  /// Where the seam is, as a share of the width: over 1, my side has the
  /// whole screen, and under 0 theirs has it.
  final double seamAt;

  /// A place that stays clear: 3D models stand there, under the split.
  final RRect? window;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    if (window case final window?) {
      canvas.clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(all)
          ..addRRect(window),
      );
    }
    Shader side(List<Color> colors) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: colors,
      stops: const [0, 0.2, 0.5, 1],
    ).createShader(all);
    double seam(double y) =>
        size.width * seamAt +
        math.sin(y / size.height * math.pi * 3.4 + 0.6) * 16;
    final left = Path()..moveTo(0, 0);
    final line = Path()..moveTo(seam(0), 0);
    left.lineTo(seam(0), 0);
    for (var y = 0.0; y <= size.height; y += 12) {
      left.lineTo(seam(y), y);
      line.lineTo(seam(y), y);
    }
    left
      ..lineTo(seam(size.height), size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas
      ..drawRect(
        all,
        Paint()
          ..shader = side(const [
            Color(0xff8a1f6b),
            Color(0xffff4f8b),
            Color(0xffc22a7a),
            Color(0xff3a1060),
          ]),
      )
      ..drawPath(
        left,
        Paint()
          ..shader = side(const [
            Color(0xff1638b8),
            Color(0xff2f9bff),
            Color(0xff1c5ee0),
            Color(0xff111a70),
          ]),
      );
    // The rays, over both sides.
    final reach = size.height * 0.62;
    final rays = Paint()
      ..shader = RadialGradient(
        colors: [_white.withValues(alpha: 0.3), _white.withValues(alpha: 0)],
      ).createShader(Rect.fromCircle(center: centre, radius: reach));
    const blades = 16;
    final fan = Path();
    for (var i = 0; i < blades; i++) {
      final a = (i + 0.5) / blades * math.pi * 2;
      final half = math.pi / blades * (i.isEven ? 0.6 : 0.34);
      fan
        ..moveTo(centre.dx, centre.dy)
        ..lineTo(
          centre.dx + math.cos(a - half) * reach,
          centre.dy + math.sin(a - half) * reach,
        )
        ..lineTo(
          centre.dx + math.cos(a + half) * reach,
          centre.dy + math.sin(a + half) * reach,
        )
        ..close();
    }
    canvas
      ..drawPath(fan, rays)
      ..drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10
          ..color = const Color(0x33ffffff),
      )
      ..drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xb3ffffff),
      );
    // A few stars on both sides.
    final random = math.Random(9);
    final star = Paint();
    for (var i = 0; i < 40; i++) {
      star.color = _white.withValues(alpha: 0.2 + 0.5 * random.nextDouble());
      canvas.drawCircle(
        Offset(
          random.nextDouble() * size.width,
          random.nextDouble() * size.height,
        ),
        0.6 + 1.2 * random.nextDouble(),
        star,
      );
    }
  }

  @override
  bool shouldRepaint(_SplitPainter old) =>
      old.centre != centre || old.seamAt != seamAt || old.window != window;
}

/// The week as a split: me on the cool side and them on the warm side,
/// each on a stand with a big white score, and a gold VS on the seam.
/// Under them, each place of the lineup crosses the seam on a dark plate:
/// my city and its points, the place's weather, their points and their
/// city. Then the three tabs.
Widget _week(FeelLook look, Size size, EdgeInsets inset) {
  const mine = 106.9, theirs = 104.6;
  final w = size.width;
  final top = inset.top;
  final join = top + posterHeadsTall;
  return Stack(
    fit: StackFit.expand,
    children: [
      PosterSplit(Offset(w / 2, top + 84)),
      ...posterHeads(look, w, top, mine: mine, theirs: theirs),
      Positioned(
        left: 12,
        right: 12,
        top: join + 6,
        bottom: _tabsTall(inset.bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final game in FeelSample.games)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: _faceOff(look, game),
                ),
              ),
            const SizedBox(height: 4),
          ],
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: _tabs(look, inset.bottom),
      ),
    ],
  );
}

/// The two sides of a matchup over the whole of its box: see
/// [_SplitPainter]. Drawn again only when the seam or the window moves.
class PosterSplit extends StatelessWidget {
  const PosterSplit(this.centre, {super.key, this.seamAt = 0.5, this.window});

  /// Where the rays come from: the place of the VS.
  final Offset centre;
  final double seamAt;
  final RRect? window;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.infinite,
      painter: _SplitPainter(centre, seamAt: seamAt, window: window),
    ),
  );
}

/// How high the heads of a week are: from the top inset to where the
/// places of the lineup start.
const posterHeadsTall = 214.0;

/// The heads of a week on the split, [top] under the screen's top: me on
/// the cool side and them on the warm side, each on a stand with a big
/// white score, a gold VS on the seam, the week, and who leads by how
/// much. [bump] 0 to 1 makes my score bigger for a beat.
List<Widget> posterHeads(
  FeelLook look,
  double w,
  double top, {
  required double mine,
  required double theirs,
  double bump = 0,
}) {
  const who = 92.0;
  final versus = Offset(w / 2, top + 84);
  final join = top + posterHeadsTall;
  final lead = mine - theirs;
  Widget side(bool me) => Positioned(
    left: me ? 0 : w / 2,
    width: w / 2,
    top: top + 2,
    height: join - top - 2,
    child: Column(
      children: [
        Padding(
          padding: EdgeInsets.only(left: me ? 0 : 26, right: me ? 26 : 0),
          child: PosterStand(
            width: who * 1.2,
            size: who,
            rim: me ? look.accent : look.reward,
            child: CastArt(
              me ? CastModel.mascot : CastModel.penguinAvatar,
              size: who,
            ),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 20,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              me ? 'You' : FeelSample.them,
              maxLines: 1,
              style: _plain(16, weight: 1000),
            ),
          ),
        ),
        SizedBox(
          height: 62,
          width: w / 2 - 24,
          child: Transform.scale(
            scale: me ? 1 + 0.22 * bump : 1,
            child: PosterWords.one(
              (me ? mine : theirs).toStringAsFixed(1),
              me && bump > 0.5 ? PosterInk.gold : PosterInk.white,
              size: 52,
            ),
          ),
        ),
      ],
    ),
  );
  return [
    side(true),
    side(false),
    _put(
      versus,
      130,
      76,
      Transform.rotate(
        angle: -0.06,
        child: PosterWords.one('VS', PosterInk.gold, size: 58),
      ),
    ),
    _put(
      Offset(w / 2, top + 16),
      120,
      26,
      Center(child: _chip('WEEK 4', _white, size: 11)),
    ),
    _put(
      Offset(w / 2, join - 34),
      120,
      30,
      Center(
        child: _chip(
          '${lead >= 0 ? '+' : '−'}${lead.abs().toStringAsFixed(1)}',
          lead >= 0 ? look.reward : const Color(0xffc9c4ff),
          size: 14,
        ),
      ),
    ),
  ];
}

/// How high the tab bar is over a home indicator of [bottom].
double _tabsTall(double bottom) => 61.5 + (bottom > 0 ? bottom - 8 : 8);

/// One place of the lineup, across the seam: my toy, my city and its
/// points on the cool side, the place's weather on the seam, and theirs
/// on the warm side. The points of the side that leads are white and
/// bigger.
Widget _faceOff(
  FeelLook look,
  (String, double, String, double, String) game, {
  double away = 0,
}) {
  final (mine, my, tag, their, theirs) = game;
  final ahead = my >= their;
  Widget half(String city, double points, {required bool me}) {
    final lead = me == ahead;
    final words = Expanded(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: me
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(city, maxLines: 1, style: _plain(14)),
          ),
          Text(
            points.toStringAsFixed(1),
            style: FeelType.number(look, lead ? 27 : 23).copyWith(
              color: lead ? _white : const Color(0xa6ffffff),
              height: 1.05,
            ),
          ),
        ],
      ),
    );
    final toy = LayoutBuilder(
      builder: (context, box) {
        final size = math.min(66.0, box.maxHeight - 20);
        return PosterStand(
          width: size * 1.08,
          size: size,
          rim: me ? _cool : _warm,
          child: Opacity(
            opacity: me ? 1 - away : 1,
            child: CityToy(city, size: size),
          ),
        );
      },
    );
    return Expanded(
      child: Row(
        children: me
            ? [toy, const SizedBox(width: 8), words]
            : [words, const SizedBox(width: 8), toy],
      ),
    );
  }

  return DecoratedBox(
    // The plate has the two sides' colours, dark enough for the numbers.
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0x47ffffff), width: 1.5),
      gradient: const LinearGradient(
        colors: [Color(0xe0142a9c), Color(0xe00b0d3a), Color(0xe0861a6c)],
        stops: [0, 0.5, 1],
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          half(mine, my, me: true),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: _chip(tag, FeelWeather.of(tag), size: 10.5),
          ),
          half(theirs, their, me: false),
        ],
      ),
    ),
  );
}

/// The three tabs on a dark bar. The open one is a glossy teal pill.
Widget _tabs(FeelLook look, double bottom) => DecoratedBox(
  decoration: const BoxDecoration(
    color: Color(0xf2080b2b),
    border: Border(top: BorderSide(color: Color(0x33ffffff), width: 1.5)),
  ),
  child: Padding(
    padding: EdgeInsets.fromLTRB(12, 6, 12, bottom > 0 ? bottom - 8 : 8),
    child: SizedBox(
      height: 54,
      child: Row(
        children: [
          for (final (i, (icon, text)) in const [
            (GameIcon.week, 'This week'),
            (GameIcon.cities, 'My cities'),
            (GameIcon.league, 'League'),
          ].indexed)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: CustomPaint(
                  painter: i == 0
                      ? const _ButtonPainter(PosterRank.first, 0, 4)
                      : null,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: i == 0 ? 5 : 0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        GameIconView(
                          icon,
                          color: i == 0 ? _night : const Color(0xffc9c4ff),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          text,
                          style: _plain(
                            12,
                            color: i == 0 ? _night : const Color(0xffc9c4ff),
                            weight: 1000,
                          ).copyWith(shadows: const []),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  ),
);

// ---- What the poster's other scenes are built from --------------------------

/// The ink of every outline, mine and theirs.
const posterNight = _night, posterCool = _cool, posterWarm = _warm;

/// Plain words on the sky: see [_plain].
TextStyle posterPlain(
  double size, {
  Color color = _white,
  double weight = 900,
}) => _plain(size, color: color, weight: weight);

/// Words in capitals on a pill with a lip: see [_chip].
Widget posterChip(String text, Color fill, {double size = 12}) =>
    _chip(text, fill, size: size);

/// [child] slams into its place and lands at [land]: see [_slam].
Widget posterSlam(MomentFrame f, double land, Widget child) =>
    _slam(f, land, child);

/// One place of the lineup across the seam: see [_faceOff]. [away] 0 to 1
/// takes my toy off its stand.
Widget posterFaceOff(
  FeelLook look,
  (String, double, String, double, String) game, {
  double away = 0,
}) => _faceOff(look, game, away: away);

/// The three tabs, and how high they are over a home indicator.
Widget posterTabs(FeelLook look, double bottom) => _tabs(look, bottom);
double posterTabsTall(double bottom) => _tabsTall(bottom);
