import 'package:flutter/widgets.dart';

import '../../../globe/cast.dart';
import '../../model.dart';
import '../design.dart';

/// One rule: the gauge of a weather type, live, and its rate on one line,
/// the clearest thing on the page: "0.2 in = 1 point". The gauge fills by
/// one point when [play] changes, and "1 point" answers its contact. A
/// tap fills it again.
class RuleLine extends StatelessWidget {
  const RuleLine({
    super.key,
    required this.metric,
    required this.model,
    required this.amount,
    required this.note,
    required this.size,
    required this.play,
    required this.pop,
    this.onHit,
    required this.onTap,
  });

  final Metric metric;
  final CastModel model;
  final String amount;
  final String? note;
  final double size;
  final int play;

  /// Plays from its start when the gauge's fill makes its contact:
  /// "1 point" grows for a moment. [onHit] says when.
  final Animation<double> pop;
  final VoidCallback? onHit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label:
        '${metric.label}: $amount is 1 point'
        '${note == null ? '' : ', $note'}',
    excludeSemantics: true,
    child: Tap(
      id: 'rules.gauge',
      data: {'metric': metric.name},
      onTap: onTap,
      child: Row(
        children: [
          SizedBox(
            width: Sizes.gaugeColumn,
            child: Center(
              child: LiveModel(
                model,
                slot: 'gauge-${metric.name}',
                size: size,
                cue: Cues.fill(model.name),
                play: play,
                onHit: onHit,
                child: CastArt(model, size: size),
              ),
            ),
          ),
          const Gap.w(Space.s12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SlotTag(Slot.values.byName(metric.name)),
                    if (note != null) ...[
                      const Gap.w(Space.s8),
                      Flexible(
                        child: Text(
                          note!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Txt.small.tint(Ink.soft),
                        ),
                      ),
                    ],
                  ],
                ),
                const Gap.h(Space.s6),
                // One line on every phone: it gets smaller, never two.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(amount, style: Txt.rule),
                      Text(' = ', style: Txt.rule.tint(Ink.dim)),
                      ScaleTransition(
                        alignment: Alignment.centerLeft,
                        scale: TweenSequence([
                          TweenSequenceItem(
                            tween: Tween<double>(
                              begin: 1,
                              end: 1.14,
                            ).chain(CurveTween(curve: Motion.ease)),
                            weight: 30,
                          ),
                          TweenSequenceItem(
                            tween: Tween<double>(
                              begin: 1.14,
                              end: 1,
                            ).chain(CurveTween(curve: Motion.arrive)),
                            weight: 70,
                          ),
                        ]).animate(pop),
                        child: Text(
                          '1 point',
                          style: Txt.rule.tint(Ink.accentBright),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
