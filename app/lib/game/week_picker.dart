import 'design/design.dart';
import 'format.dart';
import 'model.dart';

/// The lines of the week menu, newest first: the week in play, then each
/// week that ended with its result. Weeks to come are not listed.
List<MenuEntry> weekEntries(League live, int shown) => [
  MenuEntry(
    id: live.week,
    title: 'Week ${live.week}',
    detail: 'Now',
    accent: true,
    checked: shown == live.week,
  ),
  for (final result in live.results.reversed)
    MenuEntry(
      id: result.week,
      title: 'Week ${result.week}',
      detail:
          '${result.result} ${points(result.score)}–${points(result.against)}',
      checked: shown == result.week,
    ),
];
