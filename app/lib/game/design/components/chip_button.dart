import 'package:flutter/widgets.dart';

import '../design.dart';

/// A chip that does something: the week (it opens the week menu). The chip
/// is 30 high and its target is 44.
class ChipButton extends StatelessWidget {
  const ChipButton(
    this.text, {
    super.key,
    required this.id,
    this.data,
    required this.label,
    required this.onTap,
    this.accent = false,
    this.menu = false,
  });

  final String text;

  /// What a screen reader says: the text alone can be too short.
  final String label;

  /// The control's name in the record, and what else it says.
  final String id;
  final Map<String, Object>? data;
  final VoidCallback onTap;

  /// Its text in the accent colour: the week it names is not the week in
  /// play.
  final bool accent;

  /// Two small chevrons at its end: it opens a menu.
  final bool menu;

  static const height = 30.0;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: Tap(
      id: id,
      data: data,
      onTap: onTap,
      press: true,
      child: SizedBox(
        height: 44,
        child: Center(
          widthFactor: 1,
          child: Container(
            height: height,
            padding: EdgeInsets.only(left: 12, right: menu ? 9 : 12),
            decoration: const BoxDecoration(
              color: Ink.rule,
              borderRadius: Corners.pill,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  text,
                  maxLines: 1,
                  style: Txt.link.tint(accent ? Ink.accentBright : Ink.text),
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
