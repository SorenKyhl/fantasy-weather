import 'package:flutter/widgets.dart';

import '../../format.dart';
import '../../model.dart';
import '../design.dart';

/// Who leads, in words, then the two scores and their shares. A tap on the
/// scores opens the app's guess.
class ScoreBlock extends StatelessWidget {
  const ScoreBlock(this.league, {super.key, this.onTapScores});

  final League league;
  final VoidCallback? onTapScores;

  static const height = 126.0;

  @override
  Widget build(BuildContext context) {
    final (words, number) = league.verdict;
    final mine = league.home.score, theirs = league.away.score;
    final ahead = league.margin > 0.05, behind = league.margin < -0.05;
    return SizedBox(
      height: height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 4),
          // The sentence changes as one piece when the week changes.
          IgnorePointer(
            child: AnimatedSwitcher(
              duration: Motion.unless(
                MediaQuery.disableAnimationsOf(context),
                Motion.week,
              ),
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.centerLeft,
                children: [...previous, ?current],
              ),
              child: Text.rich(
                key: ValueKey('$words $number'),
                TextSpan(
                  text: '$words ',
                  children: [
                    TextSpan(
                      text: number,
                      style: Txt.verdict.tint(
                        ahead
                            ? Ink.accentBright
                            : (behind ? Ink.soft : Ink.text),
                      ),
                    ),
                  ],
                ),
                maxLines: 1,
                style: Txt.verdict,
              ),
            ),
          ),
          Semantics(
            button: onTapScores != null,
            label: 'You ${points(mine)}, ${league.away.name} ${points(theirs)}',
            hint: onTapScores == null ? null : 'The app’s guess',
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTapScores,
              child: Padding(
                padding: const EdgeInsets.only(top: 11, bottom: 8),
                child: Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        CountText(
                          mine,
                          style: Txt.numScore.tint(
                            league.day == 0 ? Ink.soft : Ink.text,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'You',
                          style: Txt.smallBlack.tint(Ink.accentBright),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            league.away.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: Txt.small.tint(Ink.soft),
                          ),
                        ),
                        const SizedBox(width: 8),
                        CountText(theirs, style: Txt.numScore.tint(Ink.soft)),
                      ],
                    ),
                    const SizedBox(height: 11),
                    _ScoreBar(mine: mine, theirs: theirs),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScoreBar extends StatelessWidget {
  const _ScoreBar({required this.mine, required this.theirs});

  final double mine, theirs;

  @override
  Widget build(BuildContext context) {
    final none = mine + theirs <= 0;
    // Neither side shrinks to nothing.
    final share = none ? 0.5 : (mine / (mine + theirs)).clamp(0.06, 0.94);
    Widget part(int flex, Color color) => Expanded(
      flex: flex,
      child: SizedBox(
        height: 6,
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
      curve: Motion.ease,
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
