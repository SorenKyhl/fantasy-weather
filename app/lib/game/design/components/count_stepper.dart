import 'package:flutter/widgets.dart';

import '../design.dart';

/// A count that a person changes one step at a time: a minus, the number
/// in a tray, a plus. It goes through [values] in order, and a button at
/// the end of the list is dim.
class CountStepper extends StatelessWidget {
  const CountStepper({
    super.key,
    required this.id,
    required this.value,
    required this.values,
    required this.unit,
    required this.onChanged,
  });

  /// The control's name in the record. Its record says the step and the
  /// new count.
  final String id;
  final int value;

  /// Every count that can be chosen, lowest first.
  final List<int> values;

  /// What is counted, for a screen reader: "players".
  final String unit;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final at = values.indexOf(value);
    Widget step(GameIcon icon, int by, String label) {
      final to = at + by;
      final can = to >= 0 && to < values.length;
      return Opacity(
        opacity: can ? 1 : Motion.aside,
        child: RoundButton(
          icon,
          id: id,
          data: {'step': by, 'to': can ? values[to] : value},
          label: label,
          size: 44,
          color: Ink.second,
          onTap: can ? () => onChanged(values[to]) : () {},
        ),
      );
    }

    return Semantics(
      container: true,
      label: '$value $unit',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          step(GameIcon.minus, -1, 'Fewer $unit'),
          Container(
            width: 64,
            height: 48,
            margin: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Ink.well,
              borderRadius: Corners.r12,
            ),
            child: ExcludeSemantics(
              child: CountText(
                value.toDouble(),
                text: '$value',
                style: Txt.amount,
              ),
            ),
          ),
          step(GameIcon.plus, 1, 'More $unit'),
        ],
      ),
    );
  }
}
