import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:crypto/crypto.dart';
import 'package:fantasy_weather/globe/city.dart';
import 'package:fantasy_weather/weather/manifest.dart';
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
  group('weather_maps', manifestTests);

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

// An independent copy of the wire fields in backend/docs/weather-maps.md.
Map<String, dynamic> manifest(
  WeatherLayer layer,
  DateTime time,
  Uint8List body, {
  bool local = false,
}) {
  const world = [-180, -90, 180, 90];
  final (encoding, ext, w, h, bounds, refresh, age) = switch (layer) {
    WeatherLayer.radar => (
      'r8_png',
      'png',
      2048,
      1024,
      [-130, 20, -60, 55],
      300,
      1500,
    ),
    WeatherLayer.clouds => ('wms_jpeg', 'jpg', 4096, 2048, world, 3600, 21600),
    WeatherLayer.goes => (
      'wms_jpeg',
      'jpg',
      4096,
      2048,
      [-135, 11, -57, 50],
      600,
      2700,
    ),
    WeatherLayer.lightning => ('wms_png', 'png', 2048, 1024, world, 900, 3600),
    WeatherLayer.wind => ('grib2', 'grib2', 360, 181, world, 10800, 21600),
  };
  final digest = sha256.convert(body).toString();
  final prefix = local
      ? 'http://127.0.0.1:8090/weather-maps/files'
      : 'https://storage.googleapis.com/fantasy-snowfall-dev-weather-maps';
  final stamp = time
      .toIso8601String()
      .replaceAll(RegExp(r'[:-]|\.000'), '')
      .toLowerCase();
  return {
    'version': 1,
    'layer': layer.name,
    'encoding': encoding,
    'width': w,
    'height': h,
    'bbox': bounds,
    'refresh_s': refresh,
    'max_age_s': age,
    'content_type': switch (ext) {
      'jpg' => 'image/jpeg',
      'png' => 'image/png',
      _ => 'application/octet-stream',
    },
    'observed_at': Timestamp.fromDate(time),
    'url': '$prefix/${layer.name}/$stamp-${digest.substring(0, 8)}.$ext',
    'sha256': digest,
    'bytes': body.length,
  };
}

