import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// The lab's motion words, as plain functions of a moment's clock. A
/// moment reads its time in milliseconds and asks these for each value it
/// draws, so every part of a moment moves from one clock.
abstract final class Fx {
  /// 0 before [from], 1 after [to], straight between.
  static double span(double ms, double from, double to) =>
      ((ms - from) / (to - from)).clamp(0.0, 1.0);

  /// [span] through a curve.
  static double ease(double ms, double from, double to, [Curve? curve]) =>
      (curve ?? out).transform(span(ms, from, to));

  /// A firm stop: the app's own arrive curve.
  static const out = Cubic(0.22, 1, 0.36, 1);

  /// Past its place by about a tenth, then back.
  static const overshoot = Cubic(0.34, 1.56, 0.64, 1);

  /// Falls like a thing with weight: slow, then fast.
  static const fall = Cubic(0.55, 0, 1, 0.45);

  /// Hitstop: the clock of the part that is hit stands still for [hold]
  /// milliseconds at [at], then goes on. What the eye gets is a frame it
  /// can read.
  static double hitstop(double ms, double at, double hold) =>
      ms < at ? ms : (ms < at + hold ? at : ms - hold);

  /// A spring that is let go at [from]: 1 at once, then it rings down to
  /// 0 in about [length] milliseconds. For follow-through.
  static double ring(double ms, double from, double length, {int waves = 3}) {
    final t = (ms - from) / length;
    if (t <= 0 || t >= 1) return 0;
    return math.cos(t * waves * 2 * math.pi) * math.pow(1 - t, 2.4);
  }

  /// The squash of a landing, as (width, height) factors: wide and low at
  /// [from], then it rings back to its own shape. [amount] 0.28 is a toy
  /// with weight.
  static (double, double) squash(
    double ms,
    double from, {
    double amount = 0.28,
    double length = 420,
  }) {
    final r = ring(ms, from, length, waves: 2);
    return (1 + amount * r, 1 - amount * r);
  }

  /// Screen shake from trauma: a short, falling noise on both axes.
  /// [power] is the first swing in points.
  static Offset shake(double ms, double from, {double power = 7}) {
    final t = (ms - from) / 260;
    if (t <= 0 || t >= 1) return Offset.zero;
    final fade = math.pow(1 - t, 2) * power;
    return Offset(math.sin(ms * 0.21) * fade, math.cos(ms * 0.17 + 1.3) * fade);
  }

  /// The impact frame: full white for the two frames after [from], then
  /// gone in [length].
  static double flash(double ms, double from, {double length = 140}) {
    final t = (ms - from) / length;
    if (t < 0 || t >= 1) return 0;
    return t < 0.18 ? 1 : math.pow(1 - t, 2).toDouble();
  }
}

/// Scales its child from its foot: wide and low, or thin and tall.
class Squash extends StatelessWidget {
  const Squash({
    super.key,
    required this.x,
    required this.y,
    this.turn = 0,
    required this.child,
  });

  final double x, y;

  /// A lean, in radians.
  final double turn;
  final Widget child;

  @override
  Widget build(BuildContext context) => Transform(
    alignment: Alignment.bottomCenter,
    transform: Matrix4.identity()
      ..rotateZ(turn)
      ..scaleByDouble(x, y, 1, 1),
    child: child,
  );
}

/// What a burst throws.
enum BurstKind { confetti, dust, sparks, snow }

/// A burst of small parts from one point: confetti that falls, dust that
/// rolls out low, sparks that fly straight, snow that drifts. One painter,
/// no widget for each part: a hundred parts cost one draw call each frame.
class Burst extends StatelessWidget {
  const Burst({
    super.key,
    required this.t,
    required this.colors,
    this.kind = BurstKind.confetti,
    this.count = 48,
    this.reach = 220,
    this.seed = 7,
    this.origin = Alignment.center,
  });

  /// 0 to 1 over the life of the burst.
  final double t;
  final List<Color> colors;
  final BurstKind kind;
  final int count;

