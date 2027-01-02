import 'package:flutter/widgets.dart';

import '../design.dart';

/// A tray of the toys of a team's cities. The cities after the first
/// [count] sit out of the week: their toys are dim.
class CityTray extends StatelessWidget {
  const CityTray(this.cities, {super.key, this.count = 7});

  final List<String> cities;

  /// How many of the cities count.
  final int count;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      height: Sizes.tray,
      padding: const EdgeInsets.symmetric(horizontal: Space.s8),
      decoration: const BoxDecoration(
        color: Ink.well,
        borderRadius: Corners.r16,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final (i, city) in cities.indexed)
            Flexible(
              child: Opacity(
                opacity: i < count ? 1 : Motion.aside,
                child: FittedBox(child: CityToy(city, size: Sizes.trayToy)),
              ),
            ),
        ],
      ),
    ),
  );
}
