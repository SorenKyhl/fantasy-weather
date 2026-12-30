import 'package:flutter/widgets.dart';

import '../../format.dart';
import '../../model.dart';
import '../design.dart';

/// The finals the app expects, in a popover under the scores. Its caret
/// points at the score that was tapped: [caret] is the caret's centre, in
/// points from the card's left edge. The card grows from the caret's tip as
/// [shown] goes from 0 to 1 and leaves to the same point. When the other
/// score is tapped, the caret slides to it.
class GuessCard extends StatelessWidget {
  const GuessCard(
    this.league, {
    super.key,
    required this.caret,
    this.shown = kAlwaysCompleteAnimation,
  });

  final League league;
  final double caret;
  final Animation<double> shown;

  static const _caret = Size(20, 10);

  @override
  Widget build(BuildContext context) {
    const number = Txt.numInlineLarge;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final card = Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: const BoxDecoration(
        color: Ink.pop,
        borderRadius: Corners.r20,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ColumnLabel('The app’s guess'),
          const SizedBox(height: 12),
          Text.rich(
            TextSpan(
              text: 'You finish ',
              children: [
                TextSpan(text: points(league.home.expected), style: number),
                const TextSpan(text: ', they finish '),
                TextSpan(text: points(league.away.expected), style: number),
                const TextSpan(text: '.'),
              ],
            ),
            style: Txt.guess,
          ),
          const SizedBox(height: 12),
          Text(
            '${league.winChance}% chance you win.',
            style: Txt.guessBlack.tint(Ink.accentBright),
          ),
        ],
      ),
    );
    return Semantics(
      container: true,
      liveRegion: true,
      // The caret slides to the other score.
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: caret),
        duration: Motion.unless(reduced, Motion.grow),
        curve: Motion.arrive,
        builder: (context, at, _) => AnimatedBuilder(
          animation: shown,
          builder: (context, _) {
            final t = shown.value.clamp(0.0, 1.0);
            return Opacity(
              opacity: t,
              child: Transform.scale(
                // From the caret's tip, and never from nothing.
                scale: reduced ? 1 : Motion.small + (1 - Motion.small) * t,
                alignment: Alignment.topLeft,
                origin: Offset(at, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(left: at - _caret.width / 2),
                      child: const CustomPaint(size: _caret, painter: _Arrow()),
                    ),
                    card,
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Arrow extends CustomPainter {
  const _Arrow();

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    Path()
      ..moveTo(0, size.height)
      ..lineTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..close(),
    Paint()..color = Ink.pop,
  );

  @override
  bool shouldRepaint(_Arrow old) => false;
}
