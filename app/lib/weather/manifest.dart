import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show listEquals;

import 'source.dart';

/// The same document shape is used for an initial cache snapshot and each
/// server update. A cache miss is not proof the server has no picture.
typedef MapSnapshot = ({
  Map<String, Map<String, dynamic>> documents,
  bool fromCache,
});

/// One foreground subscription for all layers, independent of the roster.
/// Firestore owns reconnection. A terminal listener error retries on the next
/// foreground minute, without creating a loop of listeners.
class WeatherManifests {
  WeatherManifests(this._watch, {this.emulator = false});

  static WeatherManifests? forIOS() {
    if (!Platform.isIOS || Firebase.apps.isEmpty) return null;
    return WeatherManifests(
      () => FirebaseFirestore.instance
          .collection('weather_maps')
          .snapshots(includeMetadataChanges: true)
          .map(
            (event) => (
              fromCache: event.metadata.isFromCache,
              documents: {for (final doc in event.docs) doc.id: doc.data()},
            ),
          ),
      emulator: const String.fromEnvironment('BACKEND_EMULATOR') != '',
    );
  }

  final Stream<MapSnapshot> Function() _watch;
  final bool emulator;
  StreamSubscription<MapSnapshot>? _listener;
  Timer? _deadline;
  int _generation = 0;
  Map<String, Map<String, dynamic>> _documents = const {};
  bool get waiting => _deadline != null;
  String? _failure;
  String? get failure => _failure;
  Map<String, dynamic>? operator [](WeatherLayer layer) =>
      _documents[layer.name];

  void start(void Function() changed) {
    if (_listener != null) return;
    final generation = ++_generation;
    void lost() {
      if (generation != _generation) return;
      stop();
      _failure = 'network';
      changed();
    }

    _deadline = Timer(const Duration(seconds: 10), () {
      if (generation != _generation) return;
      _deadline = null;
      _failure = 'timeout';
      changed();
    });
    try {
      _listener = _watch().listen(
        (event) {
          if (generation != _generation) return;
          _documents = event.documents;
          if (!event.fromCache) {
            _deadline?.cancel();
            _deadline = null;
            _failure = null;
          }
          changed();
        },
        onError: (Object _) => lost(),
        onDone: lost,
        cancelOnError: true,
      );
    } catch (_) {
      lost();
    }
  }

  void stop() {
    _generation++;
    _deadline?.cancel();
    _deadline = null;
    unawaited(_listener?.cancel());
    _listener = null;
    _documents = const {};
    _failure = null;
  }
}

/// Immutable object contract in backend/docs/weather-maps.md. The document
/// can never redirect the native transport to an arbitrary URL.
class WeatherPicture {
  const WeatherPicture._(this.time, this.url, this.size, this.digest);
  final DateTime time;
  final Uri url;
  final int size;
  final String digest;
  static const limit = 4 * 1024 * 1024;
  static final _hex = RegExp(r'^[a-f0-9]{64}$');
  static const _bucket =
      'https://storage.googleapis.com/fantasy-snowfall-dev-weather-maps/';
  static const _local = 'http://127.0.0.1:8090/weather-maps/files/';

  static WeatherPicture parse(
    WeatherLayer layer,
    Map<String, dynamic> doc, {
    required bool emulator,
  }) {
    final ext = switch (layer) {
      WeatherLayer.wind => 'grib2',
      WeatherLayer.goes || WeatherLayer.clouds => 'jpg',
      _ => 'png',
    };
    final observed = doc['observed_at'];
    final hash = doc['sha256'];
    final size = doc['bytes'];
    final bounds = doc['bbox'];
    if (doc['version'] != 1 ||
        doc['layer'] != layer.name ||
        doc['encoding'] != layer.encoding ||
        doc['content_type'] != layer.contentType ||
        doc['width'] != layer.width ||
        doc['height'] != layer.height ||
        bounds is! List ||
        !listEquals<Object?>(bounds, layer.bounds) ||
        doc['refresh_s'] != layer.refresh.inSeconds ||
        doc['max_age_s'] != layer.maxAge.inSeconds ||
        observed is! Timestamp ||
        observed.nanoseconds != 0 ||
        size is! int ||
        size <= 0 ||
        size > limit ||
        hash is! String ||
        !_hex.hasMatch(hash)) {
      throw const FormatException('Invalid weather manifest');
    }
    final time = observed.toDate().toUtc();
    final stamp = time
        .toIso8601String()
        .replaceFirst('.000Z', 'Z')
        .replaceAll(RegExp('[-:]'), '')
        .toLowerCase();
    final path = '${layer.name}/$stamp-${hash.substring(0, 8)}.$ext';
    final url = doc['url'];
    if (url != '${emulator ? _local : _bucket}$path') {
      throw const FormatException('Unexpected weather URL');
    }
    return WeatherPicture._(time, Uri.parse(url as String), size, hash);
  }

  static Future<void> verify(Uint8List bytes, String digest) => Isolate.run(() {
    if (sha256.convert(bytes).toString() != digest) {
      throw const FormatException('Weather picture checksum');
    }
  });
}
