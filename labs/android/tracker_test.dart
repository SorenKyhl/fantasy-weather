// Replay the verified native channel journals through the real Flutter
// receiver and batch serializer. checkTracker uses an in-memory HTTP client.
import 'dart:convert';
import 'dart:io';

import 'package:fantasy_weather/game/backend/api.dart';
import 'package:fantasy_weather/game/backend/device.dart';
import 'package:fantasy_weather/game/backend/tracker.dart';
import 'package:fantasy_weather/globe/controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'phone.dart' show GlobeEvent, checkTracker;

// Reject every multi-event batch. Ensure the fallback sends the identical
// event one at a time, including its original ID and all camera properties.
Future<void> checkRetry(List<GlobeEvent> native) async {
  final refused = <Map<String, dynamic>>[];
  final accepted = <Map<String, dynamic>>[];
  final client = MockClient((request) async {
    expect(request.url.path, '/events');
    final rows = (jsonDecode(request.body)['events'] as List)
        .cast<Map<String, dynamic>>();
    if (rows.length > 1) {
      refused.addAll(rows);
      return http.Response(
        '{"code":"request/invalid","userMessage":"study","ref":"test"}',
        400,
      );
    }
    accepted.add(rows.single);
    return http.Response('{"stored":1,"duplicates":0}', 202);
  });
  final api = ApiClient(
    base: Uri.parse('https://offline.invalid'),
    token: ({bool fresh = false}) async => 'sample',
    client: client,
  );
  final tracker = ApiTracker(
    api: api,
    token: () async => 'sample',
    every: null,
    context: () => {'screen': 'week', 'league_id': 'sample', 'week': 4},
  )..identify('sample');
  api.headers = tracker.headers;
  try {
    tracker.device = await DeviceInfo.read();
    for (final row in native) {
      tracker.track(row.event, properties: row.properties);
    }
    // Keep a final singleton in a batch too.
    final addTap = native.length % ApiTracker.batch == 1;
    if (addTap) {
      tracker.track('client.ui.tapped', properties: {'control': 'week.row'});
    }
    await tracker.flush();
    expect(tracker.waiting, 0);
    expect(refused.length, native.length + (addTap ? 1 : 0));
    expect(accepted, refused);
    expect(
      accepted.map((row) => row['event_id']).toSet().length,
      accepted.length,
    );
    for (final (i, row) in native.indexed) {
      expect(accepted[i]['event'], row.event);
      expect(
        accepted[i]['properties'],
        row.properties,
        reason: 'retry ${row.event} #$i',
      );
      expect(accepted[i]['screen'], 'week');
      expect(accepted[i]['week'], 4);
      expect(accepted[i]['league_id'], 'sample');
    }
  } finally {
    tracker.dispose();
    client.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const earth = MethodChannel('earth/702');
  const device = MethodChannel('fantasy_weather/device');
  final media = Platform.environment['GLOBE_MEDIA']!;
  dynamic read(String path) =>
      jsonDecode(File('$media/$path.json').readAsStringSync());

  for (final side in ['android', 'ios']) {
    test('Full $side sample packets reach the tracker exactly once', () async {
      final android = side == 'android';
      final info =
          (read('diagnostics/device-info/$side')['device']['attached'] as Map)
              .cast<String, String>();
      expect(info['platform'], side);
      final counts = (read('telemetry/index')['packets'][side] as Map)
          .cast<String, int>();
      final expected = <Map<String, dynamic>>[];
      for (final number in ['01', '02', '03', '04']) {
        final suffix = android ? '' : '-ios';
        final journal = read('telemetry/touch$number$suffix') as List;
        for (final row in journal.cast<Map<String, dynamic>>()) {
          // The picker uses its own callback, outside earth/<id>.
          if ((row['event'] as String).startsWith('client.globe.')) {
            expected.add(row);
          }
        }
      }
      final seen = <String, int>{};
      for (final row in expected) {
        seen.update(row['event'] as String, (n) => n + 1, ifAbsent: () => 1);
      }
      expect(seen, {
        for (final entry in counts.entries)
          if (entry.key.startsWith('client.globe.')) entry.key: entry.value,
      });
      expect(seen, contains('client.globe.gesture'));
      if (android) {
        final retry =
            Platform.environment['GLOBE_RETRY'] ?? '$media/retry/emulator-5562';
        final loss = jsonDecode(
          File('$retry/budget-stop/telemetry.json').readAsStringSync(),
        ) as List;
        expect(loss.last['event'], 'client.globe.renderer_failed');
        expected.addAll(loss.cast<Map<String, dynamic>>());
      }

      final globe = GlobeController();
      final observed = <GlobeEvent>[];
      final previous = debugDefaultTargetPlatformOverride;
      addTearDown(() {
        globe.dispose();
        messenger.setMockMethodCallHandler(earth, null);
        messenger.setMockMethodCallHandler(device, null);
        debugDefaultTargetPlatformOverride = previous;
      });
      debugDefaultTargetPlatformOverride = android
          ? TargetPlatform.android
          : TargetPlatform.iOS;
      messenger.setMockMethodCallHandler(device, (call) async {
        expect(call.method, 'info');
        expect(call.arguments, isNull);
        return info;
      });
      messenger.setMockMethodCallHandler(earth, (call) async {
        expect(call.method, 'attach');
        return {'mode': 'offline'};
      });
      globe.onTelemetry = (event, properties) =>
          observed.add((event: event, properties: properties));
      await globe.attach(702);
      expect(globe.ready, isTrue);
      var rebuilds = 0;
      globe.addListener(() => rebuilds++);
      for (final packet in expected) {
        await messenger.handlePlatformMessage(
          earth.name,
          earth.codec.encodeMethodCall(MethodCall('telemetry', packet)),
          (_) {},
        );
      }
      expect(rebuilds, 0);
      expect([
        for (final row in observed)
          {'event': row.event, 'properties': row.properties},
      ], expected);
      final checks = await checkTracker(info, observed);
      for (final check in checks.entries) {
        expect(check.value, isTrue, reason: check.key);
      }
      await checkRetry(observed);
      final kinds = observed.map((row) => row.event).toSet();
      debugPrint(
        '$side ${observed.length} native packets, ${kinds.length} names, '
        '${seen['client.globe.gesture']} real gesture packets. Refused batches replayed intact. '
        'Replay verifies logic. Frame rate requires a phone.',
      );
    });
  }
}
