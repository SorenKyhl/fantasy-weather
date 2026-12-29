import 'package:flutter/widgets.dart';

import '../design.dart';

/// A pick still to make: its number in a ring.
class PickSlot extends StatelessWidget {
  const PickSlot(this.number, {super.key, required this.next});

  final int number;
  final bool next;

  @override
  Widget build(BuildContext context) => Container(
    width: 22,
    height: 22,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      border: Border.all(color: next ? Ink.accentBright : Ink.line, width: 1.5),
      shape: BoxShape.circle,
    ),
    child: Text(
      '$number',
      style: Txt.numTiny.tint(next ? Ink.accentBright : Ink.dim),
    ),
  );
}
