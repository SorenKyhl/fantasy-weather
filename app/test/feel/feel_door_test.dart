// The lab's sounds stay behind its door: with the lab closed nothing
// loads an audio player, and only the lab's own files reach the sound.
import 'dart:io';

import 'package:fantasy_weather/feel/feel_sound.dart';
import 'package:fantasy_weather/feel/feel_lab.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../game/support.dart';

void main() {
  setUpAll(loadFonts);

  testWidgets('a closed door loads no audio player', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: FeelDoor(child: SizedBox.expand()),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(FeelSound.warmed, isFalse);
    expect(FeelSound.played, isEmpty);
  });

  testWidgets('the button over the look development controls opens the lab', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1260, 2736)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(size: Size(420, 912)),
          child: FeelDoor(button: true, child: SizedBox.expand()),
        ),
      ),
    );
    expect(find.text('Play table'), findsNothing);
    await tester.tap(find.text('Game feel lab'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Play table'), findsWidgets);
  });

  test('only the lab reaches the sound and the audio plugin', () {
    final outside = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            !file.path.contains('lib/feel/') &&
            RegExp(r'audioplayers|FeelSound|FeelCue|Sfx\.')
                .hasMatch(file.readAsStringSync()))
          file.path,
    ];
    expect(outside, isEmpty);
    // The door itself only reads the list of what played, for a film.
    final door = File('lib/feel/feel_lab.dart').readAsStringSync();
    expect(door.contains('FeelSound.play('), isFalse);
    expect(door.contains('FeelSound.warm('), isFalse);
  });
}
