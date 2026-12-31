import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart' as apple;
import 'package:fantasy_weather/game/design/design.dart' show Ink;
import 'package:fantasy_weather/game/design/telemetry.dart';
import 'package:fantasy_weather/game/game_controller.dart';
import 'package:fantasy_weather/game/globe_link.dart';
import 'package:fantasy_weather/game/repository.dart';
import 'package:fantasy_weather/game/shell.dart';
import 'package:fantasy_weather/globe/controller.dart';
import 'package:fantasy_weather/weather/source.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

// The native network switch controls terrain. Flutter fetches imagery and
// station reports independently, even when the renderer uses a fixed UTC.
// Keep the normal game mode (including bar selection and touch handling).
// An empty cache with recent check times leaves both repositories on the
// packaged observations for the entire test. The live caches stay untouched.
final class GameWeatherFixture extends IOOverrides {
  GameWeatherFixture._(this.directory);

  final Directory directory;

  @override
  Directory getSystemTempDirectory() => directory;

  static Future<GameWeatherFixture> create(Directory root) async {
    final temp = await root.createTemp('paired-game-');
    final cache = await Directory('${temp.path}/earth-maps-v1').create();
    final checked = DateTime.now().subtract(const Duration(seconds: 1));
    for (final name in [
      for (final layer in WeatherLayer.values) layer.name,
      'stations',
    ]) {
      final file = await File('${cache.path}/$name.check').create();
      await file.setLastModified(checked);
    }
    return GameWeatherFixture._(temp);
  }
}

// An additional controlled layout for numerical comparisons. The actual
// launches call game.main() and retain each OS's own safe area and bars.
Future<VoidCallback> matchedLayout(
  Widget Function(PlatformViewCreatedCallback) earthView,
) async {
  final sample = await SampleLeagueRepository.load();
  final controller = GlobeController();
  final globe = NativeGlobe(controller);
  final state = GameController(repository: sample, globe: globe);
  controller.onTelemetry = Telemetry.event;
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  const padding = EdgeInsets.only(top: 62, bottom: 34);
  runApp(
    apple.CupertinoApp(
      debugShowCheckedModeBanner: false,
      theme: const apple.CupertinoThemeData(
        brightness: Brightness.dark,
        primaryColor: Ink.accentBright,
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(padding: padding, viewPadding: padding),
        child: child!,
      ),
      // Hold both the navigation clearance and safe area constant in these
      // cases. target and menu exercise the unmodified app defaults.
      home: GameShell(
        game: state,
        background: earthView(controller.attach),
        clearFoot: false,
      ),
    ),
  );
  return () {
    state.dispose();
    globe.dispose();
    controller.dispose();
    sample.dispose();
  };
}
