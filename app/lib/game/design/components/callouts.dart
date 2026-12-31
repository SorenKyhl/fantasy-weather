import 'package:flutter/widgets.dart';

import '../design.dart';

/// An amount beside the top of a bar. Teal is the manager's own team. The
/// opponent is white.
class BarCallout extends StatelessWidget {
  const BarCallout(this.text, {super.key, required this.mine});

  final String text;
  final bool mine;

  @override
  Widget build(BuildContext context) => Container(
    height: 26,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: mine ? Ink.accent : Ink.text,
      borderRadius: Corners.pill,
    ),
    child: Text(text, style: Txt.numCallout.tint(Ink.bar)),
  );
}

/// A readout of a measurement, for review. A tap closes it.
class Readout extends StatelessWidget {
  const Readout(this.text, {super.key, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tap(
    id: 'tools.readout',
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: const BoxDecoration(
        color: Ink.pill,
        borderRadius: Corners.r16,
      ),
      child: Text(text, style: Txt.mono),
    ),
  );
}
