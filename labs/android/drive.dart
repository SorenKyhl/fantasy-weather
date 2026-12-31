// Separate entry point, copied into an isolated build by build-study.sh.
// Both devices read exactly the same JSON. No fixture logic in the game.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart' as apple;
import 'package:fantasy_weather/game/design/design.dart' show Ink;
import 'package:fantasy_weather/game/globe_link.dart';
import 'package:fantasy_weather/game/repository.dart';
import 'package:fantasy_weather/game/shell.dart';
import 'package:fantasy_weather/game/week_layer.dart';
import 'package:fantasy_weather/globe/bar_sample.dart';
import 'package:fantasy_weather/globe/city.dart';
import 'package:fantasy_weather/globe/share.dart';
import 'package:fantasy_weather/main.dart' as game;
import 'package:fantasy_weather/weather/source.dart';
import 'package:fantasy_weather/weather/wind.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

// An additional controlled layout for numerical comparisons. The actual
// launches call game.main() and retain each OS's own safe area and bars.
Future<void> matchedLayout() async {
  final sample = await SampleLeagueRepository.load();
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
      home: game.GameScreen(repository: sample),
    ),
  );
}

// Public sample scores, drawn in memory. The same Flutter bytes are used
// for both share previews. No photo, account or shared directory is needed.
Future<Uint8List> scoreCard() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const accent = Color(0xff3be6d2);
  canvas.drawColor(const Color(0xff050910), BlendMode.src);
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(45, 145, 810, 610),
      const Radius.circular(60),
    ),
    Paint()..color = const Color(0xff172031),
  );
  void write(String text, double y, double size, Color color) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Nunito',
          color: color,
          fontSize: size,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, Offset((900 - painter.width) / 2, y));
    painter.dispose();
  }

  write('Fantasy Snowfall', 243, 56, accent);
  write('106.9  –  104.6', 360, 95, const Color(0xffffffff));
  write('Week 4    ·    +2.3', 527, 45, accent);
  final picture = recorder.endRecording();
  final image = await picture.toImage(900, 900);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return Uint8List.sublistView(png!);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final root = Directory.systemTemp;
  final spec = jsonDecode(
    await File('${root.path}/earth-spec.json').readAsString(),
  );
  final log = <Object>[];
  final reply = File('${root.path}/earth-result.json');
  final events = File('${root.path}/earth-events.jsonl');
  Future<void> done() async {
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final size = view.physicalSize;
    reply.writeAsStringSync(
      jsonEncode({
        'id': spec['id'],
        'source': spec['game'] == true
            ? const String.fromEnvironment('PROOF_GAME')
            : const String.fromEnvironment('PROOF_RENDERER'),
        'pixels': [size.width, size.height],
        'density': view.devicePixelRatio,
        'events': log,
      }),
    );
    // Let the platform view tear down all driver resources before the
    // runner exits. The harness signals only after both log and image exist.
    final finish = File('${root.path}/earth-finished.txt');
    while (!finish.existsSync() ||
        finish.readAsStringSync().trim() != spec['id']) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    runApp(const SizedBox.shrink());
    await WidgetsBinding.instance.endOfFrame;
    events.writeAsStringSync('{"type":"disposed"}\n', mode: FileMode.append);
  }

  void record(String type, dynamic args) {
    final row = {'type': type, 'args': args};
    log.add(row);
    events.writeAsStringSync('${jsonEncode(row)}\n', mode: FileMode.append);
  }

  Future<void> input(String tag) async {
    record('awaitInput', tag);
    final release = File('${root.path}/earth-input.txt');
    final deadline = DateTime.now().add(const Duration(seconds: 40));
    while (!release.existsSync() || release.readAsStringSync().trim() != tag) {
      if (DateTime.now().isAfter(deadline)) {
        throw StateError('No input for $tag');
      }
      await Future<void>.delayed(const Duration(milliseconds: 75));
    }
    record('ack:touch', tag);
  }

  if (spec['game'] == true) {
    // Observe the public controller of the actual game shell. Touch reaches
    // it only through the OS and the ordinary Flutter widget hierarchy.
    try {
      final matched = spec['group'] == 'matched';
      if (matched) {
        await matchedLayout();
      } else {
        await game.main();
      }
      await Future<void>.delayed(
        Duration(milliseconds: spec['settleMs'] ?? 6000),
      );
      GameShell? shell;
      WeekLayerState? week;
      void visit(Element node) {
        if (node.widget case final GameShell app) shell = app;
        if (node case StatefulElement(state: final WeekLayerState layer)) {
          week = layer;
        }
        node.visitChildren(visit);
      }

      visit(WidgetsBinding.instance.rootElement!);
      final state = shell!.game;
      final globe = state.globe as NativeGlobe;
      final controller = globe.controller;
      void snapshot() {
        if (!globe.ready ||
            globe.error != null ||
            (controller.moving && state.duel == null) ||
            state.shown == null) {
          throw StateError('Sample has not settled');
        }
        record('anchors', [
          for (final a in controller.anchors)
            {
              'id': a.id,
              'index': a.index,
              'visible': a.visible,
              'x': a.x,
              'y': a.y,
            },
        ]);
        record('gameCity', state.city);
        record('gameWeek', state.shown!.week);
        if (matched) {
          record('gameDuel', state.duel);
          if (controller.pair case final event?) {
            record('gamePair', [event.state.name, event.left, event.right]);
          }
        }
      }

      record('weekHeight', week?.rows.target);
      snapshot();
      if (controller.anchors.isEmpty) throw StateError('Missing sample bars');
      for (final item in spec['commands']) {
        await input(item[1]);
        await Future<void>.delayed(const Duration(milliseconds: 3400));
        snapshot();
      }
      await done();
    } catch (e, stack) {
      reply.writeAsStringSync(jsonEncode({'error': '$e', 'stack': '$stack'}));
    }
    return;
  }

  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  final sample = await BarSample.load();

  Future<void> drive(int id) async {
    final earth = MethodChannel('earth/$id');
    earth.setMethodCallHandler((call) async {
      record(call.method, call.arguments);
    });
    try {
      final config = await earth.invokeMethod('attach', {
        'sample': sample.cities,
        'extraCities': [
          for (final c in globeCities.skip(sampleDraft.length)) c.toMap(),
        ],
      });
      record('attach', config);
      for (final item in spec['commands'] ?? []) {
        final method = item[0] as String;
        if (method == 'wait') {
          await Future<void>.delayed(Duration(milliseconds: item[1] as int));
          continue;
        }
        final args = item.length > 1 ? item[1] : null;
        if (method == 'touch') {
          await input(args);
          continue;
        }
        if (method == 'cancelMeasure') {
          final pending = earth.invokeMethod('measure', 'touch');
          await Future<void>.delayed(const Duration(milliseconds: 120));
          await earth.invokeMethod<void>(method);
          if (await pending != null)
            throw StateError('Expected a cancelled measurement');
          record('ack:cancelMeasure', null);
          continue;
        }
        if (method == 'shareResult') {
          const channel = MethodChannel('fantasy_weather/share');
          const text = 'I won 106.9 to 104.6 in Fantasy Snowfall.';
          Future<void> reject(Map<String, Object> argument, String code) async {
            try {
              await channel.invokeMethod<void>(method, argument);
              throw StateError('Expected $code from shareResult');
            } on PlatformException catch (e) {
              if (e.code != code) rethrow;
              record('shareError', code);
            }
          }

          await reject({'text': '   '}, 'share_arguments');
          await reject({'text': text, 'png': Uint8List(20)}, 'share_arguments');
          await reject({
            'text': text,
            'sourceRect': [2, 3, 4, true],
          }, 'share_arguments');
          final card = args == 'card' ? await scoreCard() : null;
          final presentation = shareResult(
            text: text,
            png: card,
            sourceRect: const Rect.fromLTWH(140, 72, 122, 44),
          );
          await reject({'text': text}, 'share_busy');
          record('chooser', args);
          await presentation;
          record('ack:shareResult', null);
          continue;
        }
        if (method == 'map' && args['asset'] != null) {
          final bytes = Uint8List.sublistView(
            await rootBundle.load(args.remove('asset')),
          );
          args['bytes'] = args['layer'] == 'wind'
              ? WindGrid.decode(
                  bytes,
                  DateTime.parse(WeatherLayer.wind.sampleTime),
                )
              : bytes;
        }
        try {
          final result = await earth.invokeMethod(method, args);
          if (item.length > 2) {
            throw StateError('Expected ${item[2]} from $method');
          }
          record('ack:$method', result);
        } on PlatformException catch (error) {
          if (item.length < 3 || error.code != item[2]) rethrow;
          record('reject:$method', error.code);
        }
      }
      await Future<void>.delayed(
        Duration(milliseconds: spec['settleMs'] ?? 900),
      );
      await done();
    } catch (e, stack) {
      reply.writeAsStringSync(jsonEncode({'error': '$e', 'stack': '$stack'}));
    }
  }

  final params = [for (final c in sampleDraft) c.toMap()];
  final gestures = {
    Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
  };
  runApp(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Platform.isAndroid
          ? AndroidView(
              viewType: 'earth',
              creationParamsCodec: const StandardMessageCodec(),
              creationParams: params,
              gestureRecognizers: gestures,
              onPlatformViewCreated: drive,
            )
          : UiKitView(
              viewType: 'earth',
              creationParamsCodec: const StandardMessageCodec(),
              creationParams: params,
              gestureRecognizers: gestures,
              onPlatformViewCreated: drive,
            ),
    ),
  );
}
