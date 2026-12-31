// The game-feel lab: every board and every moment builds in every look,
// at every point of its clock, and with Reduce Motion.
import 'package:fantasy_weather/feel/feel_look.dart';
import 'package:fantasy_weather/feel/feel_menu.dart';
import 'package:fantasy_weather/feel/feel_moment.dart';
import 'package:fantasy_weather/feel/feel_screens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../game/support.dart';
import 'support.dart';

Future<void> show(WidgetTester tester, FeelPage page, {bool? reduced}) async {
  tester.view
    ..physicalSize = const Size(1260, 2736)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(
          size: Size(420, 912),
          padding: EdgeInsets.only(top: 62, bottom: 34),
        ),
        child: FeelLabView(
          key: ValueKey(page),
          first: page,
          bare: true,
          reduced: reduced,
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(loadFonts);

  for (final look in FeelLook.all) {
    testWidgets('look ${look.letter}: the four boards build', (tester) async {
      for (final board in FeelBoard.values) {
        await show(tester, FeelPage.board(look, board));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: board.name);
      }
    });

    for (final moment in FeelMoment.values) {
      testWidgets('look ${look.letter}: ${moment.name} plays', (tester) async {
        await show(tester, FeelPage.moment(moment, look: look));
        for (var ms = 0; ms < moment.length + 1400; ms += 16) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(tester.takeException(), isNull, reason: 'at $ms ms');
        }
      });
    }
  }

  for (final moment in FeelMoment.values) {
    testWidgets('${moment.name} has a still for Reduce Motion', (tester) async {
      await show(tester, FeelPage.moment(moment), reduced: true);
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
      // One cue of each moment speaks on the still.
      expect(moment.cues.where((cue) => cue.still), hasLength(1));
    });
  }

  // ---- Small phones: 320 by 568 and 375 by 667 ----------------------------
  //
  // With the lab's own controls on, and in the lab's door under the
  // shell's "Back to the game" button. Nothing overflows and nothing
  // throws: the page gets smaller as a whole.

  Future<void> small(
    WidgetTester tester,
    Size size,
    FeelPage page, {
    bool? reduced,
  }) async {
    usePhoneOf(tester, size);
    await tester.pumpWidget(
      phone(
        size,
        smallInsets,
        FeelLabView(key: ValueKey((page, size)), first: page, reduced: reduced),
      ),
    );
  }

  Future<void> play(WidgetTester tester, FeelMoment moment) async {
    for (var ms = 0; ms < moment.length + 1400; ms += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.takeException(), isNull, reason: 'at $ms ms');
    }
  }

  for (final size in smallPhones) {
    final name = '${size.width.round()} by ${size.height.round()}';
    for (final look in FeelLook.all) {
      testWidgets('$name, look ${look.letter}: the four boards fit, with the '
          'controls and in the door', (tester) async {
        for (final board in FeelBoard.values) {
          await small(tester, size, FeelPage.board(look, board));
          await tester.pump();
          expect(tester.takeException(), isNull, reason: board.name);
          await openInDoor(
            tester,
            size,
            smallInsets,
            FeelPage.board(look, board),
          );
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.takeException(), isNull, reason: 'door ${board.name}');
          expect(find.text('Lab'), findsOneWidget);
        }
      });

      for (final moment in FeelMoment.values) {
        testWidgets('$name, look ${look.letter}: ${moment.name} plays with '
            'the controls, in the door and with Reduce Motion', (tester) async {
          final page = FeelPage.moment(moment, look: look);
          await small(tester, size, page);
          await play(tester, moment);
          // The controls are on the screen, and the cost is in their row.
          final again = tester.getRect(find.text('Again'));
          expect(again.bottom, lessThanOrEqualTo(size.height));
          await openInDoor(tester, size, smallInsets, page);
          await play(tester, moment);
          // In the door the controls are over the shell's button, which
          // is 87 under the top, and the page has the foot of the screen.
          expect(tester.getRect(find.text('Again')).bottom, lessThan(87));
          await small(tester, size, page, reduced: true);
          await tester.pump(const Duration(milliseconds: 800));
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
