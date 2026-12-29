import 'package:flutter/widgets.dart';

import '../../model.dart';
import '../design.dart';

/// The rows of This week in a glass sheet: a grabber, then my city and
/// theirs for each place.
class WeekRows extends StatelessWidget {
  const WeekRows({
    super.key,
    required this.league,
    required this.scroll,
    required this.onCity,
  });

  final League league;
  final ScrollController scroll;
  final ValueChanged<String> onCity;

  /// The sheet's two rest heights: two rows, and five.
  static const short = Grabber.height + 2 * WeekRow.height;
  static const tall = Grabber.height + 5 * WeekRow.height;

  @override
  Widget build(BuildContext context) => Glass(
    key: const ValueKey('week-rows'),
    tint: Ink.glassSheet,
    corners: Corners.sheetTop,
    child: ListView(
      controller: scroll,
      padding: const EdgeInsets.symmetric(horizontal: Space.screen),
      children: [
        const Grabber(),
        for (final (i, (mine, theirs)) in league.rows.indexed)
          // Another week changes each row in its own place.
          AnimatedSwitcher(
            duration: Motion.week,
            child: WeekRow(
              key: ValueKey((league.week, mine.name, theirs.name)),
              mine: mine,
              theirs: theirs,
              started: league.day > 0,
              first: i == 0,
              onCity: onCity,
            ),
          ),
      ],
    ),
  );
}
