import 'package:flutter/widgets.dart';

import '../../format.dart';
import '../../model.dart';
import '../design.dart';

/// The finals the app expects, behind a tap on the scores.
class GuessCard extends StatelessWidget {
  const GuessCard(this.league, {super.key});

  final League league;

  @override
  Widget build(BuildContext context) {
    const number = Txt.numInlineLarge;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 28),
            child: CustomPaint(size: Size(20, 10), painter: _Arrow()),
          ),
          Container(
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
                      TextSpan(
                        text: points(league.home.expected),
                        style: number,
                      ),
                      const TextSpan(text: ', they finish '),
                      TextSpan(
                        text: points(league.away.expected),
                        style: number,
                      ),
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
          ),
        ],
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
