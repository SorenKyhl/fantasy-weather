import 'package:flutter/widgets.dart';

import '../design.dart';

/// A chip that does something: the week (it opens the week menu), or "Now"
/// (back to the week in play). The chip is 36 high and its target is 44.
class ChipButton extends StatelessWidget {
  const ChipButton(
    this.text, {
    super.key,
    required this.label,
    required this.onTap,
    this.accent = false,
    this.menu = false,
  });

  final String text;

  /// What a screen reader says: the text alone can be too short.
  final String label;
  final VoidCallback onTap;

  /// In the accent colour: it goes back to now.
  final bool accent;

  /// Two small chevrons at its end: it opens a menu.
  final bool menu;

  static const height = 36.0;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        height: 44,
        child: Center(
          widthFactor: 1,
          child: Container(
            height: height,
            padding: EdgeInsets.only(left: 14, right: menu ? 10 : 14),
            decoration: BoxDecoration(
              color: accent ? Ink.accentWash : Ink.pop,
              borderRadius: Corners.pill,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  text,
                  maxLines: 1,
                  style: Txt.small.tint(accent ? Ink.accentBright : Ink.text),
                ),
                if (menu) ...[
                  const SizedBox(width: 6),
                  const GameIconView(GameIcon.upDown, color: Ink.soft),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
