import 'package:flutter/widgets.dart';

import '../../format.dart';
import '../../model.dart';
import '../design.dart';

/// This week, normal, and one against the other. A cell without a value
/// is left out, and with no value at all the card is not there.
class StatCells extends StatelessWidget {
  const StatCells({super.key, required this.metric, required this.weather});

  final Metric metric;
  final Reading? weather;

  @override
  Widget build(BuildContext context) {
    final actual = weather?.actual, normal = weather?.normal;
    final (String, String) third;
    if (metric == Metric.temperature) {
      final off = actual == null || normal == null ? null : actual - normal;
      third = (
        off == null
            ? ''
            : '${off < 0 ? '−' : '+'}${off.abs().toStringAsFixed(1)}°F',
        'vs normal',
      );
    } else {
      third = (
        actual == null || normal == null || normal <= 0
            ? ''
            : (actual / normal).toStringAsFixed(1),
        '× normal',
      );
    }
    Widget cell(String value, String label) => Expanded(
      child: Padding(
        padding: const EdgeInsets.only(left: 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, maxLines: 1, style: Txt.numCell),
            const SizedBox(height: 2),
            Text(label, style: Txt.caption.tint(Ink.soft)),
          ],
        ),
      ),
    );
    final cells = [
      for (final (value, label) in [
        (amount(metric, actual), 'This week'),
        (amount(metric, normal), 'Normal'),
        third,
      ])
        if (value.isNotEmpty) cell(value, label),
    ];
    if (cells.isEmpty) return const SizedBox.shrink();
    return Container(
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: const BoxDecoration(
        color: Ink.card,
        borderRadius: Corners.r16,
      ),
      child: Row(children: cells),
    );
  }
}
