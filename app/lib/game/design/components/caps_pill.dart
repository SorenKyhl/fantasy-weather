import 'package:flutter/widgets.dart';

import '../design.dart';

/// A short label in capitals in a pill: the week, the pick number.
class CapsPill extends StatelessWidget {
  const CapsPill(this.text, {super.key, this.accent = false});

  final String text;

  /// In the accent colour: it counts something the manager does now.
  final bool accent;

  @override
  Widget build(BuildContext context) => Container(
    height: 30,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: accent ? Ink.accentWash : Ink.card,
      borderRadius: Corners.pill,
    ),
    child: Text(
      text.toUpperCase(),
      maxLines: 1,
      style: Txt.tagLarge.tint(accent ? Ink.accentBright : Ink.soft),
    ),
  );
}
