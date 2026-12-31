import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart' show MethodChannel, PlatformException;

import 'manifest.dart';
import 'source.dart';
import 'wind.dart';

typedef WeatherFailure = void Function(String source, String reason);

enum _WeatherRefusal implements Exception { rateLimit, stale }

/// Never forward arbitrary errors or platform strings. A map rejection
/// already reported by the native renderer has no second Dart event.
String? weatherFailureReason(Object error) {
  if (error is PlatformException) {
    if (error.code == 'map') {
      return error.details == 'reported' ? null : 'upload';
    }
    if (error.code == 'weather_response') {
      final kind = error.details;
      return switch (kind) {
        'timeout' ||
        'network' ||
        'http' ||
        'rate_limit' ||
        'invalid' => kind as String,
        _ => 'network',
      };
    }
    return 'invalid';
  }
  if (error is TimeoutException) return 'timeout';
  if (error == _WeatherRefusal.rateLimit) return 'rate_limit';
  if (error == _WeatherRefusal.stale) return 'stale';
  if (error is HttpException) return 'http';
  if (error is SocketException || error is TlsException) return 'network';
  if (error is FileSystemException) return 'cache';
  if (error is FormatException) return 'decode';
  return 'invalid';
}

typedef GetBytes = Future<Uint8List> Function(Uri url);
typedef Upload = Future<void> Function(
  WeatherLayer layer,
  Uint8List bytes,
  DateTime time,
);

/// One cookie-free request to a fixed public source, without redirects,
/// tracking tokens or a request body.
Future<Uint8List> publicWeatherRequest(
  Uri url, {
  int cap = 4 * 1024 * 1024,
  bool allowEmpty = false,
}) async {
  if (Platform.isIOS) {
    // iOS uses URLSession for weather and terrain. A failed request
    // must keep the cached map, never retry with a different TLS stack.
    const channel = MethodChannel('fantasy_weather/weather');
    final bytes = await channel.invokeMethod<Uint8List>('get', {
      'url': url.toString(),
      'cap': cap,
      'allowEmpty': allowEmpty,
    });
    if (bytes == null || bytes.length > cap) {
      throw const FormatException('Invalid weather response');
    }
    return bytes;
  }
  final client = HttpClient()
    ..userAgent = 'ImageClient/1.0'
    ..connectionTimeout = const Duration(seconds: 8);
  try {
    final request = await client.getUrl(url);
    request.followRedirects = false;
    final response = await request.close().timeout(const Duration(seconds: 20));
    if (allowEmpty && response.statusCode == HttpStatus.noContent) {
      return Uint8List(0);
    }
    if (response.statusCode == HttpStatus.tooManyRequests) {
      throw _WeatherRefusal.rateLimit;
    }
    if (response.statusCode != 200 || response.contentLength > cap) {
      throw HttpException('Map service returned ${response.statusCode}');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final block in response.timeout(const Duration(seconds: 10))) {
      if (bytes.length + block.length > cap) {
        throw const FormatException('Unexpected weather response size');
      }
      bytes.add(block);
    }
    return bytes.takeBytes();
  } finally {
    client.close(force: true);
  }
}

/// The renderer boots with dated samples. A bad response must never replace
/// a working texture or advance the observation timestamp.
class WeatherRepository {
  WeatherRepository({
    required this.directory,
    this.onFailure,
    required this.upload,
    this.manifests,
    this.uploadReady,
    this.directFallback = true,
    GetBytes? get,
    DateTime Function()? clock,
  }) : assert(manifests == null || uploadReady != null),
       _request = get,
       clock = clock ?? DateTime.now;

  final Directory directory;
  final WeatherFailure? onFailure;
  final Upload upload;
  final Upload? uploadReady;
  final WeatherManifests? manifests;
  final bool directFallback;
  final GetBytes? _request;
  Future<Uint8List> _get(Uri url, {int cap = WeatherPicture.limit}) =>
      _request?.call(url) ?? publicWeatherRequest(url, cap: cap);
  final DateTime Function() clock;
  final _active = <WeatherLayer>{};
  final _pending = <WeatherLayer>{};
  final _unreported = <WeatherLayer>{};
  final _listenerFailures = <WeatherLayer>{};
  final _retry = <WeatherLayer, (Uri?, DateTime)>{};
  final _schedule = <WeatherLayer, DateTime>{};
  final _observations = <WeatherLayer, Observation>{};
  bool _closed = false;
  bool _paused = false;
  bool get _stopped => _closed || _paused;
  final _metadata = <Uri, (DateTime, Future<Uint8List>)>{};

