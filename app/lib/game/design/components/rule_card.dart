import 'package:flutter/widgets.dart';

import '../../../globe/cast.dart';
import '../../model.dart';
import '../design.dart';

/// One scoring rule: the gauge of a weather type, its tag, the amount, and
/// what the amount is worth. "0.2 in is 1 point."
class RuleCard extends StatelessWidget {
  const RuleCard({
    super.key,
    required this.metric,
    required this.amount,
    required this.worth,
  });

  final Metric metric;

  /// "0.2 in", and "is 1 point".
  final String amount, worth;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${metric.label}: $amount $worth',
    excludeSemantics: true,
    child: Container(
      height: 112,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: Ink.card,
        borderRadius: Corners.r20,
      ),
      child: Row(
        children: [
          CastArt(switch (metric) {
            Metric.snow => CastModel.snowGauge,
            Metric.rain => CastModel.rainGauge,
            Metric.temperature => CastModel.heatGauge,
          }, size: 88),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SlotTag(Slot.values.byName(metric.name)),
                const SizedBox(height: 6),
                Text(amount, style: Txt.amount),
                Text(worth, style: Txt.small.tint(Ink.soft)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
