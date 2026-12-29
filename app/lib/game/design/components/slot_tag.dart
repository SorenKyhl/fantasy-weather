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
  Widget build(BuildContext context) => TagPill(
    short && slot == Slot.flex ? 'Any' : slot.label,
    fill: Ink.slot(slot),
    ink: slot == Slot.bench ? Ink.text : Ink.bar,
    size: large ? TagSize.large : TagSize.small,
  );
}
