import 'package:flutter/widgets.dart';

import '../../model.dart';
import '../design.dart';

/// A city that can be picked in the draft: its best weather type and what it
/// usually scores in a week.
class PickRow extends StatelessWidget {
  const PickRow({
    super.key,
    required this.city,
    required this.selected,
    required this.onTap,
  });

  final CityInfo city;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final usual = city.usual!.round();
    return Semantics(
      button: true,
      selected: selected,
      label: '${city.name}, ${city.usualKind.label}, usually $usual a week',
      excludeSemantics: true,
      child: Tap(
        id: 'draft.city',
        data: {'city': city.name, 'selected': !selected},
        onTap: onTap,
        child: Container(
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? Ink.accentPicked : null,
            border: Border.all(
              color: selected ? Ink.accent : Ink.clear,
              width: 1.5,
            ),
            borderRadius: Corners.r14,
          ),
          child: Row(
            children: [
              CityToy(city.name),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  city.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Txt.row,
                ),
              ),
              SizedBox(
                width: 70,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SlotTag(Slot.values.byName(city.usualKind.name)),
                ),
              ),
              SizedBox(
                width: 40,
                child: Text(
                  '$usual',
                  textAlign: TextAlign.right,
                  style: Txt.numRowWin,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
