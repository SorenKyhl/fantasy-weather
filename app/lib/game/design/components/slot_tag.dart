import 'package:flutter/widgets.dart';

import '../../model.dart';
import '../design.dart';

/// The place a city holds: RAIN, SNOW, TEMP, ANY WEATHER or SITS OUT.
class SlotTag extends StatelessWidget {
  const SlotTag(this.slot, {super.key, this.large = false, this.short = false});

  final Slot slot;
  final bool large;

  /// "ANY" where the column between two cities has no room for more.
  final bool short;

  @override
  Widget build(BuildContext context) => Container(
    height: large ? 22 : 20,
    padding: EdgeInsets.symmetric(horizontal: large ? 8 : 7),
    decoration: BoxDecoration(color: Ink.slot(slot), borderRadius: Corners.r6),
    child: Center(
      widthFactor: 1,
      child: Text(
        (short && slot == Slot.flex ? 'Any' : slot.label).toUpperCase(),
        maxLines: 1,
        style: (large ? Txt.tagLarge : Txt.tag).tint(
          slot == Slot.bench ? Ink.text : Ink.bar,
        ),
      ),
    ),
  );
}