void manifestTests() {
  const radar = WeatherLayer.radar;
  final initial = DateTime.utc(2026, 12, 31, 15, 5, 58);
  final data = Uint8List.fromList([1, 2, 3]);
  final first = manifest(radar, initial, data);
  late StreamController<MapSnapshot> stream;
  late Directory dir;
  late DateTime now;
  final downloads = <Uri>[], ready = <DateTime>[], raw = <DateTime>[];
  final failures = <String>[];
  final reports = <Observation>[];

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('weather-manifest-');
    stream = StreamController.broadcast(sync: true);
    now = initial;
    downloads.clear();
    ready.clear();
    raw.clear();
    reports.clear();
    failures.clear();
  });
  tearDown(() async {
    await stream.close();
    await dir.delete(recursive: true);
  });
  WeatherRepository client({
    bool fallback = true,
    bool local = false,
    GetBytes? download,
    Upload? accept,
    void Function()? onChange,
  }) {
    final store = WeatherRepository(
      directory: dir,
      clock: () => now,
      manifests: WeatherManifests(() => stream.stream, emulator: local),
      directFallback: fallback,
      get: (url) async {
        downloads.add(url);
        if (download != null) return download(url);
        if (url == radar.capabilities) {
          return metadata(radar, now.toIso8601String());
        }
        return data;
      },
      upload: (_, _, time) async => raw.add(time),
      uploadReady: accept ?? (_, _, time) async => ready.add(time),
      onFailure: (layer, reason) => failures.add('$layer/$reason'),
    )..watch(onChange ?? () {});
    addTearDown(store.close);
    return store;
  }

  void send(Map<String, dynamic>? doc, {bool cache = false}) =>
      stream.add((documents: {'radar': ?doc}, fromCache: cache));
  Future<void> read(WeatherRepository store) =>
      store.refresh(radar, reports.add);

  testWidgets('an initial cache miss has a bounded wait for the server', (
    tester,
  ) async {
    var notices = 0;
    final feed = WeatherManifests(() => stream.stream)..start(() => notices++);
    send(null, cache: true);
    await tester.pump(const Duration(seconds: 9));
    expect(feed.waiting, isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect(feed.waiting, isFalse);
    expect(feed.failure, 'timeout');
    expect(notices, 2);
    send(first);
    expect(feed[radar], first);
    expect(feed.failure, isNull);
    feed.stop();
    expect(stream.hasListener, isFalse);
  });

  test('validates the grid, encoding, content address and exact bucket', () {
    for (final layer in WeatherLayer.values) {
      for (final local in [false, true]) {
        final doc = manifest(layer, initial, data, local: local);
        final accepted = WeatherPicture.parse(layer, doc, emulator: local);
        expect(accepted.time, initial);
        expect(accepted.url.toString(), doc['url']);
        expect(
          () => WeatherPicture.parse(layer, doc, emulator: !local),
          throwsFormatException,
        );
      }
    }
    final url = first['url'] as String;
    for (final (key, value) in <(String, Object?)>[
      ('encoding', 'wms_png'),
      ('version', 2),
      ('layer', 'goes'),
      ('height', 2048),
      ('content_type', 'image/jpeg'),
      ('bbox', [20, -130, 55, -60]),
      ('width', 0),
      ('bytes', -1),
      ('bytes', 4194305),
      ('bytes', 2.5),
      ('sha256', 'a' * 64),
      ('sha256', null),
      ('observed_at', initial.toString()),
      (
        'observed_at',
        Timestamp.fromDate(initial.add(const Duration(microseconds: 1))),
      ),
      ('max_age_s', 3600),
      ('refresh_s', 1),
      ('url', '$url?token=test'),
      ('url', url.replaceFirst('dev-', 'other-')),
      ('url', url.replaceFirst('/radar/', '/radar/../radar/')),
      ('url', url.replaceFirst('t150558', 't150559')),
    ]) {
      expect(
        () => WeatherPicture.parse(radar, {
          ...first,
          key: value,
        }, emulator: false),
        throwsFormatException,
        reason: key,
      );
    }
  });

  test(
    'waits on the initial cache miss and transfers once per observation',
    () async {
      var changes = 0;
      final store = client(onChange: () => changes++);
      store.watch(() => fail('double subscription'));
      send(null, cache: true);
      await read(store);
      expect(downloads, isEmpty);
      for (final cache in [true, false]) {
        send(first, cache: cache);
        await read(store);
      }
      now = now.add(radar.refresh);
      send({
        ...first,
        'last_error': 'upstream',
        'written_at': Timestamp.fromDate(now),
      });
      await read(store);
      send(manifest(radar, initial.subtract(const Duration(minutes: 1)), data));
      await read(store);
      expect(downloads.map((u) => u.toString()), [first['url']]);
      expect(ready, [initial]);
      expect(raw, isEmpty);
      expect(changes, 5);
      send(manifest(radar, now, data));
      await read(store);
      expect(ready, [initial, now]);
      expect(reports.last.source, SourceState.current);
      expect(failures, isEmpty);
      store.pause();
      expect(stream.hasListener, isFalse);
      store.watch(() {});
      expect(stream.hasListener, isTrue);
      store.close();
      expect(stream.hasListener, isFalse);
    },
  );

  test(
    'ignores an obsolete download and consumes the newest burst update',
    () async {
      final started = Completer<void>();
      final pending = Completer<Uint8List>();
      final latest = initial.add(const Duration(minutes: 4));
      now = latest;
      final store = client(
        download: (url) async {
          if (!started.isCompleted) {
            started.complete();
            return pending.future;
          }
          return data;
        },
      );
      send(first);
      final active = read(store);
      await started.future;
      for (var i = 1; i <= 4; i++) {
        send(manifest(radar, initial.add(Duration(minutes: i)), data));
        await read(store);
      }
      pending.complete(data);
      await active;
      expect(reports.last.time, latest);
      expect(downloads.length, 2);
      expect(ready, [latest]);
      expect(raw, isEmpty);
      expect(failures, isEmpty);
    },
  );

  test('one collection serves each enabled layer independently', () async {
    final docs = {
      for (final layer in WeatherLayer.values)
        layer.name: manifest(layer, initial, data),
    };
    final restored = <WeatherLayer>[];
    final active = WeatherLayer.values.toSet()..remove(WeatherLayer.wind);
    final store = client(
      accept: (layer, bytes, time) async {
        expect(bytes, data);
        restored.add(layer);
      },
    );
    Future<void> snapshot() async {
      stream.add((documents: Map.of(docs), fromCache: false));
      await Future.wait([
        for (final layer in active) store.refresh(layer, reports.add),
      ]);
    }

    await snapshot();
    expect(restored, unorderedEquals(active));
    expect(downloads.length, 4);
    docs['clouds'] = {...docs['clouds']!, 'last_error': 'upstream'};
    await snapshot();
    expect(downloads.length, 4);
    active.add(WeatherLayer.wind);
    await snapshot();
    expect(restored.last, WeatherLayer.wind);
    expect(downloads.length, 5);
    now = now.add(const Duration(minutes: 1));
    docs['goes'] = manifest(WeatherLayer.goes, now, data);
    await snapshot();
    expect(downloads.length, 6);
    expect(downloads.last.toString(), docs['goes']!['url']);
    expect(restored.last, WeatherLayer.goes);
    expect(raw, isEmpty);
    expect(failures, isEmpty);
    store.close();
    final reopened = client();
    stream.add((documents: docs, fromCache: true));
    await Future.wait([
      for (final layer in active) reopened.refresh(layer, reports.add),
    ]);
    expect(downloads.length, 6);
    expect(ready.length, 5);
    expect(raw, isEmpty);
  });

  test(
    'separate verified cache survives relaunch and detects corruption',
    () async {
      final legacy = File('${dir.path}/radar.map');
      final old = initial.subtract(const Duration(minutes: 5));
      await legacy.writeAsBytes(data);
      await legacy.setLastModified(old);
      for (var attempt = 0; attempt < 2; attempt++) {
        final store = client();
        send(first);
        await read(store);
        store.close();
      }
      expect(downloads.length, 1);
      expect(ready, [initial, initial]);
      expect(raw, [old]);
      final cache = File('${dir.path}/radar.r8_png.map');
      expect(await cache.length(), 64 + data.length);
      expect((await cache.lastModified()).toUtc(), initial);
      final damaged = await cache.readAsBytes();
      damaged.last ^= 1;
      await cache.writeAsBytes(damaged);
      await cache.setLastModified(initial);
      final store = client();
      send(first);
      await read(store);
      expect(raw, [old, old]);
      expect(ready.last, initial);
      expect(failures, ['radar/cache']);
      expect(downloads.length, 2);
      now = now.add(const Duration(hours: 1));
      send({...first, 'version': 2});
      await read(store);
      expect(reports.last.source, SourceState.saved);
      expect(downloads.length, 2);
    },
  );

  test(
    'a bad length, SHA, or native decode keeps the last good frame',
    () async {
      final store = client(
        fallback: false,
        download: (url) async => switch (downloads.length) {
          2 => Uint8List(0),
          3 => Uint8List(data.length),
          _ => data,
        },
        accept: (_, _, time) async {
          if (time != initial) {
            throw PlatformException(code: 'map', details: 'reported');
          }
          ready.add(time);
        },
      );
      for (var i = 0; i < 4; i++) {
        now = initial.add(Duration(minutes: i));
        send(manifest(radar, now, data));
        await read(store);
        await read(store);
      }
      expect(ready, [initial]);
      expect(reports.last.time, initial);
      expect(downloads.length, 4);
      expect(failures, ['radar/decode', 'radar/decode']);
      expect(raw, isEmpty);
      expect(
        (await File('${dir.path}/radar.r8_png.map').lastModified()).toUtc(),
        initial,
      );
    },
  );

  test(
    'missing, stale or failed publication recovers only on the direct cadence',
    () async {
      final store = client();
      send(null);
      await read(store);
      expect(downloads, [radar.capabilities, radar.map(initial)]);
      send(manifest(radar, initial.subtract(const Duration(days: 2)), data));
      await read(store);
      expect(downloads.length, 2);
      now = now.add(radar.refresh);
      stream.addError(const SocketException('offline'));
      await read(store);
      expect(raw, [initial, now]);
      expect(stream.hasListener, isFalse);
      store.watch(() {});
      now = now.add(const Duration(minutes: 1));
      send(manifest(radar, now, data));
      await read(store);
      expect(ready, [now]);
      expect(downloads.length, 5);
    },
  );

  test(
    'fallback off never polls NOAA and old fixtures are marked saved',
    () async {
      final store = client(fallback: false);
      send(null);
      await read(store);
      send(manifest(radar, initial.add(const Duration(minutes: 6)), data));
      await read(store);
      stream.addError(const SocketException('stopped'));
      await read(store);
      expect(downloads, isEmpty);
      store.close();
      final local = client(local: true);
      final time = DateTime.parse(radar.sampleTime);
      send(manifest(radar, time, data, local: true));
      await read(local);
      expect(downloads.single.host, '127.0.0.1');
      expect(reports.last.source, SourceState.saved);
    },
  );

  test(
    'a failed picture falls back once, then a new publication takes over',
    () async {
      final store = client(
        download: (url) async {
          if (downloads.length == 1) throw const SocketException('offline');
          if (url == radar.capabilities) {
            return metadata(radar, initial.toIso8601String());
          }
          return data;
        },
      );
      send(first);
      await read(store);
      await read(store);
      expect(failures, ['radar/network']);
      expect(raw, [initial]);
      expect(ready, isEmpty);
      expect(downloads.length, 3);
      now = now.add(const Duration(minutes: 1));
      send(manifest(radar, now, data));
      await read(store);
      expect(downloads.length, 4);
      expect(ready, [now]);
    },
  );

  test('a listener outage is reported once until a server snapshot', () async {
    final store = client(fallback: false);
    for (var i = 0; i < 3; i++) {
      stream.addError(const SocketException('offline'));
      await read(store);
      store.watch(() {});
      await read(store);
    }
    expect(failures, ['radar/network']);
    send(first);
    await read(store);
    expect(ready, [initial]);
    stream.addError(const SocketException('offline'));
    await read(store);
    expect(failures, ['radar/network', 'radar/network']);
    expect(raw, isEmpty);
  });

  test(
    'a native upload finishing in background reports once on resume',
    () async {
      final submitted = Completer<void>();
      final finished = Completer<void>();
      final store = client(
        accept: (_, _, time) async {
          submitted.complete();
          await finished.future;
          ready.add(time);
        },
      );
      send(first);
      final task = read(store);
      await submitted.future;
      store.pause();
      finished.complete();
      await task;
      expect(reports.single.source, SourceState.sample);
      store.watch(() {});
      send(first);
      await read(store);
      await read(store);
      expect(reports.length, 2);
      expect(reports.last.time, initial);
      expect(ready, [initial]);
      expect(downloads.length, 1);
    },
  );

  test('a paused or disposed listener cannot install a late picture', () async {
    final request = Completer<Uint8List>();
    final started = Completer<void>();
    final store = client(
      download: (_) async {
        started.complete();
        return request.future;
      },
    );
    send(first);
    final task = read(store);
    await started.future;
    store.pause();
    request.complete(data);
    await task;
    store.close();
    await read(store);
    expect(ready, isEmpty);
    expect(raw, isEmpty);
    expect(failures, isEmpty);
  });
}
