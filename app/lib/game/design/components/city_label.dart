import 'package:flutter/widgets.dart';

import '../design.dart';

/// A city's name and points, pinned beside its bar.
class CityLabel extends StatelessWidget {
  const CityLabel({
    super.key,
    required this.name,
    this.value,
    this.mine = true,
    this.onTap,
  });

  final String name;

  /// Its points. Without them the label is the name alone.
  final String? value;
  final bool mine;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: value == null ? name : '$name, $value points',
    excludeSemantics: true,
    child: Tap(
      id: 'globe.label',
      data: {'city': name, 'mine': mine},
      onTap: onTap,
      // The pill is 26 high. The padding makes the target 44.
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Container(
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: const BoxDecoration(
            color: Ink.pill,
            borderRadius: Corners.pill,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(name, maxLines: 1, style: Txt.captionBold),
              if (value case final value?) ...[
                const SizedBox(width: 6),
                Text(
                  value,
                  maxLines: 1,
                  // The opponent is a neutral, never coral.
                  style: Txt.numLabel.tint(mine ? Ink.accentBright : Ink.text),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
