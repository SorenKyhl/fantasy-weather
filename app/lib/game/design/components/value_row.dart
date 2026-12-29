import 'package:flutter/widgets.dart';

import '../design.dart';

/// A soft label and one number, under a hairline: the foot of a card.
class ValueRow extends StatelessWidget {
  const ValueRow({super.key, required this.label, required this.value});

  final String label, value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(top: 16),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: Ink.rule)),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: Txt.body.tint(Ink.soft)),
        Text(value, style: Txt.numRowWin),
      ],
    ),
  );
}
