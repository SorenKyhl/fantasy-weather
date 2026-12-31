// The lab's sounds stay behind its door: with the lab closed nothing
// loads an audio player, and only the lab's own files reach the sound.
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';

import 'package:fantasy_weather/feel/feel_sound.dart';
import 'package:fantasy_weather/feel/feel_lab.dart';
import 'package:fantasy_weather/feel/feel_look.dart';
import 'package:fantasy_weather/feel/feel_menu.dart';
import 'package:fantasy_weather/feel/feel_parts.dart';
import 'package:fantasy_weather/feel/feel_screens.dart';
import 'package:flutter/foundation.dart';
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
    await tester.tap(find.text('Lab'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Play table'), findsWidgets);
  });

  for (final look in FeelLook.all) {
    testWidgets('look ${look.letter}: a small phone cuts no board', (
      tester,
    ) async {
      // 360 by 800 with a navigation bar, as on a small Android phone, and
      // with the lab's own controls over the page.
      tester.view
        ..physicalSize = const Size(1080, 2400)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      for (final board in FeelBoard.values) {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 800),
                padding: EdgeInsets.only(top: 28, bottom: 48),
              ),
              child: FeelLabView(
                key: ValueKey(board),
                first: FeelPage.board(look, board),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull, reason: board.name);
      }
    });
  }

  testWidgets('the open lab starts under the shell’s Back button', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 2400)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(
            size: Size(360, 800),
            padding: EdgeInsets.only(top: 44, bottom: 48),
          ),
          child: FeelDoor(button: true, child: SizedBox.expand()),
        ),
      ),
    );
    await tester.tap(find.text('Lab'));
    await tester.pump(const Duration(milliseconds: 400));
    // The button's lower edge in the shell: 44 + 15 + 52 + 44 = 155.
    expect(
      tester.getTopLeft(find.text('GAME FEEL').first).dy,
      greaterThan(155),
    );
    await tester.tap(find.text('Welcome').first);
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a drag that starts on a button presses nothing', (tester) async {
    tester.view
      ..physicalSize = const Size(1260, 2736)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(size: Size(420, 912)),
          child: FeelLabView(),
        ),
      ),
    );
    await tester.drag(find.text('Welcome').first, const Offset(0, -60));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('GAME FEEL'), findsWidgets);
    expect(find.text('Sound on'), findsOneWidget);
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    test('the audio context builds on ${platform.name}: ambient, no focus', () {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final context = FeelSound.context;
      // Ambient obeys the silent switch and mixes by itself: an explicit
      // option there is refused by the plugin.
      expect(context.iOS.category, AVAudioSessionCategory.ambient);
      expect(context.iOS.options, isEmpty);
      expect(context.android.audioFocus, AndroidAudioFocus.none);
      expect(context.toJson, returnsNormally);
    });
  }

  test('each sound of the set has its file', () {
    for (final sfx in Sfx.values) {
      expect(
        File('assets/ui/sfx/${sfx.name}.wav').existsSync(),
        isTrue,
        reason: sfx.name,
      );
    }
    expect(Sfx.values, hasLength(13));
  });

  testWidgets('the closed lab’s button stays left of Back, in its row', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 2400)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(
            size: Size(360, 800),
            padding: EdgeInsets.only(top: 44, bottom: 48),
          ),
          child: FeelDoor(button: true, child: SizedBox.expand()),
        ),
      ),
    );
    final button = tester.getRect(find.byType(FeelButton));
    // The shell's button is 44 high from 111, and about 140 wide in the
    // middle of 360: it starts near 110.
    expect(button.top, 111);
    expect(button.bottom, lessThanOrEqualTo(155 + 6));
    expect(button.right, lessThan(100));
  });

  test('a normal release build holds no lab: each door is behind the '
      'compile-time flag', () {
    final main = File('lib/main.dart').readAsStringSync();
    // The flag is a constant, so the compiler drops the lab's code.
    expect(
      main,
      contains(
        "const _lookDev = !kReleaseMode || bool.fromEnvironment('LOOKDEV');",
      ),
    );
    // Each FeelDoor in main.dart stands in an expression that the flag
    // selects.
    final doors = RegExp(r'FeelDoor\(').allMatches(main).length;
    final gated = RegExp(
      r'_lookDev\s*\?[^;]*?FeelDoor\(',
      dotAll: true,
    ).allMatches(main).length;
    expect(doors, 2);
    expect(gated, doors);
    // And nothing else outside the lab reaches into it.
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      if (file.path.startsWith('lib/feel/') || file.path == 'lib/main.dart') {
        continue;
      }
      expect(
        file.readAsStringSync(),
        isNot(contains('feel/feel_')),
        reason: file.path,
      );
    }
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
