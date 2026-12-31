import 'package:flutter/widgets.dart';

import '../design.dart';

/// The header of This week in two lines. Line one: "You", the week chip in
/// the centre, the other team's name in full. Line two: the two scores on
/// one baseline and a hairline bar of the two shares between them, with
/// the difference under the point where its two lines meet. The leader is bright and the other dim.
/// Mine is always left. A tap on a score is [onTapScores]. In a week that
/// ended the winner's score has a crown.
class ScoreBar extends StatelessWidget {
  const ScoreBar({
    super.key,
    required this.mine,
    required this.theirs,
    required this.opponent,
    required this.center,
    this.onTapScores,
    this.winner,
    this.pair,
  });

  final double mine, theirs;
  final String opponent;

  /// The week chip.
  final Widget center;

  /// The points of my city and of theirs while the two stand alone on the
  /// globe: each line shows that city's share of its team's score.
  final (double, double)? pair;

  /// A week that ended: true when I won it, false when they did. The
  /// winner's score has a crown on its corner nearest the centre.
  final bool? winner;

  /// A tap on a score: whose it is (mine is true), and where the number is
  /// on the screen.
  final void Function(bool mine, Rect number)? onTapScores;

  static const height = 82.0;

  /// The height of line one, where the chip is.
  static const line = 32.0;

  @override
  Widget build(BuildContext context) {
    final margin = mine - theirs;
    final ahead = margin > 0.05, behind = margin < -0.05;
    BuildContext? left, right;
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
          SizedBox(
            height: 44,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // The line is 40 high. The target is 44.
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: ExcludeSemantics(
                    child: Row(
                      children: [
                        Builder(
                          builder: (context) {
                            left = context;
                            return Crowned(
                              on: winner == true,
                              end: true,
                              child: CountText(
                                mine,
                                style: Txt.numResult.tint(
                                  ahead ? Ink.text : Ink.soft,
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ShareBar(
                            mine: mine,
                            theirs: theirs,
                            mineCity: pair?.$1,
                            theirsCity: pair?.$2,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Builder(
                          builder: (context) {
                            right = context;
                            return Crowned(
                              on: winner == false,
                              end: false,
                              child: CountText(
                                theirs,
                                end: true,
                                style: Txt.numResult.tint(
                                  behind ? Ink.text : Ink.soft,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                // Each score is a target of its own: the app's guess points
                // at the one that was tapped.
                Row(
                  children: [
                    for (final (side, value, who) in [
                      (true, mine, 'You'),
                      (false, theirs, opponent),
                    ])
                      Expanded(
                        child: Semantics(
                          button: onTapScores != null,
                          label: '$who ${value.toStringAsFixed(1)}',
                          hint: onTapScores == null ? null : 'Projected',
                          child: Tap(
                            id: side ? 'week.score_mine' : 'week.score_theirs',
                            onTap: onTapScores == null
                                ? null
                                : () {
                                    final box =
                                        (side ? left : right)!
                                                .findRenderObject()!
                                            as RenderBox;
                                    onTapScores!(
                                      side,
                                      box.localToGlobal(Offset.zero) & box.size,
                                    );
                                  },
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
