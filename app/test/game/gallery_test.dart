import 'package:fantasy_weather/game/design/design.dart';
import 'package:fantasy_weather/game/gallery.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  setUpAll(loadFonts);

  test('each gallery entry has its own name', () {
    final files = [for (final entry in galleryEntries) entry.file];
    expect(files.toSet(), hasLength(files.length));
  });

  // One golden for each component in each state: the reference that the
  // design is compared with. A golden holds the app's own earlier output,
  // so it finds an unplanned change.
  for (final entry in galleryEntries) {
    testWidgets('golden: ${entry.component}, ${entry.state}', (tester) async {
      tester.view.physicalSize = const Size(780, 1200);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final league = sampleLeague();
      Widget frame() => Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(size: Size(390, 600)),
          // No limit on height, as in the gallery's own list.
          child: SingleChildScrollView(
            child: RepaintBoundary(
              key: const ValueKey('entry'),
              child: ColoredBox(
                color: Ink.ground,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(width: 358, child: entry.build(league)),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(frame());
      // The still globe must be decoded before the frame that is compared.
      await tester.runAsync(
        () => precacheImage(
          const AssetImage('assets/ui/dim-globe.jpg'),
          tester.element(find.byKey(const ValueKey('entry'))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byKey(const ValueKey('entry')),
        matchesGoldenFile('goldens/components/${entry.file}.png'),
      );
    });
  }
}
