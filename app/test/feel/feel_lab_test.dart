// The game-feel lab: every board and every moment builds in every look,
// at every point of its clock, and with Reduce Motion.
import 'package:fantasy_weather/feel/feel_look.dart';
import 'package:fantasy_weather/feel/feel_menu.dart';
import 'package:fantasy_weather/feel/feel_moment.dart';
import 'package:fantasy_weather/feel/feel_screens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../game/support.dart';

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
}
