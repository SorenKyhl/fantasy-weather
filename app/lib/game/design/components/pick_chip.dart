import 'package:flutter/widgets.dart';

import '../design.dart';

/// A city the manager picked, in the draft's strip.
class PickChip extends StatelessWidget {
  const PickChip(this.name, {super.key});

  final String name;

  @override
  Widget build(BuildContext context) => Container(
    height: 32,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: Ink.accent,
      borderRadius: Corners.pill,
    ),
    child: Text(name, maxLines: 1, style: Txt.chip.tint(Ink.bar)),
  );
}
