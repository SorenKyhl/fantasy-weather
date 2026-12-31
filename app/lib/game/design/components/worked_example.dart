import 'package:flutter/widgets.dart';

import '../../model.dart';
import '../design.dart';

/// One real city's week as a sum, step by step: what the weather did, the
/// rate, and the points that came of it.
class WorkedExample extends StatelessWidget {
  const WorkedExample({
    super.key,
    required this.city,
    required this.slot,
    required this.steps,
    required this.points,
  });

  final String city;
  final Slot slot;

  /// Each step of the sum: what it is, and its amount.
  final List<(String, String)> steps;

  /// "36.5".
  final String points;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label:
        '$city, ${slot.label}: '
        '${[for (final (what, amount) in steps) '$what $amount'].join(', ')}, '
        '$points points',
    excludeSemantics: true,
    child: Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: const BoxDecoration(
        color: Ink.panel,
        borderRadius: Corners.r20,
      ),
      child: Column(
        children: [
          Row(
            children: [
              CityToy(city),
              const SizedBox(width: 12),
              Expanded(child: Text(city, style: Txt.leadBlack)),
              SlotTag(slot),
            ],
          ),
          const SizedBox(height: 8),
          for (final (what, amount) in steps)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(what, style: Txt.bodySoft.tint(Ink.soft)),
                  ),
                  Text(amount, style: Txt.numRow),
                ],
              ),
            ),
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.only(top: 10),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Ink.rule)),
            ),
            child: Row(
              children: [
                const Expanded(child: Text('Points', style: Txt.bodyBlack)),
                Text(points, style: Txt.numRowWin.tint(Ink.accentBright)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
