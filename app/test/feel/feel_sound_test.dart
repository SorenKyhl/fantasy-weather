import 'dart:async';
import 'dart:io';

import 'package:fantasy_weather/feel/feel_sound.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A fake of the audio plugin and of the app's own audio channel: what
/// was asked of the phone, in order.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final asked = <String>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    asked.clear();
    for (final name in [
      'xyz.luan/audioplayers',
      'xyz.luan/audioplayers.global',
    ]) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (call) async {
        asked.add(call.method);
        // The plugin says "prepared" after it took a source.
        if (call.method.startsWith('setSource')) {
          final id = (call.arguments as Map)['playerId'] as String;
          scheduleMicrotask(
            () => messenger.handlePlatformMessage(
              'xyz.luan/audioplayers/events/$id',
              const StandardMethodCodec().encodeSuccessEnvelope({
                'event': 'audio.onPrepared',
                'value': true,
              }),
              (_) {},
            ),
          );
        }
        return call.method == 'getDuration' ||
                call.method == 'getCurrentPosition'
            ? 0
            : null;
      });
    }
    // Where the plugin keeps its copies of the sound files.
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => Directory.systemTemp.createTempSync('feel').path,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('fantasy_weather/audio'),
      (call) async {
        expect(call.arguments, isNull);
        asked.add('session.${call.method}');
        return null;
      },
    );
  });

  test('a lab that never opened releases nothing', () async {
    expect(FeelSound.warmed, isFalse);
    await FeelSound.close();
    expect(asked, isEmpty);
  });

  test('closing a used lab stops the players, then releases on iOS', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await FeelSound.warm();
    expect(FeelSound.problem.value, isNull);
    FeelSound.play(Sfx.press);
    asked.clear();
    await FeelSound.close();
    // The start that was on its way ended first, every player stopped,
    // and the release came last, one time.
    expect(asked.where((m) => m == 'session.release'), hasLength(1));
    expect(asked.last, 'session.release');
    expect(asked.where((m) => m == 'stop').length, greaterThanOrEqualTo(6));

    // Closed: a sound starts nothing, and a second close asks nothing.
    asked.clear();
    FeelSound.play(Sfx.tap);
    await FeelSound.close();
    expect(asked, isEmpty);
  });

  test('a lab opened again at once keeps its session', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await FeelSound.warm();
    FeelSound.play(Sfx.press);
    asked.clear();
    final closing = FeelSound.close();
    await FeelSound.warm();
    await closing;
    expect(asked, isNot(contains('session.release')));
    // And it plays again.
    asked.clear();
    FeelSound.play(Sfx.tap);
    await Future<void>.delayed(Duration.zero);
    expect(asked, isNotEmpty);
    await FeelSound.close();
  });

  test(
    'Android releases nothing, and a missing native side is quiet',
    () async {
      await FeelSound.warm();
      asked.clear();
      await FeelSound.close();
      expect(asked, isNot(contains('session.release')));

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      messenger.setMockMethodCallHandler(
        const MethodChannel('fantasy_weather/audio'),
        null,
      );
      await FeelSound.warm();
      await expectLater(FeelSound.close(), completes);
    },
  );
}
