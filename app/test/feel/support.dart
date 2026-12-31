// What the lab's tests share: a phone of any size, and the way into a page
// through the lab's door.
import 'package:fantasy_weather/feel/feel_lab.dart';
import 'package:fantasy_weather/feel/feel_menu.dart';
import 'package:fantasy_weather/feel/feel_parts.dart';
import 'package:fantasy_weather/globe/cast.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The two small phones: 320 by 568 and 375 by 667 points, each with a
/// status bar of 20 points and no inset at its foot.
const smallPhones = [Size(320, 568), Size(375, 667)];
const smallInsets = EdgeInsets.only(top: 20);

/// A phone of [size] with [padding] that shows [child].
Widget phone(Size size, EdgeInsets padding, Widget child) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(size: size, padding: padding),
    child: child,
  ),
);

void usePhoneOf(WidgetTester tester, Size size) {
  tester.view
    ..physicalSize = size * 3
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Opens the lab through its door over the look development controls,
/// under the shell's "Back to the game" button, and opens [page] from the
/// lab's menu with a tap. [around] wraps the door.
Future<void> openInDoor(
  WidgetTester tester,
  Size size,
  EdgeInsets padding,
  FeelPage page, {
  GlobeCast? cast,
  Widget Function(Widget door)? around,
}) async {
  usePhoneOf(tester, size);
  final door = FeelDoor(
    key: ValueKey((size, page.look, page.board, page.moment)),
    button: true,
    cast: cast,
    child: const SizedBox.expand(),
  );
  await tester.pumpWidget(
    phone(size, padding, around == null ? door : around(door)),
  );
  await tester.tap(find.text('Game feel lab'));
  await tester.pump(const Duration(milliseconds: 400));
  final list = find.byType(Scrollable).first;
  // The row over the link, which is one of a kind: the look's rule, or
  // the moment's effect. The link is the first one under it.
  final Finder over, links;
  if (page.board case final board?) {
    over = find.text(page.look.rule);
    links = find.text(board.title);
  } else {
    over = find.text(page.moment!.effect);
    links = find.text('Play in ${page.look.letter}');
  }
  await tester.scrollUntilVisible(over, 120, scrollable: list);
  await tester.pump();
  // Up to the middle of the screen, so that the link is on it.
  final lift = tester.getRect(over).top - size.height * 0.45;
  if (lift > 0) await tester.drag(list, Offset(0, -lift));
  await tester.pump(const Duration(milliseconds: 100));
  final from = tester.getRect(over).bottom;
  final link =
      [
            for (final element in links.evaluate())
              tester.getRect(find.byElementPredicate((it) => it == element)),
          ]
          .where((rect) => rect.top >= from - 1)
          .reduce(
            (a, b) =>
                a.top < b.top || (a.top == b.top && a.left < b.left) ? a : b,
          );
  // The row of the lab's controls is over the page, at the top.
  await tester.tapAt(link.center);
  await tester.pump();
  expect(find.byType(FeelButton), findsWidgets);
}
