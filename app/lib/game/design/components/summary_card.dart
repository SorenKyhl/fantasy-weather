import 'package:flutter/widgets.dart';

import '../design.dart';

/// One line that opens something: a soft lead, the fact, a number.
class SummaryCard extends StatelessWidget {
  const SummaryCard({
    super.key,
    required this.lead,
    required this.text,
    required this.number,
    required this.label,
    required this.onTap,
  });

  final String lead, text, number, label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 50,
        padding: const EdgeInsets.only(left: 16, right: 10),
        decoration: const BoxDecoration(
          color: Ink.panel,
          borderRadius: Corners.r16,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: lead,
                  style: Txt.body.tint(Ink.soft),
                  children: [
                    TextSpan(text: text, style: Txt.body),
                    TextSpan(text: number, style: Txt.numInline),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const GameIconView(GameIcon.forward, color: Ink.dim),
          ],
        ),
      ),
    ),
  );
}
