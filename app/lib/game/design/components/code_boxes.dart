import 'package:flutter/widgets.dart';

import '../design.dart';

/// An invite code, one box for each character. A box with no character
/// yet is empty, and [active] has the accent's border: the next character
/// goes there. With [error] every border is red.
class CodeBoxes extends StatelessWidget {
  const CodeBoxes({
    super.key,
    required this.code,
    required this.length,
    this.active,
    this.error = false,
  });

  final String code;

  /// How many characters a full code has.
  final int length;

  /// The box that takes the next character, while the keyboard is up.
  final int? active;
  final bool error;

  /// The widest a box gets, and the room between two boxes.
  static const widest = 52.0, gap = 8.0;

  /// A box is this much taller than wide.
  static const tall = 1.2;

  /// The thick lower edge of a box.
  static const lip = 4.0;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Invite code ${code.split('').join(' ')}',
    excludeSemantics: true,
    child: LayoutBuilder(
      builder: (context, box) {
        final room = (box.maxWidth - gap * (length - 1)) / length;
        final width = room < widest ? room : widest;
        Color edge(int i) => error
            ? Ink.error
            : i == active
            ? Ink.accent
            : Ink.line;
        return Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < length; i++) ...[
              if (i > 0) const SizedBox(width: gap),
              AnimatedContainer(
                duration: Motion.quick,
                curve: Motion.ease,
                width: width,
                height: width * tall,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Ink.well,
                  borderRadius: Corners.r12,
                  // A small tray: its lower edge is thick, like a slab.
                  border: Border(
                    top: BorderSide(width: 2, color: edge(i)),
                    left: BorderSide(width: 2, color: edge(i)),
                    right: BorderSide(width: 2, color: edge(i)),
                    bottom: BorderSide(width: lip, color: edge(i)),
                  ),
                ),
                child: i < code.length
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(code[i], style: Txt.amount),
                      )
                    : null,
              ),
            ],
          ],
        );
      },
    ),
  );
}
