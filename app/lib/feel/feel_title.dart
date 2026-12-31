// "First launch with the title": the game's name before the mascot comes.
//
// The snow gauge drops into a pile of snow (the hit, at the contact of the
// 3D take), a cap of snow lands on it in silence, and the name locks on in
// two lines. It holds, lifts off the top, and the first launch plays.
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../game/design/design.dart';
import '../globe/cast.dart';
import 'feel_blocks.dart';
import 'feel_fx.dart';
import 'feel_look.dart';
import 'feel_moment.dart';
import 'feel_parts.dart';
import 'feel_poster.dart';
import 'feel_scenes_a.dart';

const _white = Color(0xffffffff);

/// The clock of the title, in milliseconds: the gauge lands, the cap
/// lands, the two lines lock, the title starts to lift, and it is gone.
/// The first launch starts at [titleLead] on the same clock.
const _hit = 380.0, _cap = 640.0, _first = 780.0, _second = 900.0;
const _lift = 1500.0, _gone = 1750.0;
const titleLead = 1550.0;

/// The title, and then the first launch of the look.
Widget sceneTitleLaunch(MomentFrame f) {
  final look = f.look;
  final poster = look.layout == FeelLayout.poster;
  final live = f.has(FeelMomentView.title);
  final here = f.ms < _gone;
  // The 3D take's own measures: the gauge's foot, and its height.
  final tall = (f.w * 0.53).floorToDouble();
  final lift = f.at(_lift, _gone - _lift, Curves.easeIn);
  final foot = Offset(f.w / 2, f.h * 0.715 - lift * f.h * 0.8);
  final heart = foot - Offset(0, tall * 0.5);
  final lit = f.at(_hit, 160) * (1 - lift);
  // The 3D take needs most of its room in the fall, before the cap is on.
  final high = 1.8 - 0.5 * f.at(_cap + 80, 240);
  final open = Fx.ease(f.ms, 0, 200, Fx.out) * (1 - lift);
  final window = Rect.fromLTRB(
    foot.dx - tall * 0.82 * open,
    foot.dy - tall * high * open,
    foot.dx + tall * 0.82 * open,
    foot.dy + tall * 0.45 * open,
  );
  final then = f.shift(titleLead);
  final launch = switch (look.layout) {
    FeelLayout.poster => posterLaunch(
      then,
      opened: true,
      window: live && here ? window : null,
    ),
    FeelLayout.blocks => blocksLaunch(then),
    _ => sceneLaunch(then),
  };
  if (!here) return launch;
  return Stack(
    fit: StackFit.expand,
    children: [
      launch,
      if (poster)
        PosterRays(
          centre: heart,
          color: const Color(0xff9dfff0),
          strength: lit,
          grow: 0.45 + 0.55 * Fx.ease(f.ms, _hit, _hit + 260, Fx.overshoot),
          turn: f.ms / 40000,
          inner: live ? tall * 1.2 : 0,
        )
      else ...[
        // Space, darker to the edges: with the 3D title the live globe is
        // behind it, and the middle stays clear.
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, heart.dy / f.h * 2 - 1),
                radius: 1.1,
                colors: [
                  Ink.space.withValues(alpha: live ? 0 : 1 - lift),
                  Ink.space.withValues(alpha: (live ? 0.8 : 1) * (1 - lift)),
                ],
                stops: const [0.28, 1],
              ),
            ),
          ),
        ),
        if (!live)
          Opacity(
            opacity: lit * 0.5,
            child: Rays(turn: f.ms / 30000, color: look.accentTop),
          ),
      ],
      // The hit: a ring on the ground, snow that rolls out and flies up.
      Positioned.fromRect(
        rect: Rect.fromCenter(center: foot, width: 380, height: 130),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ShockRing(
              t: f.line(_hit, 440),
              color: look.accentTop,
              radius: 180,
              flat: 0.3,
            ),
            Burst(
              t: f.line(_hit, 560),
              kind: BurstKind.dust,
              colors: const [_white, Color(0xffbfe9ff)],
              count: 24,
              reach: 180,
            ),
          ],
        ),
      ),
      Positioned.fromRect(
        rect: Rect.fromCenter(center: heart, width: f.w, height: f.w),
        child: Burst(
          t: f.line(_hit, 900),
          kind: BurstKind.snow,
          colors: const [_white, Color(0xffbfe9ff)],
          count: live ? 30 : 56,
          reach: 210,
        ),
      ),
      if (live)
        Positioned(
          left: foot.dx - tall / 2,
          top: foot.dy - tall,
          width: tall,
          height: tall,
          child: f.spot(FeelMomentView.title, tall),
        )
      else
        ..._pictures(f, foot, tall, lift),
    ],
  );
}

