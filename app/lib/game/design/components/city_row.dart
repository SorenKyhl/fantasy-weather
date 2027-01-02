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
  });

  final String name;
  final Slot slot;
  final Hint? hint;
  final double? guess;
  final VoidCallback onTap;
  final bool picked;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: picked,
    label:
        '$name, ${slot.label}'
        '${hint == null ? '' : ', ${hint!.text}'}'
        '${guess == null ? '' : ', ${points(guess)}'}',
    excludeSemantics: true,
    child: Tap(
      id: 'cities.city',
      data: {'city': name, 'slot': slot.name},
      onTap: onTap,
      // The controller knows the outcome: a pick, a change or a refusal.
      haptic: Haptic.none,
      child: Container(
        height: 54,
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
              width: 114,
              child: Align(
                alignment: Alignment.centerLeft,
                child: SlotTag(slot),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: CityToy(name, size: 36),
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
              // Another place is another guess: the number rolls to it.
              child: Align(
                alignment: Alignment.centerRight,
                child: CountText(
                  guess,
                  text: points(guess),
                  end: true,
                  style: Txt.numGuess.tint(slot.starts ? Ink.text : Ink.soft),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
