import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fantasy_weather/weather/repository.dart';
import 'package:fantasy_weather/weather/source.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List metadata(WeatherLayer layer, String stamp) => utf8.encode('''
<WMS_Capabilities xmlns="http://www.opengis.net/wms">
  <Capability><Layer>
    <Layer><Name>other</Name><Dimension name="time" default="1999-01-01T00:00:00Z"/></Layer>
    <Layer><Name>${layer.layer}</Name><Dimension units="ISO8601" name="time" default="$stamp"/></Layer>
  </Layer></Capability>
</WMS_Capabilities>''');

void main() {
  test('WMS dimensions have the same geographic axes as the shader', () {
    for (final layer in WeatherLayer.values) {
      if (layer == WeatherLayer.wind) continue;
      final time = DateTime.utc(2026, 12, 27, 14, 25);
      final map = layer.map(time);
      expect(map.scheme, 'https');
      expect(map.host, endsWith('.noaa.gov'));
      expect(map.userInfo, isEmpty);
      expect(map.queryParameters['TIME'], '2026-12-27T14:25:00Z');
      expect(map.queryParameters['CRS'], 'CRS:84');
      expect(map.queryParameters['BBOX'], switch (layer) {
        WeatherLayer.radar => '-130,20,-60,55',
        WeatherLayer.goes => '-135,11,-57,50',
        _ => '-180,-90,180,90',
      });
      expect(layer.latest(metadata(layer, time.toIso8601String())), time);
      expect(
        () => layer.latest(metadata(layer, 'current')),
        throwsFormatException,
      );
      expect(
        () => layer.latest(metadata(layer, '2026-12-27T12:00')),
        throwsFormatException,
      );
    }
  });

  test(
    'satellite layers share metadata but request different observations',
    () async {
      final dir = await Directory.systemTemp.createTemp('satellite-test-');
      addTearDown(() => dir.delete(recursive: true));
      const world = WeatherLayer.clouds;
      const us = WeatherLayer.goes;
      final downloaded = <Uri>[];
      final stamps = <WeatherLayer, DateTime>{};
      final now = DateTime.utc(2026, 12, 27, 20, 8);
      final store = WeatherRepository(
        directory: dir,
        clock: () => now,
        get: (url) async {
          downloaded.add(url);
          if (url == world.capabilities) {
            return utf8.encode("""
<WMS_Capabilities xmlns="http://www.opengis.net/wms"><Capability><Layer>
<Layer><Name>${world.layer}</Name><Dimension name="time" default="2026-12-27T18:00:00Z"/></Layer>
<Layer><Name>${us.layer}</Name><Dimension name="time" default="2026-12-27T20:03:00Z"/></Layer>
</Layer></Capability></WMS_Capabilities>""");
          }
          return Uint8List.fromList([1]);
        },
        upload: (layer, bytes, time) async {},
      );
      await Future.wait([
        for (final layer in [world, us])
          store.refresh(layer, (observation) {
            if (observation.source == SourceState.current) {
              stamps[layer] = observation.time;
            }
          }),
      ]);
      expect(stamps[us], DateTime.utc(2026, 12, 27, 20, 3));
      expect(stamps[world], DateTime.utc(2026, 12, 27, 18));
      expect(
        downloaded,
        unorderedEquals([
          world.capabilities,
          world.map(stamps[world]!),
          us.map(stamps[us]!),
        ]),
      );
      store.close();
    },
  );

  group('weather lifecycle', () {
    const layer = WeatherLayer.radar;
    late Directory dir;
    late DateTime now;
    late String timestamp;
    late int hits;
    late bool offline, badData;
    final seen = <Observation>[];
    final uploads = <int>[];

    WeatherRepository client() => WeatherRepository(
      clock: () => now,
      directory: dir,
      get: (url) async {
        hits++;
        if (offline) throw const SocketException('offline');
        if (url == layer.capabilities) return metadata(layer, timestamp);
        return Uint8List.fromList([badData ? 0 : hits]);
      },
      upload: (layer, bytes, time) async {
        if (bytes.first == 0) throw const FormatException('Invalid image');
        uploads.add(bytes.first);
      },
    );

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('earth-test-');
      now = DateTime.utc(2026, 12, 27, 19, 20);
      timestamp = '2026-12-27T19:19:00Z';
      hits = 0;
      offline = badData = false;
      seen.clear();
      uploads.clear();
    });
    tearDown(() async => dir.delete(recursive: true));

    test(
      'first launch offline falls back and retries on cadence only',
      () async {
        offline = true;
        final store = client();
        await store.refresh(layer, seen.add);
        expect(seen.last.source, SourceState.sample);
        expect(hits, 1);
        offline = false;
        await store.refresh(layer, seen.add);
        expect(hits, 1);
        now = now.add(layer.refresh);
        await store.refresh(layer, seen.add);
        expect(hits, 3);
        expect(seen.last.source, SourceState.current);
        expect(seen.last.utc, '19:19 UTC');
      },
    );

    test(
      'deduplicates concurrent refreshes and unchanged observation times',
      () async {
        final store = client();
        await Future.wait(
          List.generate(5, (_) => store.refresh(layer, seen.add)),
        );
        expect(hits, 2);
        now = now.add(layer.refresh);
        await store.refresh(layer, seen.add);
        expect(hits, 3);
        expect(uploads, [2]);
        await client().refresh(layer, seen.add);
        expect(hits, 3);
        expect(uploads, [2, 2]);
      },
    );

    test(
      'a failed decode never replaces a good frame or its timestamp',
      () async {
        final store = client();
        await store.refresh(layer, seen.add);
        now = now.add(layer.refresh);
        timestamp = now.toIso8601String();
        badData = true;
        await store.refresh(layer, seen.add);
        expect(seen.last.source, SourceState.saved);
        expect(seen.last.utc, '19:19 UTC');
        expect(uploads, [2]);
        now = now.add(const Duration(days: 3));
        offline = true;
        await client().refresh(layer, seen.add);
        expect(uploads, [2, 2]);
        expect(seen.last.source, SourceState.saved);
      },
    );

    test('stale, future and malformed metadata never fetches a map', () async {
      final store = client();
      for (final time in [
        '2000-01-01T00:00:00Z',
        '2100-01-01T00:00:00Z',
        'latest',
      ]) {
        timestamp = time;
        await store.refresh(layer, seen.add);
        now = now.add(layer.refresh);
      }
      expect(seen.last.source, SourceState.sample);
      expect(hits, 3);
      expect(uploads, isEmpty);
    });
  });
}