  /// How far the fastest part flies, in points.
  final double reach;
  final int seed;
  final Alignment origin;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(size: Size.infinite, painter: _BurstPainter(this)),
  );
}

class _BurstPainter extends CustomPainter {
  _BurstPainter(this.burst);

  final Burst burst;

  @override
  void paint(Canvas canvas, Size size) {
    final t = burst.t;
    if (t <= 0 || t >= 1) return;
    final random = math.Random(burst.seed);
    final from = burst.origin.alongSize(size);
    final paint = Paint();
    // Fast out, then slow: every part gets most of its way at once.
    final out = 1 - math.pow(1 - t, 3);
    for (var i = 0; i < burst.count; i++) {
      final a = random.nextDouble();
      final speed = 0.35 + random.nextDouble() * 0.65;
      final spin = random.nextDouble() * 6.3;
      final big = 0.6 + random.nextDouble() * 0.8;
      final color = burst.colors[i % burst.colors.length];
      late final Offset at;
      var alpha = 1 - Curves.easeIn.transform(Fx.span(t, 0.6, 1));
      switch (burst.kind) {
        case BurstKind.confetti:
          // Up and out in a fan, then gravity.
          final angle = -math.pi / 2 + (a - 0.5) * math.pi * 1.5;
          at =
              from +
              Offset(
                math.cos(angle) * burst.reach * speed * out,
                math.sin(angle) * burst.reach * speed * out +
                    520 * t * t * (0.6 + big * 0.4),
              );
          canvas
            ..save()
            ..translate(at.dx, at.dy)
            ..rotate(spin + t * 9 * (a - 0.5));
          paint.color = color.withValues(alpha: alpha);
          // A flake that turns: its width folds as it spins.
          final fold = math.cos(spin + t * 14).abs();
          canvas
            ..drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromCenter(
                  center: Offset.zero,
                  width: 9 * big * (0.25 + 0.75 * fold),
                  height: 5 * big,
                ),
                const Radius.circular(1.5),
              ),
              paint,
            )
            ..restore();
        case BurstKind.dust:
          // Low and wide, each puff grows and thins.
          final side = a < 0.5 ? -1.0 : 1.0;
          at =
              from +
              Offset(
                side * burst.reach * speed * out,
                -burst.reach * 0.16 * speed * out * random.nextDouble(),
              );
          alpha = (1 - t) * 0.55;
          paint.color = color.withValues(alpha: alpha);
          canvas.drawCircle(at, (4 + 9 * out) * big, paint);
        case BurstKind.sparks:
          final angle = a * math.pi * 2;
          final far = burst.reach * speed * out;
          final dir = Offset(math.cos(angle), math.sin(angle));
          paint
            ..color = color.withValues(alpha: alpha)
            ..strokeWidth = 3 * big
            ..strokeCap = StrokeCap.round;
          canvas.drawLine(
            from + dir * far,
            from + dir * (far + 12 * big * (1 - t)),
            paint,
          );
        case BurstKind.snow:
          final angle = a * math.pi * 2;
          at =
              from +
              Offset(
                math.cos(angle) * burst.reach * speed * out +
                    math.sin(t * 6 + spin) * 8,
                math.sin(angle) * burst.reach * speed * out + 90 * t * t,
              );
          paint.color = color.withValues(alpha: alpha);
          canvas.drawCircle(at, 2.6 * big, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.burst.t != burst.t;
}

/// A ring that grows from a point and thins as it goes: the shock of a
/// landing, the reach of a tap.
class ShockRing extends StatelessWidget {
  const ShockRing({
    super.key,
    required this.t,
    required this.color,
    this.radius = 90,
    this.flat = 1,
  });

  final double t;
  final Color color;
  final double radius;

  /// 1 is a circle. 0.3 is a ring that lies on the ground.
  final double flat;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(size: Size.infinite, painter: _RingPainter(this)),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.ring);

  final ShockRing ring;

  @override
  void paint(Canvas canvas, Size size) {
    final t = ring.t;
    if (t <= 0 || t >= 1) return;
    final grow = Fx.out.transform(t);
    final r = ring.radius * (0.25 + 0.75 * grow);
    canvas.drawOval(
      Rect.fromCenter(
        center: size.center(Offset.zero),
        width: r * 2,
        height: r * 2 * ring.flat,
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10 * (1 - t) + 1
        ..color = ring.color.withValues(alpha: (1 - t) * 0.9),
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.ring.t != ring.t;
}

/// Rays of light that turn slowly behind a reward.
class Rays extends StatelessWidget {
  const Rays({
    super.key,
    required this.turn,
    required this.color,
    this.strength = 1,
  });

  /// Turns of the whole fan: 0 to 1 is once round.
  final double turn;
  final Color color;
  final double strength;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(size: Size.infinite, painter: _RaysPainter(this)),
  );
}

class _RaysPainter extends CustomPainter {
  _RaysPainter(this.rays);

  final Rays rays;

  @override
  void paint(Canvas canvas, Size size) {
    if (rays.strength <= 0) return;
    final centre = size.center(Offset.zero);
    final reach = size.longestSide * 0.75;
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          rays.color.withValues(alpha: 0.34 * rays.strength),
          rays.color.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: centre, radius: reach));
    const blades = 12;
    for (var i = 0; i < blades; i++) {
      final a = (i / blades + rays.turn) * math.pi * 2;
      const half = math.pi / blades * 0.5;
      canvas.drawPath(
        Path()
          ..moveTo(centre.dx, centre.dy)
          ..lineTo(
            centre.dx + math.cos(a - half) * reach,
            centre.dy + math.sin(a - half) * reach,
          )
          ..lineTo(
            centre.dx + math.cos(a + half) * reach,
            centre.dy + math.sin(a + half) * reach,
          )
          ..close(),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_RaysPainter old) =>
      old.rays.turn != rays.turn || old.rays.strength != rays.strength;
}

/// The hit of a moment: the one frame that everything before it leads to.
/// The whole scene stands still for [hold] (hitstop), the screen goes
/// white for two frames at [flash] strength (the impact frame), and it
/// shakes with [shake] points of power.
@immutable
/// A layer of the interface that windows can be cut in: a 3D model of the
/// globe stands under all of the interface, and shows through a window.
class FeelWindows extends StatelessWidget {
  const FeelWindows({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (box) =>
        const LinearGradient(colors: [Color(0xffffffff), Color(0xffffffff)])
            .createShader(box),
    child: child,
  );
}

/// Cuts a window in the [FeelWindows] that it is painted in: all that was
/// painted there before goes, by [open] 0 to 1. Its place is a share of
/// the painted box, and it can have a rim.
class FeelWindowPainter extends CustomPainter {
  const FeelWindowPainter(this.place, {this.open = 1, this.rim, this.sill});

  final RRect Function(Size box) place;
  final double open;
  final Color? rim;

  /// A line along the window's lower edge: what the model stands on.
  final Color? sill;

  @override
  void paint(Canvas canvas, Size size) {
    if (open <= 0) return;
    final window = place(size);
    canvas.drawRRect(
      window,
      Paint()
        ..blendMode = BlendMode.dstOut
        ..color = Color.fromRGBO(0, 0, 0, open.clamp(0, 1)),
    );
    if (rim case final rim?) {
      canvas.drawRRect(
        window.deflate(1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = rim.withValues(alpha: rim.a * open.clamp(0, 1)),
      );
    }
    if (sill case final sill?) {
      canvas.drawLine(
        window.outerRect.bottomLeft + const Offset(1, -1),
        window.outerRect.bottomRight + const Offset(-1, -1),
        Paint()
          ..strokeWidth = 2
          ..color = sill.withValues(alpha: sill.a * open.clamp(0, 1)),
      );
    }
  }

  @override
  bool shouldRepaint(FeelWindowPainter old) => true;
}

class FeelImpact {
  const FeelImpact(this.at, {this.hold = 70, this.flash = 0.5, this.shake = 6});

  final int at;
  final int hold;
  final double flash, shake;
}
