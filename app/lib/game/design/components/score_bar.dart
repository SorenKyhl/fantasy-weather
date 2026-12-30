import 'package:flutter/widgets.dart';

import '../design.dart';

/// The header of This week in two lines. Line one: "You", the week chip in
/// the centre, the other team's name in full. Line two: the two scores on
/// one baseline, the lead as a small number beside mine, and a hairline bar
/// of the two shares between them. The leader is bright and the other dim.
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
  });

  final double mine, theirs;
  final String opponent;

  /// The week chip.
  final Widget center;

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
    // "+2.3" ahead, "−6.4" behind, nothing when tied.
    final lead = ahead
        ? '+${margin.toStringAsFixed(1)}'
        : behind
        ? '−${(-margin).toStringAsFixed(1)}'
        : null;
    BuildContext? left, right;
    final time = Motion.unless(
      MediaQuery.disableAnimationsOf(context),
      Motion.week,
    );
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
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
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
                            // The lead keeps its room only while there is
                            // one, and the room moves.
                            AnimatedContainer(
                              duration: time,
                              curve: Motion.arrive,
                              width: lead == null ? 0 : 6,
                            ),
                            CountText(
                              margin,
                              text: lead ?? '',
                              style: Txt.numLead.tint(
                                ahead ? Ink.accentBright : Ink.soft,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ShareBar(mine: mine, theirs: theirs),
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
                          hint: onTapScores == null ? null : 'The app’s guess',
                          child: Tap(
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
