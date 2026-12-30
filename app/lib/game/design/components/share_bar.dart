import 'package:flutter/widgets.dart';

import '../design.dart';

/// The two shares of the points as a hairline in two colours. It slides to
/// a new split when the scores change.
class ShareBar extends StatelessWidget {
  const ShareBar({super.key, required this.mine, required this.theirs});

  final double mine, theirs;

  @override
  Widget build(BuildContext context) {
    final none = mine + theirs <= 0;
    // Neither side shrinks to nothing.
    final share = none ? 0.5 : (mine / (mine + theirs)).clamp(0.06, 0.94);
    Widget part(int flex, Color color) => Expanded(
      flex: flex,
      child: SizedBox(
        height: 4,
        child: DecoratedBox(
          decoration: BoxDecoration(color: color, borderRadius: Corners.pill),
        ),
      ),
    );
    // The shares move with the scores.
    return TweenAnimationBuilder<double>(
      tween: Tween(end: share.toDouble()),
      duration: Motion.unless(
        MediaQuery.disableAnimationsOf(context),
        Motion.week,
      ),
      curve: Motion.arrive,
      builder: (context, shown, _) => Row(
        children: [
          part((shown * 1000).round(), none ? Ink.away : Ink.accent),
          const SizedBox(width: 3),
          part(1000 - (shown * 1000).round(), Ink.away),
        ],
      ),
    );
  }
}
