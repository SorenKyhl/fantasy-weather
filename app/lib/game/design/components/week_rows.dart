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
    required this.physics,
    required this.onCity,
    required this.onPair,
    this.onHandle,
  });

  final League league;
  final ScrollController scroll;

  /// The sheet moves the list: the list takes no drag of its own.
  final ScrollPhysics physics;
  final ValueChanged<String> onCity;

  /// A tap on a row whose two cities can be compared: its index, and where
  /// the row is on the screen.
  final void Function(int index, Rect at) onPair;

  /// A tap on the handle: the sheet goes down to its handle, or comes
  /// back from it.
  final VoidCallback? onHandle;

  /// The sheet's rest heights: the handle alone, two rows, five, and all
  /// of them.
  static const handle = Grabber.height;
  static const short = Grabber.height + 2 * WeekRow.height;
  static const tall = Grabber.height + 5 * WeekRow.height;

  /// The height that shows every row of [count].
  static double full(int count) => Grabber.height + count * WeekRow.height;

  /// One row under the grabber: the caption of a duel.
  static const caption = Grabber.height + WeekRow.height;

  @override
  Widget build(BuildContext context) => Glass(
    key: const ValueKey('week-rows'),
    tint: Ink.glassSheet,
    corners: Corners.sheetTop,
    // The grabber is a part of the sheet, not of the list: it never leaves
    // the sheet's top edge.
    child: Column(
      children: [
        Semantics(
          button: true,
          label: 'Cities',
          hint: 'Shows or hides the list',
          child: Tap(
            id: 'week.handle',
            onTap: onHandle,
            child: const Grabber(),
          ),
        ),
        Expanded(
          child: ListView(
            controller: scroll,
            physics: physics,
            padding: const EdgeInsets.symmetric(horizontal: Space.screen),
            children: [
              for (final (i, (mine, theirs)) in league.rows.indexed)
                // Another week changes each row in its own place.
                AnimatedSwitcher(
                  duration: Motion.week,
                  child: Builder(
                    // The same pair in another week keeps its row: its scores
                    // roll.
                    key: ValueKey((mine.name, theirs.name)),
                    builder: (context) => WeekRow(
                      mine: mine,
                      theirs: theirs,
                      started: league.day > 0,
                      first: i == 0,
                      onCity: onCity,
                      onRow: league.comparable((mine, theirs))
                          ? () {
                              final box =
                                  context.findRenderObject()! as RenderBox;
                              onPair(
                                i,
                                box.localToGlobal(Offset.zero) & box.size,
                              );
                            }
                          : null,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}
