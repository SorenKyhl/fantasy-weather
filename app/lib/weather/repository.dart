import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart' show MethodChannel, PlatformException;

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
    this.get = publicWeatherRequest,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;

  final Directory directory;
  final WeatherFailure? onFailure;
  final Upload upload;
  final GetBytes get;
  final DateTime Function() clock;
  final _active = <WeatherLayer>{};
  final _schedule = <WeatherLayer, DateTime>{};
  final _observations = <WeatherLayer, Observation>{};
  bool _closed = false;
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
    final future = get(uri);
    _metadata[uri] = (now, future);
    return future;
  }

  void close() => _closed = true;

  File _file(WeatherLayer layer, String suffix) =>
      File('${directory.path}/${layer.name}.$suffix');

  Future<void> _loadSaved(WeatherLayer layer) async {
    final map = _file(layer, 'map');
    if (!await map.exists()) return;
    final timestamp = (await map.lastModified()).toUtc();
    if (timestamp.isAfter(clock().toUtc().add(const Duration(minutes: 5)))) {
      return;
    }
    final bytes = await map.readAsBytes();
    if (_closed) return;
    await upload(layer, bytes, timestamp);
    final fresh = layer.isFresh(timestamp, clock().toUtc());
    _observations[layer] = Observation(
      layer,
      timestamp,
      fresh ? SourceState.current : SourceState.saved,
    );
  }

  Future<void> _save(WeatherLayer layer, DateTime time, Uint8List bytes) async {
    final temp = _file(layer, 'part');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.setLastModified(time);
    await temp.rename(_file(layer, 'map').path);
  }

  Future<void> refresh(
    WeatherLayer layer,
    void Function(Observation) publish,
  ) async {
    if (_closed || !_active.add(layer)) return;
    final now = clock().toUtc();
    void report(Observation value) {
      _observations[layer] = value;
      if (!_closed) publish(value);
    }

    try {
      final check = _file(layer, 'check');
      if (!_observations.containsKey(layer)) {
        _observations[layer] = Observation.sample(layer);
        try {
          await directory.create(recursive: true);
          await _loadSaved(layer);
          if (await check.exists()) {
            final last = (await check.lastModified()).toUtc();
            if (!last.isAfter(now)) _schedule[layer] = last.add(layer.refresh);
          }
        } catch (error) {
          // Invalid caches and unavailable disk space do not disable networking.
          if (!_closed && weatherFailureReason(error) != null) {
            onFailure?.call(layer.name, 'cache');
          }
        }
        report(_observations[layer]!);
      }
      final prior = _observations[layer]!;
      if (prior.source == SourceState.current &&
          !layer.isFresh(prior.time, now)) {
        report(Observation(layer, prior.time, SourceState.saved));
      }
      if (_closed || (_schedule[layer]?.isAfter(now) ?? false)) return;
      _schedule[layer] = now.add(layer.refresh);
      try {
        await check.writeAsString('');
        await check.setLastModified(now);
      } on FileSystemException {
        // The in-memory limit is still in force.
      }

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
      if (_closed) return;
      final bytes = await get(layer.map(time));
      if (_closed) return;
      await upload(layer, bytes, time);
      report(Observation(layer, time, SourceState.current));
      try {
        await _save(layer, time, bytes);
      } on FileSystemException {
        // Still current in memory.
      }
    } catch (error) {
      final reason = weatherFailureReason(error);
      if (!_closed && reason != null) onFailure?.call(layer.name, reason);
      final previous = _observations[layer];
      if (previous != null && previous.source == SourceState.current) {
        report(Observation(layer, previous.time, SourceState.saved));
      }
    } finally {
      _active.remove(layer);
    }
  }

  static Future<DateTime> _parseTime(WeatherLayer layer, Uint8List bytes) =>
      Isolate.run(() => layer.latest(bytes));
}
