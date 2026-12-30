// Simulator-only presentation harness. The application always starts in
// lib/main.dart. Here the usual Flutter shell supplies its real insets, row
// order, weather types and scores through the same command as a human tap.
import 'dart:async';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import 'package:fantasy_weather/game/design/design.dart';
import 'package:fantasy_weather/game/game_controller.dart';
import 'package:fantasy_weather/game/globe_link.dart';
import 'package:fantasy_weather/game/model.dart';
import 'package:fantasy_weather/game/repository.dart';
import 'package:fantasy_weather/game/shell.dart';
import 'package:fantasy_weather/globe/city.dart';
import 'package:fantasy_weather/globe/controller.dart';
import 'package:fantasy_weather/globe/duel.dart';

// Dart does not expose the iOS launch environment. Put the reading in
// the simulator sandbox before launching this entry point.
final _config = File(
  '${Directory.systemTemp.parent.path}/Library/Caches/duel-study.txt',
);
final _options = _config.existsSync()
    ? _config.readAsStringSync().trim().split(' ')
    : const ['team'];
final _reading = _options.first;
final _globe = _Review();
late final GameController _game;

// Reconstruct the preceding score for these two sample rows only. The
// observed mean is rounded to tenths before scoring whole tenths from normal.
double _delta(RosterCity city) {
  final score = city.scored!;
  final days = score.daily.whereType<double>().toList();
  if (city.slot == Slot.snow) {
    return days[_reading == 'friday' ? 4 : 5] * 5;
  }
  final previous = days.sublist(0, 5);
  final mean = (10 * previous.reduce((a, b) => a + b) / 5).round() / 10;
  final before = ((score.normal! - mean).abs() * 10).round() * 0.2;
  return ((score.points! - before) * 10).round() / 10;
}

class _Review extends GlobeController {
  @override
  Future<void> focusPair({
    required DuelBar left,
    required DuelBar right,
    required EdgeInsets insets,
    DuelAid aid = DuelAid.arc,
    bool labels = true,
    DuelSegment? segment,
    double elevation = 13,
    bool animate = true,
  }) {
    final week = _game.shown!;
    final (a, b) = week.rows[_game.duel!];
    final test = switch (_reading) {
      'team' => DuelSegment.team(
        leftTotal: week.home.score,
        rightTotal: week.away.score,
      ),
      'friday' when a.name == 'Buffalo' => DuelSegment.day(
        leftDelta: _delta(a),
        rightDelta: _delta(b),
      ),
      'day' when a.name == 'Chicago' || a.name == 'Buffalo' => DuelSegment.day(
        leftDelta: _delta(a),
        rightDelta: _delta(b),
      ),
      _ => null,
    };
    File('${Directory.systemTemp.path}/duel-data.txt').writeAsStringSync(
      '${left.id} ${right.id} ${test?.toMap()}\n',
      mode: FileMode.append,
    );
    return super.focusPair(
      left: left,
      right: right,
      insets: insets,
      aid: aid,
      labels: _reading != 'bare',
      segment: test,
      elevation: elevation,
      animate: animate,
    );
  }
}

Future<void> _show() async {
  while (!_globe.ready || _game.shown == null) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  await Future<void>.delayed(const Duration(milliseconds: 1800));
  for (final name in ['Buffalo', if (_reading != 'friday') 'Chicago']) {
    _game.openDuel(_game.shown!.rows.indexWhere((r) => r.$1.name == name));
    await Future<void>.delayed(const Duration(milliseconds: 6400));
  }
  _game.closeDuel();
  File('${Directory.systemTemp.path}/duel-data.txt')
      .writeAsStringSync('complete\n', mode: FileMode.append);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  File('${Directory.systemTemp.path}/duel-data.txt')
      .writeAsStringSync('$_reading\n');
  final repository = await SampleLeagueRepository.load();
  _game = GameController(repository: repository, globe: NativeGlobe(_globe));
  runApp(
    CupertinoApp(
      debugShowCheckedModeBanner: false,
      theme: const CupertinoThemeData(
        brightness: Brightness.dark,
        primaryColor: Ink.accentBright,
      ),
      home: Stack(
        fit: StackFit.expand,
        children: [
          GameShell(
            game: _game,
            background: UiKitView(
              viewType: 'earth',
              onPlatformViewCreated: _globe.attach,
              creationParamsCodec: const StandardMessageCodec(),
              creationParams: sampleDraft.map((c) => c.toMap()).toList(),
              gestureRecognizers: {
                Factory<OneSequenceGestureRecognizer>(
                  EagerGestureRecognizer.new,
                ),
              },
            ),
          ),
          if (_reading == 'friday')
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: ColoredBox(
                  color: Ink.space,
                  child: SafeArea(
                    bottom: false,
                    child: SizedBox(
                      height: 94,
                      child: Center(
                        child: Text(
                          'Snow replay  ·  Fri, Dec 25',
                          style: Txt.bodyBlack,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
  if (_options.contains('reel')) unawaited(_show());
}
