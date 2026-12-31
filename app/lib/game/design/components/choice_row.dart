import 'package:flutter/widgets.dart';

import '../../format.dart';
import '../../model.dart';
import '../design.dart';

/// One of my cities as a choice: its place, its guess, and a mark when it is
/// the one chosen.
class ChoiceRow extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.name,
    required this.slot,
    required this.guess,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final Slot slot;
  final double? guess;
  final bool selected;
  final VoidCallback onTap;

  static const _inset = 10.0, _mark = 36.0;

  /// From the row's end to the end of its number column.
  static const trailing = _inset + _mark;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: '$name, ${slot.label}${guess == null ? '' : ', ${points(guess)}'}',
    excludeSemantics: true,
    child: Tap(
      id: 'swap.out',
      data: {'city': name},
      onTap: onTap,
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? Ink.card : null,
          borderRadius: Corners.r14,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 120,
              child: Align(
                alignment: Alignment.centerLeft,
                child: SlotTag(slot, large: true),
              ),
            ),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Txt.row,
              ),
            ),
            SizedBox(
              width: 56,
              child: Text(
                points(guess),
                textAlign: TextAlign.right,
                style: Txt.numSwap.tint(selected ? Ink.text : Ink.soft),
              ),
            ),
            SizedBox(
              width: _mark,
              child: Align(
                alignment: Alignment.centerRight,
                child: Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? Ink.accent : null,
                    border: selected
                        ? null
                        : Border.all(color: Ink.line, width: 2),
                    shape: BoxShape.circle,
                  ),
                  child: selected
                      ? const FittedBox(
                          child: Padding(
                            padding: EdgeInsets.all(3),
                            child: GameIconView(GameIcon.check, color: Ink.bar),
                          ),
                        )
                      : null,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
