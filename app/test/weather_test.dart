import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fantasy_weather/globe/city.dart';
import 'package:fantasy_weather/weather/repository.dart';
import 'package:fantasy_weather/weather/station.dart';
import 'package:fantasy_weather/weather/source.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';

Uint8List metadata(WeatherLayer layer, String stamp) => utf8.encode('''
<WMS_Capabilities xmlns="http://www.opengis.net/wms">
  <Capability><Layer>
    <Layer><Name>other</Name><Dimension name="time" default="1999-01-01T00:00:00Z"/></Layer>
    <Layer><Name>${layer.layer}</Name><Dimension units="ISO8601" name="time" default="$stamp"/></Layer>
  </Layer></Capability>
</WMS_Capabilities>''');

void main() {
  test('load failures use bounded categories and omit native duplicates', () {
    expect(weatherFailureReason(TimeoutException('private')), 'timeout');
    expect(weatherFailureReason(const HttpException('private')), 'http');
    expect(weatherFailureReason(const FormatException('private')), 'decode');
    for (final (details, expected) in [
      ('rate_limit', 'rate_limit'),
      ('http', 'http'),
      ('private', 'network'),
      (null, 'network'),
    ]) {
      expect(
        weatherFailureReason(
          PlatformException(code: 'weather_response', details: details),
        ),
        expected,
      );
    }
    expect(
      weatherFailureReason(PlatformException(code: 'map', details: 'reported')),
      isNull,
    );
    expect(weatherFailureReason(PlatformException(code: 'map')), 'upload');
    expect(weatherFailureReason(StateError('private')), 'invalid');
  });

  group('City weather', () {
    final received = DateTime.utc(2026, 12, 29, 11, 5);
    final epoch = received.millisecondsSinceEpoch ~/ 1000;
    Map<String, Object?> metar(
      String? code, {
      String id = 'KBGR',
      int age = 180,
      Object wind = 30,
    }) => {
      'icaoId': id,
      'wxString': code,
      'obsTime': epoch - age,
      'wdir': wind,
      'wspd': 13,
    };
    StationBatch decode(List<Object?> rows) =>
        StationWeather.decode(utf8.encode(jsonEncode(rows)), received);

    test('the public request is fixed and independent of team and camera', () {
      final url = StationWeather.uri;
      expect(url.scheme, 'https');
      expect(url.host, 'aviationweather.gov');
      expect(url.path, '/api/data/metar');
      expect(url.userInfo, isEmpty);
      expect(url.queryParameters.keys, unorderedEquals(['ids', 'format']));
      final codes = url.queryParameters['ids']!.split(',');
      expect(codes, orderedEquals(codes.toList()..sort()));
      expect(codes.toSet().length, 16);
      expect(
        sampleDraft.map((city) => city.name),
        unorderedEquals(stationByCity.keys),
      );
      expect(stationByCity[sampleDraft.first.name], 'KBUF');
      expect(stationByCity[sampleDraft[7].name], 'KMSY');
      expect(stationByCity[sampleDraft[14].name], 'KBGR');
    });

    test('standalone, mixed, freezing and convective METAR groups', () {
      for (final (code, rain, snow, thunder) in [
        ('-RA', 1, 0, false),
        ('SHRA', 2, 0, false),
        ('+RA BR', 3, 0, false),
        ('-FZDZ', 1, 0, false),
        ('FZRA', 2, 0, false),
        ('+SN BLSN', 0, 3, false),
        ('-SHSN', 0, 1, false),
        ('SN', 0, 2, false),
        ('-RASN', 1, 1, false),
        ('+TSRA BR', 3, 0, true),
        ('TSSN', 0, 2, true),
        ('TS', 0, 0, true),
        ('+TSRASN', 3, 3, true),
        ('TSGR', 0, 0, true),
        ('SG', 0, 2, false),
        ('VCTS VCSH BLSN RE-RA UP FG', 0, 0, false),
        ('BR RMK TSRA', 0, 0, false),
        ('VC+TSRA VCSHRA RETSRA', 0, 0, false),
        (null, 0, 0, false),
      ]) {
        final r = decode([metar(code)])['KBGR']!;
        expect(
          (r.rain, r.snow, r.thunder),
          (rain, snow, thunder),
          reason: code,
        );
        expect((r.from, r.knots), (30.0, 13.0));
        expect(
          r.payload.keys,
          unorderedEquals([
            'observed',
            'rain',
            'snow',
            'thunder',
            'from',
            'knots',
          ]),
        );
      }
      final variable = decode([metar('SN', wind: 'VRB')])['KBGR']!;
      expect((variable.from, variable.knots), (0.0, 0.0));
    });

    test('a newer clear report supersedes precipitation even out of order', () {
      final reports = decode([
        metar(null),
        metar('+RA', age: 300),
        metar('+TSRA', id: 'KXYZ'),
        metar('RA', id: 'KPDX', age: 90 * 60),
        metar('SN', id: 'KBUF', age: -301),
        {'icaoId': 'KSEA', 'obsTime': 'yesterday', 'wxString': 'RA'},
        null,
      ]);
      expect(reports.keys, ['KBGR']);
      expect(reports['KBGR']!.rain, 0);
      expect(StationWeather.decode(Uint8List(0), received), isEmpty);
      expect(
        () => StationWeather.decode(utf8.encode('{}'), received),
        throwsFormatException,
      );
      expect(
        () => StationWeather.decode(Uint8List(128 * 1024 + 1), received),
        throwsFormatException,
      );
    });

    test(
      'fresh cache survives an outage but never its expiry or a 204',
      () async {
        final dir = await Directory.systemTemp.createTemp('city-weather-test-');
        addTearDown(() => dir.delete(recursive: true));
        var now = received;
        final attempts = <Uri>[];
        var online = true, noData = false;
        final failures = <String>[];
        StationWeather client() => StationWeather(
          directory: dir,
          onFailure: (source, reason) => failures.add('$source/$reason'),
          clock: () => now,
          get: (url) async {
            attempts.add(url);
            if (!online) throw const SocketException('offline');
            return noData
                ? Uint8List(0)
                : utf8.encode(jsonEncode([metar('+TSRA')]));
          },
        );
        StationBatch observations = const {};
        void accept(StationBatch b) => observations = b;
        final original = client();
        await Future.wait([original.refresh(accept), original.refresh(accept)]);
        expect(attempts, [StationWeather.uri]);
        expect(observations['KBGR']!.thunder, isTrue);
        original.close();
        observations = const {};
        final reopened = client();
        now = received.add(const Duration(minutes: 9));
        await reopened.refresh(accept);
        expect(attempts.length, 1);
        expect(observations['KBGR']!.rain, 3);
        online = false;
        now = received.add(const Duration(minutes: 10));
        await reopened.refresh(accept);
        expect(attempts.length, 2);
        expect(failures, ['stations/network']);
        expect(observations, isNotEmpty);
        now = received.add(const Duration(minutes: 87));
        await reopened.refresh(accept);
        expect(observations, isEmpty);
        reopened.close();
        online = true;
        now = received.add(const Duration(minutes: 20));
        final clear = client();
        await clear.refresh(accept);
        expect(observations, isNotEmpty);
        noData = true;
        now = now.add(StationWeather.cadence);
        await clear.refresh(accept);
        expect(observations, isEmpty);
        expect(failures, ['stations/network', 'stations/network']);
        clear.close();
        final after = attempts.length;
        await clear.refresh(accept);
        expect(attempts.length, after);
      },
    );
  });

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
    final failures = <String>[];

    WeatherRepository client() => WeatherRepository(
      onFailure: (source, reason) => failures.add('$source/$reason'),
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
      failures.clear();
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
        expect(failures, ['radar/network']);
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
        expect(failures, ['radar/decode', 'radar/network']);
      },
    );

    test(
      'no duplicate report after a marked native failure or disposal',
      () async {
        final gate = Completer<Uint8List>();
        final requested = Completer<void>();
        final store = WeatherRepository(
          directory: dir,
          clock: () => now,
          onFailure: (source, reason) => failures.add('$source/$reason'),
          get: (url) async {
            if (url == layer.capabilities) return metadata(layer, timestamp);
            if (now.minute == 20) return Uint8List(2);
            requested.complete();
            return gate.future;
          },
          upload: (_, _, _) async =>
              throw PlatformException(code: 'map', details: 'reported'),
        );
        await store.refresh(layer, seen.add);
        expect(failures, isEmpty);
        now = now.add(layer.refresh);
        final closing = store.refresh(layer, seen.add);
        await requested.future;
        store.close();
        gate.completeError(const SocketException('private'));
        await closing;
        expect(failures, isEmpty);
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
      expect(failures, ['radar/stale', 'radar/stale', 'radar/decode']);
    });
  });
}
