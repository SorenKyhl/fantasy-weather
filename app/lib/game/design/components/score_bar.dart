import 'package:flutter/widgets.dart';

import '../design.dart';

/// The header of This week in two lines. Line one: "You", the week chip in
/// the centre, the other team's name in full. Line two: the two scores on
/// one baseline, the lead as a small number beside mine, and a hairline bar
/// of the two shares between them. The leader is bright and the other dim.
/// Mine is always left. A tap on the scores is [onTapScores].
class ScoreBar extends StatelessWidget {
  const ScoreBar({
    super.key,
    required this.mine,
    required this.theirs,
    required this.opponent,
    required this.center,
    this.onTapScores,
  });

  final double mine, theirs;
  final String opponent;

  /// The week chip, and "Now" beside it in a week that ended.
  final Widget center;
  final VoidCallback? onTapScores;

  static const height = 82.0;

  /// The height of line one, where the chip is.
  static const line = 32.0;

  @override
  Widget build(BuildContext context) {
    final margin = mine - theirs;
    final ahead = margin > 0.05, behind = margin < -0.05;
    // "+2.3" ahead, "−6.4" behind, nothing when tied.
    final lead = ahead
        ? '+${margin.toStringAsFixed(1)}'
        : behind
        ? '−${(-margin).toStringAsFixed(1)}'
        : null;
    return SizedBox(
      height: height,
      child: Column(
        children: [
          SizedBox(
            height: line,
            child: CustomMultiChildLayout(
              delegate: EndsAndCentre(),
              children: [
                LayoutId(
                  id: EndsPart.start,
                  child: IgnorePointer(
                    child: Text(
                      'You',
                      style: Txt.linkBlack.tint(Ink.accentBright),
                    ),
                  ),
                ),
                LayoutId(
                  id: EndsPart.end,
                  child: IgnorePointer(
                    child: Text(
                      opponent,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Txt.link.tint(behind ? Ink.text : Ink.soft),
                    ),
                  ),
                ),
                LayoutId(id: EndsPart.centre, child: center),
              ],
            ),
          ),
          Semantics(
            button: onTapScores != null,
            label:
                'You ${mine.toStringAsFixed(1)}, '
                '$opponent ${theirs.toStringAsFixed(1)}',
            hint: onTapScores == null ? null : 'The app’s guess',
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTapScores,
              // The line is 40 high. The target is 44.
              child: Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: SizedBox(
                  height: 40,
                  child: Row(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          CountText(
                            mine,
                            style: Txt.numResult.tint(
                              ahead ? Ink.text : Ink.soft,
                            ),
                          ),
                          if (lead != null) ...[
                            const SizedBox(width: 6),
                            Text(
                              lead,
                              style: Txt.numLead.tint(
                                ahead ? Ink.accentBright : Ink.soft,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _Shares(mine: mine, theirs: theirs),
                      ),
                      const SizedBox(width: 12),
                      CountText(
                        theirs,
                        style: Txt.numResult.tint(behind ? Ink.text : Ink.soft),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The two shares of the points as a hairline in two colours.
class _Shares extends StatelessWidget {
  const _Shares({required this.mine, required this.theirs});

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
