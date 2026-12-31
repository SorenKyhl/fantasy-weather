// Separate entry point, copied into an isolated build by build-study.sh.
// Both devices read exactly the same JSON. No fixture logic in the game.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:fantasy_weather/game/backend/device.dart';
import 'package:fantasy_weather/game/design/telemetry.dart';
import 'package:fantasy_weather/game/globe_link.dart';
import 'package:fantasy_weather/game/shell.dart';
import 'package:fantasy_weather/game/week_layer.dart';
import 'package:fantasy_weather/globe/bar_sample.dart';
import 'package:fantasy_weather/globe/cast.dart';
import 'package:fantasy_weather/globe/city.dart';
import 'package:fantasy_weather/globe/controller.dart';
import 'package:fantasy_weather/globe/share.dart';
import 'package:fantasy_weather/main.dart' as game;
import 'package:fantasy_weather/weather/source.dart';
import 'package:fantasy_weather/weather/wind.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'matched_layout.dart';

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

Future<Map<String, String>> deviceContext() async {
  const channel = MethodChannel('fantasy_weather/device');
  const keys = {
    'platform',
    'os_version',
    'device_model',
    'app_version',
    'app_build',
  };
  final fields = await channel.invokeMapMethod<String, String>('info');
  if (fields == null ||
      !setEquals(fields.keys.toSet(), keys) ||
      fields.values.any((value) => value.trim().isEmpty)) {
    throw StateError('Unexpected device context fields');
  }
  final info = await DeviceInfo.read();
  if (info.platform != fields['platform'] ||
      info.osVersion != fields['os_version'] ||
      info.model != fields['device_model'] ||
      info.version != fields['app_version'] ||
      info.build != fields['app_build']) {
    throw StateError('Tracker disagrees with native context');
  }
  try {
    await channel.invokeMethod<void>('info', <String, Object>{});
    throw StateError('Accepted non-null arguments');
  } on PlatformException catch (e) {
    if (e.code != 'device_arguments' ||
        e.message != 'Expected null' ||
        e.details != null)
      rethrow;
  }
  try {
    await channel.invokeMethod<void>('unknown');
    throw StateError('Unexpected device method');
  } on MissingPluginException {
    return fields;
  }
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
  final contextProbe = spec['deviceContext'] == true;
  final contexts = <String, Map<String, String>>{};
  if (contextProbe) {
    try {
      contexts['before'] = await deviceContext();
    } catch (e) {
      reply.writeAsStringSync(jsonEncode({'error': '$e'}));
      return;
    }
  }
  final injection = spec['injectLoss'];
  final terminal = injection?['count'] == 3 && spec['foregroundRetry'] != true
      ? 'client.globe.renderer_failed'
      : 'client.globe.renderer_recovered';
  final outcome = Completer<void>();
  final completedTakes = <(String, String)>[];

  Future<void> waitForStep(dynamic value) async {
    if (value is int) {
      await Future<void>.delayed(Duration(milliseconds: value));
      return;
    }
    // Wait for a committed pose, never guess the asset upload duration.
    // This is a lab barrier. It sends no method to either platform.
    final take = (value['action'] as String, value['cue'] as String);
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (!completedTakes.remove(take)) {
      if (DateTime.now().isAfter(deadline)) {
        throw TimeoutException('No committed finish for $take');
      }
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
  }

  Future<void> settle(int fallback) async {
    if (injection == null || injection['kind'] == 'outdated') {
      await Future<void>.delayed(
        Duration(milliseconds: spec['settleMs'] ?? fallback),
      );
      return;
    }
    // A rebuild can finish much later than a normal frame. Wait for the
    // public outcome, then allow pending atlas, mesh and map work to land.
    await outcome.future.timeout(const Duration(seconds: 30));
    await Future<void>.delayed(const Duration(milliseconds: 2600));
  }

  Future<void> done() async {
    if (contextProbe) contexts['attached'] = await deviceContext();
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
        if (contextProbe) 'device': contexts,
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
    if (contextProbe) {
      // The host also waits for the Android render thread to exit.
      while (finish.readAsStringSync().trim() != 'read-device') {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      contexts['after'] = await deviceContext();
      File('${root.path}/earth-device.json')
          .writeAsStringSync(jsonEncode(contexts));
    }
  }

  void record(String type, dynamic args) {
    final row = {'type': type, 'args': args};
    log.add(row);
    events.writeAsStringSync('${jsonEncode(row)}\n', mode: FileMode.append);
    if (type == 'telemetry' && args['event'] == 'client.globe.cast') {
      final fields = args['properties'];
      if (fields['phase'] == 'finish' && fields['cue'] is String) {
        completedTakes.add((
          fields['action'] as String,
          fields['cue'] as String,
        ));
      }
    }
    if (type == 'telemetry' &&
        args['event'] == terminal &&
        !outcome.isCompleted) {
      outcome.complete();
    }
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
    VoidCallback? dispose;
    final previous = IOOverrides.current;
    final previousSink = Telemetry.sink;
    try {
      IOOverrides.global = await GameWeatherFixture.create(root);
      // Observe the game tracker entry point locally. The sample does not
      // install an analytics client. Never send an event to a backend.
      Telemetry.sink = (event, properties) {
        if (event == 'client.globe.ready' || event == 'client.globe.failed') {
          record('gameStartup', event);
        } else if (event.startsWith('client.globe.')) {
          record('telemetry', {'event': event, 'properties': properties});
        } else if (event == 'client.week.selected' ||
            event.startsWith('client.week_menu.')) {
          record('weekPicker', {'event': event, 'properties': properties});
        }
      };
      final matched = spec['group'] == 'matched';
      if (matched) {
        dispose = await matchedLayout(earthView);
      } else {
        await game.main();
      }
      await settle(6000);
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
        if (controller.stationReports.isNotEmpty ||
            controller.observations.values.any(
              (item) =>
                  item.source != SourceState.sample ||
                  item.time != DateTime.parse(item.layer.sampleTime),
            )) {
          throw StateError('Weather changed during the paired sample');
        }
        record('gameWeather', {
          for (final item in controller.observations.values)
            item.layer.name: item.time.toUtc().toIso8601String(),
        });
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
    } finally {
      Telemetry.sink = previousSink;
      IOOverrides.global = previous;
      dispose?.call();
    }
    return;
  }

  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  final sample = await BarSample.load();

  Future<void> drive(int id) async {
    if (spec['castController'] == true) {
      // Separate from the raw channel fixtures. Use the app's own Dart
      // decoder and verify feedback reaches the public onHit callback.
      final globe = GlobeController();
      final actor = globe.cast;
      globe.onTelemetry = (event, properties) =>
          record('telemetry', {'event': event, 'properties': properties});
      actor.onHit = (hit) => record('castHit', {
        'slot': hit.slot,
        'cue': hit.cue,
        'index': hit.index,
        'tick': hit.tick,
        'hit': hit.hit,
        'seconds': hit.seconds,
        'reduced': hit.reduced,
      });
      try {
        await globe.attach(id);
        if (!globe.ready || globe.mode != 'capture') {
          throw StateError('Expected offline capture mode');
        }
        record('attach', {
          'mode': globe.mode,
          'effects': [for (final effect in globe.effects) effect.name],
        });
        final rivalry = (spec['rivalryBeats'] as List?)?.iterator;
        for (final item in spec['commands']) {
          if (item[0] == 'wait') {
            await waitForStep(item[1]);
            continue;
          }
          if (item[0] != 'cast') throw StateError('Expected a cast command');
          final a = item[1];
          final slot = a['slot'] as String;
          if (rivalry != null) {
            if (!rivalry.moveNext()) throw StateError('Missing rivalry beat');
            final beat = RivalryBeat.values.byName(rivalry.current);
            final left = CastModel.values.byName(
              spec['commands'][0][1]['model'],
            );
            final right = CastModel.values.byName(a['prop']);
            if (a['action'] == 'place') {
              await actor.placeRivalry(
                slot: slot,
                left: left,
                right: right,
                beat: beat,
                anchor: CastAnchor.card(
                  x: a['x'].toDouble(),
                  y: a['y'].toDouble(),
                  height: a['height'].toDouble(),
                ),
              );
            } else if (a['action'] == 'play') {
              await actor.playRivalry(
                slot: slot,
                left: left,
                right: right,
                beat: beat,
              );
            } else {
              throw StateError('Expected a rivalry placement or play');
            }
            record('ack:cast', null);
            continue;
          }
          switch (a['action']) {
            case 'place':
              if (a['plane'] != 'card') throw StateError('Expected card');
              await actor.place(
                slot: slot,
                model: CastModel.values.byName(a['model']),
                clip: CastClip.values.byName(a['clip']),
                cue: a['cue'],
                prop: a['prop'],
                propCue: a['propCue'],
                fill: a['fill'].toDouble(),
                anchor: CastAnchor.card(
                  x: a['x'].toDouble(),
                  y: a['y'].toDouble(),
                  height: a['height'].toDouble(),
                ),
              );
            case 'play':
              await actor.play(
                CastClip.values.byName(a['clip']),
                slot: slot,
                cue: a['cue'],
                prop: a['prop'],
                propCue: a['propCue'],
              );
            case 'clear':
              await actor.clear(slot: slot);
            default:
              throw StateError('Unknown feedback fixture command');
          }
          record('ack:cast', null);
        }
        if (rivalry?.moveNext() == true)
          throw StateError('Unused rivalry beat');
        await settle(2000);
        await done();
      } catch (e, stack) {
        reply.writeAsStringSync(jsonEncode({'error': '$e', 'stack': '$stack'}));
      } finally {
        globe.dispose();
      }
      return;
    }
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
          await waitForStep(item[1]);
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
          final outcome = await presentation;
          if (outcome == null) throw StateError('Missing share outcome');
          record('ack:shareResult', {
            'completed': outcome.completed,
            'activity': ?outcome.activity,
          });
          continue;
        }
        if (method == 'map' && args.remove('damaged') == true) {
          args['bytes'] = Uint8List(17);
        } else if (method == 'map' && args['asset'] != null) {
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
          if (method == 'map' && error.details == 'reported') {
            record('loadReported', args['layer']);
          }
          record('reject:$method', error.code);
        }
      }
      await settle(900);
      await done();
    } catch (e, stack) {
      reply.writeAsStringSync(jsonEncode({'error': '$e', 'stack': '$stack'}));
    }
  }

  runApp(
    Directionality(textDirection: TextDirection.ltr, child: earthView(drive)),
  );
}

Widget earthView(PlatformViewCreatedCallback created) {
  final params = [for (final c in sampleDraft) c.toMap()];
  final gestures = {
    Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
  };
  return Platform.isAndroid
      ? AndroidView(
          viewType: 'earth',
          creationParamsCodec: const StandardMessageCodec(),
          creationParams: params,
          gestureRecognizers: gestures,
          onPlatformViewCreated: created,
        )
      : UiKitView(
          viewType: 'earth',
          creationParamsCodec: const StandardMessageCodec(),
          creationParams: params,
          gestureRecognizers: gestures,
          onPlatformViewCreated: created,
        );
}