/// The pictures that stand in for the 3D take: the pile of snow, the
/// gauge that drops into it, the cap of snow, and the name.
List<Widget> _pictures(MomentFrame f, Offset foot, double tall, double lift) {
  final look = f.look;
  final poster = look.layout == FeelLayout.poster;
  final small = 1 - 0.3 * lift;
  final gauge = tall * 0.9;
  final fall = Fx.ease(f.ms, 60, _hit, Fx.fall);
  final (wide, low) = Fx.squash(f.ms, _hit, amount: 0.3, length: 520);
  final (capWide, capLow) = Fx.squash(f.ms, _cap, amount: 0.12, length: 300);
  final landed = f.ms >= _hit;
  final cap = Fx.ease(f.ms, _cap - 190, _cap, Fx.fall);
  final top = foot.dy - gauge * 0.97;
  Widget line(String text, double at, double size, bool gold) => poster
      ? posterSlam(
          f,
          at,
          PosterWords.one(
            text,
            gold ? PosterInk.gold : PosterInk.white,
            size: size,
          ),
        )
      : f.pop(
          at,
          FeelTitle(
            [text],
            look: look,
            size: size * 0.92,
            center: true,
            color: gold ? look.reward : _white,
          ),
          length: 220,
        );
  return [
    // The pile of snow the gauge drops into.
    Positioned.fromRect(
      rect: Rect.fromCenter(
        center: foot - Offset(0, tall * 0.08),
        width: tall * 1.1 * small,
        height: tall * 0.36 * small,
      ),
      child: f.pop(
        0,
        Squash(
          x: landed ? wide : 1,
          y: landed ? low : 1,
          child: const CustomPaint(painter: _PilePainter()),
        ),
        length: 200,
      ),
    ),
    Positioned(
      left: foot.dx - gauge * small / 2,
      top: top - (1 - fall) * (foot.dy + tall) + gauge * (1 - small),
      child: Squash(
        x: landed ? wide * capWide : 0.92,
        y: landed ? low * capLow : 1.1,
        child: CastArt(CastModel.snowGauge, size: gauge * small),
      ),
    ),
    // The cap of snow: it lands with no sound.
    if (f.ms >= _cap - 190)
      Positioned.fromRect(
        rect: Rect.fromCenter(
          center: Offset(
            foot.dx,
            top + gauge * 0.05 - (1 - cap) * tall * 0.7 + gauge * (1 - small),
          ),
          width: gauge * 0.46 * small,
          height: gauge * 0.17 * small,
        ),
        child: Squash(
          x: f.ms >= _cap ? capWide : 0.94,
          y: f.ms >= _cap ? capLow : 1.08,
          child: const CustomPaint(painter: _PilePainter(lumps: 3)),
        ),
      ),
    Positioned.fromRect(
      rect: Rect.fromCenter(
        center: Offset(foot.dx, top + gauge * 0.1),
        width: 160,
        height: 110,
      ),
      child: Burst(
        t: f.line(_cap, 420),
        kind: BurstKind.snow,
        colors: const [_white],
        count: 9,
        reach: 60,
      ),
    ),
    // The name, on the foot of the gauge.
    Positioned(
      left: 0,
      right: 0,
      top: foot.dy - tall * 0.36,
      child: Opacity(
        opacity: 1 - lift,
        child: Transform.scale(
          scale: small,
          child: Column(
            children: [
              line('Fantasy', _first, math.min(44, f.w * 0.105), true),
              line('Snowfall', _second, math.min(62, f.w * 0.148), false),
            ],
          ),
        ),
      ),
    ),
  ];
}

/// A pile of snow: white lumps on a flat foot, with a cool shade under.
class _PilePainter extends CustomPainter {
  const _PilePainter({this.lumps = 5});

  final int lumps;

  @override
  void paint(Canvas canvas, Size size) {
    Path pile(double drop) {
      final path = Path();
      for (var i = 0; i < lumps; i++) {
        final x = size.width * (i + 0.5) / lumps;
        // Higher in the middle.
        final up = 1 - (i - (lumps - 1) / 2).abs() / lumps;
        path.addOval(
          Rect.fromCenter(
            center: Offset(x, size.height * (0.66 - 0.2 * up) + drop),
            width: size.width / lumps * 1.5,
            height: size.height * (0.6 + 0.3 * up),
          ),
        );
      }
      return path;
    }

    canvas
      ..drawPath(
        pile(size.height * 0.1),
        Paint()..color = const Color(0xff9fc4e6),
      )
      ..drawPath(pile(0), Paint()..color = _white);
  }

  @override
  bool shouldRepaint(_PilePainter old) => old.lumps != lumps;
}
