import 'package:flutter/widgets.dart';

import '../../format.dart';
import '../../model.dart';
import '../design.dart';

/// One of my cities next week: its place, its weather ahead, the app's guess.
class CityRow extends StatelessWidget {
  const CityRow({
    super.key,
    required this.name,
    required this.slot,
    required this.hint,
    required this.guess,
    required this.onTap,
    this.picked = false,
    this.height = 54,
    this.tagWidth = 114,
    this.trailing,
  });

  final String name;
  final Slot slot;
  final Hint? hint;
  final double? guess;
  final VoidCallback onTap;
  final bool picked;
  final double height, tagWidth;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: picked,
    label:
        '$name, ${slot.label}'
        '${hint == null ? '' : ', ${hint!.text}'}'
        ', ${points(guess)}',
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: picked ? Ink.accentPicked : null,
          border: Border.all(
            color: picked ? Ink.accent : Ink.clear,
            width: 1.5,
          ),
          borderRadius: Corners.r12,
        ),
        child: Row(
          children: [
            SizedBox(
              width: tagWidth,
              child: Align(
                alignment: Alignment.centerLeft,
                child: SlotTag(slot),
              ),
            ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Txt.body,
                  ),
                  if (hint != null)
                    Text(
                      hint!.text,
                      maxLines: 1,
                      style: Txt.caption.tint(hint!.quiet ? Ink.dim : Ink.soft),
                    ),
                ],
              ),
            ),
            SizedBox(
              width: 48,
              child: Text(
                points(guess),
                textAlign: TextAlign.right,
                style: Txt.numGuess.tint(slot.starts ? Ink.text : Ink.soft),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    ),
  );
}
