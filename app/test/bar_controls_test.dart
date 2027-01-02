import 'dart:convert';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:fantasy_weather/globe/bar_sample.dart';
import 'package:fantasy_weather/globe/bar_values.dart'
    show BarWeather, CityBarValues;
import 'package:fantasy_weather/globe/cast.dart';
import 'package:fantasy_weather/globe/cast_picker.dart';
import 'package:fantasy_weather/globe/city.dart';
import 'package:fantasy_weather/globe/chrome.dart';
import 'package:fantasy_weather/globe/controller.dart';
import 'package:fantasy_weather/globe/duel.dart'
    show DuelAid, DuelBar, DuelSegment, PairState;
import 'package:fantasy_weather/globe/effect.dart';
import 'package:fantasy_weather/globe/share.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tool/globe_events.dart' as catalog;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sample = BarSample.decode(
    File('assets/draft/city-bars.json').readAsStringSync(),
  );

  test('native calls, JSON export and both globe tables agree both ways', () {
    final emitted = catalog.nativeEvents();
    expect(
      catalog.androidEvents(),
      emitted,
      reason: 'Android and iOS must match',
    );
    final json = jsonDecode(File(catalog.manifest).readAsStringSync());
    expect(json, emitted, reason: 'Run dart tool/globe_events.dart from app/');

    final events = File('../backend/docs/events.md').readAsStringSync();
    final native = events
        .split('### From the native globe')
        .last
        .split('### Controls')
        .first;
    final channel = File('docs/globe-channel.md').readAsStringSync();
    final row = RegExp(
      r'^\| `?(client\.globe\.[a-z0-9_]+)`? \|',
      multiLine: true,
    );
    for (final table in [native, channel]) {
      expect(row.allMatches(table).map((m) => m[1]), unorderedEquals(emitted));
    }
    // The Flutter weather loader shares the native failure event.
    final controller = File('lib/globe/controller.dart').readAsStringSync();
    final local = RegExp(r"""['"](client\.globe\.[a-z0-9_]+)['"]""");
    for (final event in local.allMatches(controller)) {
      expect(emitted, contains(event[1]));
    }
  });

  test('the export counts only literal calls and rejects dynamic names', () {
    expect(
      catalog.globeEvents(r'''
      func telemetry(_ name: StaticString, _ row: [String:Any]) {}
      // telemetry("unused", row)
      /* telemetry("old", row) */
      let label = "telemetry(\"example\", row)"
      self?.telemetry("gesture", row)
      telemetry(
        "frame_budget", row)
      telemetry("gesture", another)
    '''),
      ['client.globe.frame_budget', 'client.globe.gesture'],
    );
    for (final name in ['chosen', '"gesture"+suffix', '"bad-name"']) {
      expect(
        () => catalog.globeEvents('telemetry($name, row)'),
        throwsFormatException,
      );
    }
    expect(
      catalog.globeEvents(r'''
      private fun telemetry(name: String, data: Map<String, Any>) {}
      telemetry("gpu_reset", row)
      track("frame_budget", row);
      x.track(velocity, dt, omega);
      emit({{"event", "client.globe.cast"}, {"properties", data}});
    ''', android: true),
      [
        'client.globe.cast',
        'client.globe.frame_budget',
        'client.globe.gpu_reset',
      ],
    );
  });

  test('system share accepts a card or text with no globe attached', () async {
    const channel = MethodChannel('fantasy_weather/share');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.arguments['text'] == 'copied') {
        return {'completed': true, 'activity': 'copy'};
      }
      if (call.arguments['text'] == 'closed') {
        return {'completed': false};
      }
      if (call.arguments['text'] == 'other') {
        return {'completed': true, 'activity': 'unexpected.activity.id'};
      }
      if (call.arguments['text'] == 'busy') {
        throw PlatformException(code: 'share_busy');
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final card = Uint8List.fromList([137, 80, 78, 71]);
    await shareResult(
      text: 'One line',
      png: card,
      sourceRect: const Rect.fromLTWH(7, 9, 44, 48),
    );
    expect(calls.single.method, 'shareResult');
    expect(calls.single.arguments, {
      'text': 'One line',
      'png': card,
      'sourceRect': [7.0, 9.0, 44.0, 48.0],
    });
    expect(await shareResult(text: 'Text only'), isNull);
    expect(calls.last.arguments, {'text': 'Text only'});
    expect(await shareResult(text: 'copied'), (
      completed: true,
      activity: 'copy',
    ));
    expect(await shareResult(text: 'closed'), (
      completed: false,
      activity: null,
    ));
    expect((await shareResult(text: 'other'))?.activity, isNull);
    await expectLater(
      shareResult(text: 'busy'),
      throwsA(
        isA<PlatformException>().having((e) => e.code, 'code', 'share_busy'),
      ),
    );
  });

  group('one weekly snapshot per platform call', () {
    const channel = MethodChannel('earth/702');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late GlobeController globe;
    late List<MethodCall> calls;
    setUp(() async {
      globe = GlobeController();
      calls = [];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'attach') return {'mode': 'offline'};
        if (call.method == 'setBarValues' &&
            call.arguments['bottomInset'] < 0) {
          throw PlatformException(code: 'bar_values');
        }
        return null;
      });
      await globe.attach(702);
      calls.clear();
    });
    tearDown(() {
      globe.dispose();
      messenger.setMockMethodCallHandler(channel, null);
    });

    test(
      'the welcome cast sends one raw mood per cue without editing layers',
      () async {
        final effects = globe.effects.toSet();
        const sequence = ['snow', 'rain', 'heat', 'cold'];
        for (final cue in sequence) {
          await globe.cast.mood(cue);
        }
        await globe.mood(null);
        expect(calls.map((c) => c.method), List.filled(5, 'mood'));
        expect(calls.map((c) => c.arguments), [...sequence, null]);
        expect(globe.effects, effects);
      },
    );

    test('only a missing Android mood handler is optional', () async {
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await globe.cast.mood('snow');
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await expectLater(
        globe.mood('snow'),
        throwsA(isA<MissingPluginException>()),
      );
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'mood');
      });
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await expectLater(globe.mood('fog'), throwsA(isA<PlatformException>()));
    });

    Future<void> sendTelemetry(String name, Object properties) =>
        messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(
            MethodCall('telemetry', {'event': name, 'properties': properties}),
          ),
          (_) {},
        );

    test(
      'every exported name crosses the globe channel exactly once',
      () async {
        final expected = catalog.nativeEvents();
        final received = <String>[];
        globe.onTelemetry = (name, _) => received.add(name);
        for (final name in expected) {
          await sendTelemetry(name, <String, Object>{});
        }
        expect(received, expected);
        expect(calls, isEmpty);
      },
    );

    test(
      'a full gesture survives the platform codec once per release',
      () async {
        // A city tap has 27 properties. Keep both camera snapshots, the
        // optional ID and false flags all the way to the tracker callback.
        const tap = <String, Object>{
          'kind': 'tap',
          'target': 'bar',
          'city_id': 'sioux-falls',
          'duration_ms': 108,
          'fingers': 1,
          'start_lat': 36.0,
          'start_lon': -97.45,
          'start_zoom': 1.92,
          'start_tilt': 40.2133,
          'start_bearing': 0.0,
          'end_lat': 36.0,
          'end_lon': -97.45,
          'end_zoom': 1.92,
          'end_tilt': 40.2133,
          'end_bearing': 0.0,
          'rubber_band': false,
          'cancelled': false,
          'duel': false,
          'pinch_exit': false,
          'coast': false,
          'panned': false,
          'pinched': false,
          'tilted': false,
          'rotated': false,
          'explored': false,
          'limit_feedback': false,
          'radar_changed': false,
        };
        final empty = {...tap, 'target': 'empty'}..remove('city_id');
        final releases = [
          {...empty, 'kind': 'pan', 'panned': true, 'end_lon': -103.5043},
          {
            ...empty,
            'kind': 'pinch',
            'fingers': 2,
            'pinched': true,
            'rubber_band': true,
            'end_zoom': 0.6808,
          },
          tap,
        ];
        final received = <Map<String, Object>>[];
        globe.onTelemetry = (name, properties) {
          expect(name, 'client.globe.gesture');
          received.add(properties);
        };
        for (final release in releases) {
          await sendTelemetry('client.globe.gesture', release);
        }
        expect(received, releases);
        expect(calls, isEmpty);
      },
    );

    test(
      'native GPU incidents reach the tracker once without a rebuild',
      () async {
        final events = <String>[];
        var notifications = 0;
        globe.addListener(() => notifications++);
        globe.onTelemetry = (event, properties) {
          events.add(event);
          expect(properties['attempt'], 1);
        };
        await sendTelemetry('client.globe.gpu_reset', {
          'attempt': 1,
          'simulated': true,
          'pass': 'scenery',
          'gpu_code': -4,
        });
        await sendTelemetry('client.globe.renderer_recovered', {
          'attempt': 1,
          'duration_ms': 400,
        });
        await sendTelemetry('client.globe.gpu_reset', {'nested': <Object>[]});
        await sendTelemetry('client.globe.gpu_reset', {
          'duration_ms': double.nan,
        });
        await sendTelemetry('client.user.updated', {'attempt': 2});
        expect(events, [
          'client.globe.gpu_reset',
          'client.globe.renderer_recovered',
        ]);
        expect(notifications, 0);
        expect(calls, isEmpty);
      },
    );

    test(
      'clock requests reach telemetry in order without layout work',
      () async {
        final events = <Map<String, Object>>[];
        var notifications = 0;
        globe.addListener(() => notifications++);
        globe.onTelemetry = (name, fields) {
          expect(name, 'client.globe.rate_changed');
          events.add(fields);
        };
        final expected = [
          for (final (from, to, reason, thermal, active) in [
            (120, 60, 'thermal', 1, true),
            (60, 30, 'idle', 1, false),
            (30, 60, 'recovery', 0, true),
            (60, 120, 'headroom', 0, true),
          ])
            <String, Object>{
              'from_hz': from,
              'to_hz': to,
              'reason': reason,
              'thermal': thermal,
              'low_power': false,
              'active': active,
            },
        ];
        for (final row in expected) {
          await sendTelemetry('client.globe.rate_changed', row);
        }
        expect(events, expected);
        expect(notifications, 0);
        expect(calls, isEmpty);
      },
    );

    test('cast cues travel as keys and props are always paired', () async {
      await globe.cast.place(clip: CastClip.landing, cue: 'stamp');
      expect(calls.single.arguments['cue'], 'stamp');
      expect(calls.single.arguments['clip'], 'landing');
      expect(calls.single.arguments.containsKey('prop'), isFalse);
      await globe.cast.place(
        slot: 'city',
        model: CastModel.cityCheyenne,
        cue: 'drop',
        prop: 'snowPuff',
        propCue: 'puffBurst',
      );
      expect(calls.last.arguments, containsPair('propCue', 'puffBurst'));
      await globe.cast.play(
        CastClip.cheer,
        cue: 'win',
        prop: 'crown',
        propCue: 'crownLift',
      );
      expect(calls.last.arguments, {
        'action': 'play',
        'slot': 'hero',
        'clip': 'cheer',
        'cue': 'win',
        'prop': 'crown',
        'propCue': 'crownLift',
      });
      for (final name in ['', '../stamp', 'a' * 65, 'win.cue', 'bad key']) {
        expect(() => globe.cast.place(cue: name), throwsArgumentError);
      }
      expect(
        () => globe.cast.play(CastClip.cheer, cue: 'win', prop: 'crown'),
        throwsArgumentError,
      );
      expect(
        () => globe.cast.place(prop: 'stamp', propCue: 'stampStrike'),
        throwsArgumentError,
      );
      expect(calls, hasLength(3));
    });

    test('both rivalry commands bind all 64 ordered pairs per beat', () async {
      final book = jsonDecode(
        File('assets/cast/motion-catalog.json').readAsStringSync(),
      );
      final cues = book['cues'] as Map;
      final avatars = CastModel.values
          .where((m) => m.name.endsWith('Avatar'))
          .toList();
      expect(avatars, hasLength(8));
      const anchor = CastAnchor.card(x: .5, y: .6, height: 105);
      for (final beat in RivalryBeat.values) {
        final word = beat.name[0].toUpperCase() + beat.name.substring(1);
        for (final left in avatars) {
          for (final right in avatars) {
            await globe.cast.placeRivalry(
              left: left,
              right: right,
              beat: beat,
              anchor: anchor,
              slot: 'pair',
            );
            final place = calls.last.arguments as Map;
            expect(place['action'], 'place');
            expect(place['model'], left.name);
            expect(place['height'], 105);
            await globe.cast.playRivalry(
              left: left,
              right: right,
              beat: beat,
              slot: 'pair',
            );
            final play = calls.last.arguments as Map;
            expect(play['action'], 'play');
            expect(play.containsKey('model'), isFalse);
            for (final key in ['slot', 'cue', 'prop', 'propCue']) {
              expect(place[key], play[key]);
            }
            expect(play['slot'], 'pair');
            expect(play['cue'], startsWith('duel$word'));
            expect(play['propCue'], startsWith('rival$word'));
            expect(play['prop'], right.name);
            final primary = cues[play['cue']], partner = cues[play['propCue']];
            expect(primary['rig'], left.name);
            expect(primary['impacts'], hasLength(1));
            expect(partner['rig'], right.name);
            expect(partner['impacts'], isEmpty);
          }
        }
      }
      expect(calls, hasLength(4 * 8 * 8 * 2));
      expect(calls.every((call) => call.method == 'cast'), isTrue);
    });

    test('rivalry helpers refuse non-avatars before sending', () {
      for (final model in CastModel.values.where(
        (m) => !m.name.endsWith('Avatar'),
      )) {
        expect(
          () => globe.cast.placeRivalry(
            left: model,
            right: CastModel.sunAvatar,
            beat: RivalryBeat.shake,
            anchor: const CastAnchor.globe(),
          ),
          throwsArgumentError,
        );
        expect(
          () => globe.cast.playRivalry(
            left: CastModel.bearAvatar,
            right: model,
            beat: RivalryBeat.flex,
          ),
          throwsArgumentError,
        );
      }
      expect(calls, isEmpty);
    });

    test(
      'castHit forwards valid contacts directly without widget rebuilds',
      () async {
        final hits = <CastHit>[];
        var notifications = 0;
        globe.addListener(() => notifications++);
        globe.cast.onHit = hits.add;
        Future<void> send(Map<String, Object> overrides) =>
            messenger.handlePlatformMessage(
              channel.name,
              channel.codec.encodeMethodCall(
                MethodCall('castHit', {
                  'slot': 'hero',
                  'cue': 'stamp',
                  'index': 0,
                  'tick': 252,
                  'hit': 0.42,
                  'seconds': 0.8,
                  'reduced': false,
                  ...overrides,
                }),
              ),
              (_) {},
            );
        await send({});
        await send({'reduced': true});
        for (final bad in <Map<String, Object>>[
          {'cue': '../win'},
          {'tick': -1},
          {'slot': ''},
          {'index': -2},
          {'hit': 0.421},
          {'seconds': 0.1},
          {'hit': double.nan},
          {'reduced': 1},
        ]) {
          await send(bad);
        }
        expect(hits, hasLength(2));
        expect(hits.first.cue, 'stamp');
        expect(hits.first.slot, 'hero');
        expect(hits.first.tick, 252);
        expect(hits.first.hit, 0.42);
        expect(hits.first.seconds, 0.8);
        expect(hits.first.index, 0);
        expect(hits.last.reduced, isTrue);
        expect(notifications, 0);
        expect(calls, isEmpty);
      },
    );

    test(
      'each gauge interaction sends one command including a live reading',
      () async {
        final snow = gaugeExamples(sample).first;
        await globe.cast.interact(
          action: CastInteraction.measure,
          fill: snow.fill,
        );
        expect(calls.single.method, 'cast');
        expect(calls.single.arguments, {
          'action': 'interact',
          'slot': 'hero',
          'prop': 'snowGauge',
          'move': 'measure',
          'fill': snow.fill,
        });
        await globe.cast.interact(slot: 'bust', action: CastInteraction.nudge);
        expect(calls.last.arguments['slot'], 'bust');
        expect(calls.last.arguments.containsKey('fill'), isFalse);
        for (final level in [-1.0, double.nan, 1.01]) {
          expect(
            () => globe.cast.interact(action: CastInteraction.hug, fill: level),
            throwsRangeError,
          );
        }
        expect(
          () => globe.cast.interact(
            action: CastInteraction.measure,
            prop: CastModel.rainGauge,
          ),
          throwsArgumentError,
        );
        expect(calls, hasLength(2));
        globe.previewGauge(action: CastInteraction.snow, fill: snow.fill);
        expect(globe.previewModel, isNull, reason: 'respect capture launches');
        globe.mode = '';
        globe.previewGauge(action: CastInteraction.snow, fill: snow.fill);
        expect(globe.previewModel, CastModel.mascot);
        expect(calls.last.arguments, {
          'action': 'previewGauge',
          'move': 'snow',
          'fill': snow.fill,
        });
        globe.setCastPreview(false);
        expect(globe.castPreview, isFalse);
      },
    );

    test('gauge fills come from the same week as the bars', () async {
      final samples = gaugeExamples(sample);
      expect(samples.map((s) => s.model), [
        CastModel.snowGauge,
        CastModel.rainGauge,
        CastModel.heatGauge,
        CastModel.coldGauge,
        CastModel.lightning,
      ]);
      expect(samples.first.caption, 'Snow · Buffalo 7.3 in');
      expect(samples[0].fill, closeTo(.73, .0001));
      expect(samples[1].fill, closeTo(2.67 / 5, .0001));
      expect(samples[2].fill, closeTo(9.67 / 12, .001));
      expect(samples[3].fill, closeTo(3.46 / 12, .001));
      expect(gaugeExamples(null).single.model, CastModel.lightning);

      const slot = 'meter';
      for (final s in samples) {
        calls.clear();
        await globe.cast.prepare(s.model);
        await globe.cast.place(slot: slot, model: s.model);
        await globe.cast.setFill(s.fill, slot: slot);
        await globe.cast.score(slot: slot);
        await globe.cast.clear(slot: slot);
        expect(calls.map((c) => c.method), everyElement('cast'));
        expect(calls.map((c) => c.arguments['action']), [
          'prepare',
          'place',
          'fill',
          'score',
          'clear',
        ]);
        expect(calls[1].arguments['model'], s.model.name);
        expect(calls[2].arguments['value'], s.fill);
        expect(
          calls.skip(1).map((c) => c.arguments['slot']),
          everyElement(slot),
        );
      }
      calls.clear();
      globe.previewObject(CastModel.snowGauge, fill: .5);
      expect(calls, isEmpty, reason: 'capture launches own the preview');
      globe.mode = '';
      expect(
        () => globe.previewObject(CastModel.rainGauge, fill: -1),
        throwsRangeError,
      );
      globe.previewObject(CastModel.rainGauge, fill: samples[1].fill);
      expect(calls.single.arguments, {
        'action': 'preview',
        'value': true,
        'model': 'rainGauge',
        'fill': samples[1].fill,
      });
    });

    test('city overlap is opt-in for each placement', () async {
      await globe.cast.place(clip: CastClip.landing);
      await globe.cast.place(slot: 'pin', allowCityOverlap: true);
      await globe.cast.place(slot: 'pin');
      expect(calls.map((call) => call.arguments['slot']), [
        'hero',
        'pin',
        'pin',
      ]);
      expect(calls.first.arguments['clip'], 'landing');
      expect(calls.first.arguments.containsKey('allowCityOverlap'), isFalse);
      expect(calls[1].arguments['allowCityOverlap'], isTrue);
      expect(calls.last.arguments.containsKey('allowCityOverlap'), isFalse);
    });

    test(
      'the cast sends only discrete commands on the globe channel',
      () async {
        await globe.cast.prepare(CastModel.mascot);
        await globe.cast.place(clip: CastClip.welcome);
        await globe.cast.play(CastClip.dance);
        await globe.cast.score();
        await globe.cast.setFill(.42);
        await globe.cast.place(
          slot: 'point',
          anchor: const CastAnchor.location(latitude: 43, longitude: -77),
        );
        await globe.cast.clear(slot: 'point');
        await globe.cast.clear();
        expect(calls.map((call) => call.method), everyElement('cast'));
        expect(calls.map((call) => call.arguments['action']), [
          'prepare',
          'place',
          'play',
          'score',
          'fill',
          'place',
          'clear',
          'clear',
        ]);
        expect(calls[1].arguments['clip'], 'welcome');
        expect(calls[1].arguments['plane'], 'globe');
        expect(calls[2].arguments['slot'], 'hero');
        expect(calls[4].arguments['value'], .42);
        expect(calls[5].arguments['x'], 43.0);
        expect(calls[5].arguments['plane'], 'location');
        expect(calls[6].arguments['slot'], 'point');
        expect(calls.last.arguments.containsKey('slot'), isFalse);
        expect(() => globe.cast.setFill(double.nan), throwsRangeError);
        expect(
          () => globe.cast.place(
            anchor: const CastAnchor.card(x: -1, y: .5, height: 20),
          ),
          throwsArgumentError,
        );
        expect(calls, hasLength(8));
      },
    );

    test(
      'Monday, Wednesday and Sunday use city IDs, including missing reports',
      () async {
        final league = jsonDecode(
          File('assets/ui/sample-league.json').readAsStringSync(),
        );
        for (final moment in ['monday', 'midweek', 'sunday']) {
          final snapshot = league['states'][moment];
          final rows = <CityBarValues>[];
          for (final team in snapshot['teams']) {
            for (final city in team['cities']) {
              final readings = <BarMetric, BarReading?>{};
              for (final metric in BarMetric.values) {
                final raw = city['readings'][metric.name];
                readings[metric] = BarReading.report(
                  (raw?['actual'] as num?)?.toDouble(),
                  (raw?['normal'] as num?)?.toDouble(),
                  raw?['days'] as int? ?? 0,
                );
              }
              rows.add(
                CityBarValues(id: cityId(city['name']), readings: readings),
              );
            }
          }
          await globe.setBarValues(rows, animate: moment != 'monday');
          final payload = calls.last.arguments as Map;
          expect(payload['animate'], moment != 'monday');
          expect(payload['bottomInset'], 0.0);
          final cities = payload['cities'] as List;
          expect(cities, hasLength(16));
          expect(cities.first['id'], 'new-orleans');
          expect((cities.first['readings'] as Map).keys, [
            'rain',
            'snow',
            'temperature',
          ]);
          globe.selected = 7;
          expect(globe.selectedRoster, DraftRoster.mine);
          if (moment == 'monday') {
            expect(globe.reading, isNull);
            expect(cities.first['readings']['rain'], isNull);
          } else {
            expect(globe.reading!.days, moment == 'midweek' ? 3 : 6);
            expect(globe.reading!.actual, 2.67);
          }
        }
        expect(calls.map((c) => c.method), List.filled(3, 'setBarValues'));
        globe.setBars(metric: BarMetric.temperature);
        expect(calls.last.method, 'bars');
        expect(globe.readingMetric, BarMetric.temperature);
        expect(globe.reading, isNotNull);
        await globe.hideBars();
        expect(calls.last.arguments['cities'], isEmpty);
        expect(globe.showingBars, isFalse);
        expect(globe.reading, isNull);
      },
    );

    test('optional duel highlights preserve both city scores', () async {
      const left = DuelBar(id: 'buffalo', points: 36.5, metric: BarMetric.snow);
      const right = DuelBar(
        id: 'cleveland',
        points: 0.5,
        metric: BarMetric.snow,
      );
      for (final (measure, segment, a, b) in [
        (
          'team',
          const DuelSegment.team(leftTotal: 106.9, rightTotal: 104.6),
          106.9,
          104.6,
        ),
        (
          'day',
          const DuelSegment.day(leftDelta: 0.0, rightDelta: 0.0),
          0.0,
          0.0,
        ),
      ]) {
        await globe.focusPair(
          left: left,
          right: right,
          insets: EdgeInsets.zero,
          segment: segment,
        );
        final args = calls.last.arguments;
        expect(args['segment'], {'mode': measure, 'left': a, 'right': b});
        expect(args['left']['points'], 36.5);
        expect(args['right']['points'], 0.5);
      }
    });

    test('one duel request, one result per completed transition', () async {
      const a = DuelBar(
        id: 'honolulu',
        points: 2.8,
        metric: BarMetric.temperature,
      );
      const b = DuelBar(
        id: 'bangor',
        points: 24.4,
        metric: BarMetric.rain,
        ring: DraftRoster.none,
      );
      const inset = EdgeInsets.fromLTRB(8, 210, 14, 190);
      await globe.focusPair(left: a, right: b, insets: inset);
      final first = calls.single;
      expect(first.method, 'focusPair');
      expect(first.arguments, {
        'left': {'id': 'honolulu', 'points': 2.8, 'metric': 'temperature'},
        'right': {
          'id': 'bangor',
          'points': 24.4,
          'metric': 'rain',
          'ring': 'none',
        },
        'insets': [8.0, 210.0, 14.0, 190.0],
        'elevation': 13.0,
        'aid': 'arc',
        'labels': true,
        'animate': true,
      });
      expect(globe.pair, isNull);
      await globe.focusPair(
        left: b,
        right: a,
        insets: inset,
        aid: DuelAid.plain,
        labels: false,
        elevation: 24,
        animate: false,
      );
      expect(calls.last.arguments['left']['id'], 'bangor');
      expect(calls.last.arguments['aid'], 'plain');
      expect(calls.last.arguments['labels'], isFalse);
      expect(calls.last.arguments['elevation'], 24.0);
      expect(calls.last.arguments['animate'], isFalse);
      Future<void> event(String method, [Object? args]) async {
        await messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(MethodCall(method, args)),
          (_) {},
        );
      }

      await event('moving');
      expect(globe.moving, isTrue);
      await event('pair', {
        'state': 'settled',
        'left': 'bangor',
        'right': 'honolulu',
      });
      final saved = globe.pair;
      expect(saved?.state, PairState.settled);
      expect(saved?.left, 'bangor');
      expect(saved?.right, 'honolulu');
      await event('pair', {'state': 'wrong', 'left': 'x', 'right': 'y'});
      expect(globe.pair, same(saved));
      expect(globe.moving, isTrue);
      await globe.clearFocus();
      await event('pair', {
        'state': 'cleared',
        'left': 'bangor',
        'right': 'honolulu',
      });
      await event('anchors', []);
      expect(globe.pair?.state, PairState.cleared);
      expect(globe.moving, isFalse);
      expect(calls.map((c) => c.method), [
        'focusPair',
        'focusPair',
        'clearFocus',
      ]);
    });

    test(
      'all 72, weather, roster override and focus share stable IDs',
      () async {
        expect(globeCityIndex, hasLength(72));
        expect(cityId('St. Louis'), 'st-louis');
        final shuffled = globeCities.reversed.map(
          (city) => CityBarValues(
            id: city.id,
            ring: city.name == 'Buffalo'
                ? DraftRoster.opponent
                : DraftRoster.none,
            metric: BarMetric.snow,
            readings: const {BarMetric.snow: BarReading(0, 1.2, 4)},
            weather: const BarWeather(rain: .3, snow: .75, thunder: 1),
          ),
        );
        await globe.setBarValues(shuffled, bottomInset: 190, liveWeather: true);
        final args = calls.single.arguments as Map;
        expect(args['cities'].length, 72);
        expect(args['cities'].first['ring'], 'none');
        expect(args['cities'].first['weather'], {
          'rain': .3,
          'snow': .75,
          'thunder': 1.0,
        });
        expect(args['liveWeather'], isTrue);
        expect(args['bottomInset'], 190.0);
        expect(globe.rosters['opponent'], [0]);
        expect(globe.rosters['none'], hasLength(71));
        globe.selected = 0;
        expect(globe.selectedRoster, DraftRoster.opponent);
        expect(globe.reading!.actual, 0.0);
        expect(globe.readingMetric, BarMetric.snow);
        await globe.focusCity('honolulu');
        expect(calls.last.method, 'focus');
        final index = globeCityIndex['honolulu']!;
        expect(calls.last.arguments, index);
        final anchor = CityAnchor.parse({
          'id': 'honolulu',
          'index': index,
          'x': 20,
          'y': 23,
          'visible': true,
        });
        expect(anchor!.city.name, 'Honolulu');
        expect(
          CityAnchor.parse({
            'id': 'denver',
            'index': index,
            'x': 20,
            'y': 23,
            'visible': true,
          }),
          isNull,
        );
      },
    );

    test('invalid replacement keeps the previous week and does not move the camera', () async {
      final city = CityBarValues(
        id: 'buffalo',
        readings: const {BarMetric.rain: BarReading(1, 1, 2)},
      );
      await globe.setBarValues([city]);
      await expectLater(globe.setBarValues([city, city]), throwsArgumentError);
      await expectLater(
        globe.setBarValues([CityBarValues(id: 'unknown', readings: const {})]),
        throwsArgumentError,
      );
      await expectLater(
        globe.hideBars(bottomInset: -1),
        throwsA(isA<PlatformException>()),
      );
      globe.selected = 0;
      expect(globe.reading!.actual, 1);
      expect(globe.showingBars, isTrue);
      expect(calls.map((c) => c.method), ['setBarValues', 'setBarValues']);
    });
  });

  test('the layer is opt-in and independent of city dots and live feeds', () {
    final globe = GlobeController()..bars = sample;
    addTearDown(globe.dispose);
    expect(globe.showingBars, isFalse);
    globe.toggle(Effect.cities, false);
    globe.toggle(Effect.cityBars, true);
    expect(globe.showingBars, isTrue);
    expect(globe.effects, isNot(contains(Effect.cities)));
    expect(globe.observations.values.every((v) => v.time.isUtc), isTrue);
    expect(globe.metric, BarMetric.rain);
    expect(globe.period, BarPeriod.week);
  });

  test(
    'signed temperature preserves both directions and a dry week is real',
    () {
      expect(const BarReading(41.2, 29.54, 6).signedTemperature, '+11.7°F');
      expect(const BarReading(51.8, 55.26, 6).signedTemperature, '−3.5°F');
      expect(const BarReading(30, 30.01, 6).signedTemperature, '0.0°F');
      expect(sample.reading('Phoenix', BarMetric.snow, BarPeriod.week), isNull);
      expect(sample.reading('Unknown', BarMetric.rain, BarPeriod.week), isNull);
      expect(const BarReading(0, 0, 6).amount(BarMetric.rain, 0), '0.00 in');
    },
  );

  for (final size in const [
    Size(393, 852),
    Size(320, 568),
    Size(852, 393),
    Size(1280, 800),
  ]) {
    testWidgets('city comparison, period and metric at $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final globe = GlobeController()
        ..bars = sample
        ..displayName = 'Fantasy Snowfall';
      addTearDown(globe.dispose);
      await tester.pumpWidget(
        CupertinoApp(
          home: ListenableBuilder(
            listenable: globe,
            builder: (context, _) => GlobeChrome(globe: globe),
          ),
        ),
      );
      expect(find.text('Rain'), findsNothing);
      await tester.tap(find.byIcon(CupertinoIcons.layers));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Earth'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('City bars'));
      await tester.tap(find.text('City bars'));
      await tester.pumpAndSettle();
      expect(globe.showingBars, isTrue);
      await tester.tap(find.byIcon(CupertinoIcons.xmark).first);
      await tester.pumpAndSettle();
      expect(find.byIcon(CupertinoIcons.building_2_fill), findsOneWidget);
      expect(find.text('Normal'), findsOneWidget);
      await tester.tap(find.text('Season'));
      await tester.pumpAndSettle();
      expect(globe.period, BarPeriod.season);
      globe.selected = 2;
      await tester.tap(find.text('Snow'));
      await tester.pumpAndSettle();
      expect(globe.metric, BarMetric.snow);
      expect(find.text('No comparison available'), findsOneWidget);
      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();
      expect(globe.period, BarPeriod.week);
      await tester.tap(find.text('Temp'));
      await tester.pumpAndSettle();
      expect(globe.metric, BarMetric.temperature);
      expect(find.text(globe.reading!.signedTemperature), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