  // Both IR layers share one nowCOAST capabilities document. Cache its
  // in-flight request briefly even when one layer loads disk data first.
  Future<Uint8List> _capabilities(Uri uri, DateTime now) {
    final last = _metadata[uri];
    if (last != null &&
        !last.$1.isAfter(now) &&
        now.difference(last.$1) < const Duration(seconds: 45)) {
      return last.$2;
    }
    final future = _get(uri);
    _metadata[uri] = (now, future);
    return future;
  }

  void watch(void Function() changed) {
    if (_closed) return;
    _paused = false;
    manifests?.start(changed);
  }

  void pause() {
    _paused = true;
    manifests?.stop();
  }

  void close() {
    _closed = true;
    pause();
  }

  File _file(WeatherLayer layer, String suffix) =>
      File('${directory.path}/${layer.name}.$suffix');

  // Raw NOAA and ready pictures are different formats. Keep a single
  // atomically replaced file per encoding. Its mtime is observation UTC,
  // never time of receipt. The 64-byte prefix is the manifest's hex digest.
  File _picture(WeatherLayer layer) => _file(layer, '${layer.encoding}.map');

  Future<Observation?> _loadSaved(WeatherLayer layer) async {
    final candidates = <({File file, bool ready, DateTime time})>[];
    for (final ready in [if (manifests != null) true, false]) {
      final file = ready ? _picture(layer) : _file(layer, 'map');
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.file ||
          stat.size > WeatherPicture.limit + (ready ? 64 : 0) ||
          stat.modified.isAfter(clock().add(const Duration(minutes: 5)))) {
        continue;
      }
      candidates.add((file: file, ready: ready, time: stat.modified.toUtc()));
    }
    candidates.sort((a, b) => b.time.compareTo(a.time));
    for (final item in candidates) {
      try {
        var bytes = await item.file.readAsBytes();
        if (item.ready) {
          if (bytes.length <= 64) throw const FormatException('Short map');
          final hash = ascii.decode(Uint8List.sublistView(bytes, 0, 64));
          bytes = Uint8List.sublistView(bytes, 64);
          await WeatherPicture.verify(bytes, hash);
        }
        if (_stopped) return null;
        await (item.ready ? uploadReady! : upload)(layer, bytes, item.time);
        final fresh = layer.isFresh(item.time, clock().toUtc());
        return Observation(
          layer,
          item.time,
          fresh ? SourceState.current : SourceState.saved,
        );
      } catch (error) {
        if (!_stopped && weatherFailureReason(error) != null) {
          onFailure?.call(layer.name, 'cache');
        }
      }
    }
    return null;
  }

  Future<void> _save(
    WeatherLayer layer,
    DateTime time,
    Uint8List bytes, {
    String? digest,
  }) async {
    final temp = _file(layer, 'part');
    final file = await temp.open(mode: FileMode.write);
    try {
      if (digest != null) await file.writeFrom(ascii.encode(digest));
      await file.writeFrom(bytes);
      await file.flush();
    } finally {
      await file.close();
    }
    await temp.setLastModified(time);
    await temp.rename(
      (digest == null ? _file(layer, 'map') : _picture(layer)).path,
    );
  }

  /// Returns false only when direct recovery is appropriate. A healthy
  /// listener never races a NOAA poll at launch or between snapshots.
  Future<bool> _published(
    WeatherLayer layer,
    void Function(Observation) report,
  ) async {
    final feed = manifests!;
    // One bounded report per affected layer per listener outage. The minute
    // tick retries a terminal listener and must not repeat the same report.
    if (feed.failure case final reason?) {
      if (_listenerFailures.add(layer)) onFailure?.call(layer.name, reason);
    } else if (!feed.waiting) {
      _listenerFailures.remove(layer);
    }
    final doc = feed[layer];
    if (doc == null) return feed.waiting;
    if (doc['version'] != 1) return true;
    final now = clock().toUtc();
    final prior = _observations[layer]!;
    final failed = _retry[layer];
    Uri? attempted;
    try {
      final picture = WeatherPicture.parse(layer, doc, emulator: feed.emulator);
      final fixture =
          feed.emulator && picture.time == DateTime.parse(layer.sampleTime);
      if (!fixture && !layer.isFresh(picture.time, now)) return feed.waiting;
      if (prior.source != SourceState.sample &&
          !picture.time.isAfter(prior.time)) {
        return true;
      }
      attempted = picture.url;
      if (failed != null && failed.$1 == attempted && failed.$2.isAfter(now)) {
        return feed.waiting;
      }
      final bytes = await _get(picture.url, cap: picture.size);
      if (_stopped) return true;
      if (bytes.length != picture.size) {
        throw const FormatException('Weather picture length');
      }
      await WeatherPicture.verify(bytes, picture.digest);
      // An intervening snapshot may supersede the in-flight object. The
      // queued refresh will pick up the latest one, even during a burst.
      final current = feed[layer];
      if (_stopped ||
          current == null ||
          current['version'] != 1 ||
          current['url'] != doc['url'] ||
          current['sha256'] != picture.digest) {
        return true;
      }
      await uploadReady!(layer, bytes, picture.time);
      _retry.remove(layer);
      final fresh = !fixture && layer.isFresh(picture.time, clock().toUtc());
      report(
        Observation(
          layer,
          picture.time,
          fresh ? SourceState.current : SourceState.saved,
        ),
      );
      try {
        await _save(layer, picture.time, bytes, digest: picture.digest);
      } on FileSystemException {
        // A full disk need not displace a verified texture.
      }
      return true;
    } catch (_) {
      if (_stopped || feed[layer]?['url'] != doc['url']) return true;
      if (failed != null && failed.$1 == attempted && failed.$2.isAfter(now)) {
        return feed.waiting;
      }
      _retry[layer] = (attempted, now.add(layer.refresh));
      rethrow;
    }
  }

  Future<void> refresh(
    WeatherLayer layer,
    void Function(Observation) publish,
  ) async {
    if (_stopped) return;
    if (!_active.add(layer)) {
      if (manifests != null) _pending.add(layer);
      return;
    }
    try {
      do {
        await _refresh(layer, publish);
      } while (_pending.remove(layer) && !_stopped);
    } finally {
      _active.remove(layer);
    }
  }

  Future<void> _refresh(
    WeatherLayer layer,
    void Function(Observation) publish,
  ) async {
    final now = clock().toUtc();
    void report(Observation value) {
      _observations[layer] = value;
      // A map already sent to Metal can finish while the app is inactive.
      // Deliver the accepted time on resume without transferring it again.
      if (_stopped) {
        _unreported.add(layer);
      } else {
        publish(value);
      }
    }

    try {
      final check = _file(layer, 'check');
      if (!_observations.containsKey(layer)) {
        Observation? saved;
        try {
          await directory.create(recursive: true);
          saved = await _loadSaved(layer);
          if (await check.exists()) {
            final last = (await check.lastModified()).toUtc();
            if (!last.isAfter(now)) _schedule[layer] = last.add(layer.refresh);
          }
        } catch (error) {
          // Invalid caches and unavailable disk space do not disable networking.
          if (!_stopped && weatherFailureReason(error) != null) {
            onFailure?.call(layer.name, 'cache');
          }
        }
        if (_stopped && saved == null) return;
        report(saved ?? Observation.sample(layer));
      } else if (_unreported.remove(layer)) {
        publish(_observations[layer]!);
      }
      if (_stopped) return;
      final prior = _observations[layer]!;
      if (prior.source == SourceState.current &&
          !layer.isFresh(prior.time, now)) {
        report(Observation(layer, prior.time, SourceState.saved));
      }
      if (manifests != null) {
        try {
          if (await _published(layer, report)) return;
        } catch (error) {
          final reason = weatherFailureReason(error);
          if (!_stopped && reason != null) onFailure?.call(layer.name, reason);
        }
        if (manifests!.emulator || manifests!.waiting || _stopped) return;
      }
      if (!directFallback) return;
      if (_schedule[layer]?.isAfter(now) ?? false) return;
      _schedule[layer] = now.add(layer.refresh);
      try {
        await check.writeAsString('');
        await check.setLastModified(now);
      } on FileSystemException {
        // The in-memory limit is still in force.
      }

      if (_stopped) return;
      final time = layer == WeatherLayer.wind
          ? WindGrid.validAt(now)
          : await _parseTime(
              layer,
              await _capabilities(layer.capabilities, now),
            );
      if (!layer.isFresh(time, now)) throw _WeatherRefusal.stale;
      if (prior.source != SourceState.sample && !time.isAfter(prior.time)) {
        if (time == prior.time) {
          report(Observation(layer, time, SourceState.current));
        }
        return;
      }
      if (_stopped) return;
      final bytes = await _get(layer.map(time));
      if (_stopped) return;
      await upload(layer, bytes, time);
      report(Observation(layer, time, SourceState.current));
      try {
        await _save(layer, time, bytes);
      } on FileSystemException {
        // Still current in memory.
      }
    } catch (error) {
      final reason = weatherFailureReason(error);
      if (!_stopped && reason != null) onFailure?.call(layer.name, reason);
      final previous = _observations[layer];
      if (previous != null && previous.source == SourceState.current) {
        report(Observation(layer, previous.time, SourceState.saved));
      }
    }
  }

  static Future<DateTime> _parseTime(WeatherLayer layer, Uint8List bytes) =>
      Isolate.run(() => layer.latest(bytes));
}
