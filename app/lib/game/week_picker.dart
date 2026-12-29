import 'design/design.dart';
import 'format.dart';
import 'model.dart';

/// True when the app's native side has the `pull-down-menu` view. Until
/// then the week chip opens [WeekMenu], drawn in Flutter with the same
/// lines. A widget test uses the drawn menu always.
const nativeWeekMenu = false;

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
