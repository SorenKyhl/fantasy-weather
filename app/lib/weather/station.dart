import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'repository.dart';

/// The request is fixed, sorted independently of the draft, team or camera.
/// Only the local lookup uses the city's name.
const stationByCity = {
  'Bangor': 'KBGR',
  'Buffalo': 'KBUF',
  'Cleveland': 'KCLE',
  'Denver': 'KDEN',
  'Sioux Falls': 'KFSD',
  'Los Angeles': 'KLAX',
  'Kansas City': 'KMCI',
  'Orlando': 'KMCO',
  'Miami': 'KMIA',
  'New Orleans': 'KMSY',
  'Chicago': 'KORD',
  'Portland': 'KPDX',
  'Phoenix': 'KPHX',
  'Reno': 'KRNO',
  'San Antonio': 'KSAT',
  'Seattle': 'KSEA',
};

/// Level 0 is absent. 1, 2 and 3 are the observed light, moderate and
/// heavy categories. The signs apply to precipitation, never bolt strength.
typedef StationReport = ({
  int observed,
  int rain,
  int snow,
  bool thunder,
  double from,
  double knots,
});

typedef StationBatch = Map<String, StationReport>;

extension StationPayload on StationReport {
  Map<String, Object> get payload => {
    'observed': observed,
    'rain': rain,
    'snow': snow,
    'thunder': thunder,
    'from': from,
    'knots': knots,
  };
}

/// A single foreground request covers all 16 airports. The renderer can
/// expire each report independently of the next successful fetch.
class StationWeather {
  StationWeather({
    required this.directory,
    this.onFailure,
    this.get = _fetch,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;

  final Directory directory;
  final WeatherFailure? onFailure;
  final GetBytes get;
  final DateTime Function() clock;
  static const cadence = Duration(minutes: 10);
  static const lifetime = Duration(minutes: 90);
  static const _limit = 128 * 1024;
  static final uri = Uri.https('aviationweather.gov', '/api/data/metar', {
    'ids': stationByCity.values.join(','),
    'format': 'json',
  });

  static Future<Uint8List> _fetch(Uri url) =>
      publicWeatherRequest(url, cap: _limit, allowEmpty: true);

  // Whitelist complete present-weather groups. Deliberately reject VC
  // (in the vicinity), RE (recent), BLSN (lofted snow), unknown types,
  // fog and remarks. Mixed showers, freezing rain and +TSRASN are valid.
  static final _group = RegExp(
    r'^([+-]?)(TS|SH|FZ)?((?:RA|DZ|SN|SG|PL|GR|GS|UP){0,3})$',
  );

  static bool _fresh(int observed, int now) =>
      observed <= now + 300 && now - observed < lifetime.inSeconds;

  static StationBatch decode(Uint8List data, DateTime now) {
    if (data.length > _limit) {
      throw const FormatException('Station batch too large');
    }
    if (data.isEmpty) return const {}; // HTTP 204.
    final rows = jsonDecode(utf8.decode(data));
    if (rows is! List || rows.length > 400) {
      throw const FormatException('Invalid METAR batch');
    }
    final reports = <String, StationReport>{};
    final seconds = now.millisecondsSinceEpoch ~/ 1000;
    for (final row in rows) {
      if (row is! Map) continue;
      final id = row['icaoId'];
      final observed = row['obsTime'];
      if (id is! String ||
          !stationByCity.containsValue(id) ||
          observed is! int ||
          !_fresh(observed, seconds) ||
          (reports[id]?.observed ?? 0) > observed) {
        continue;
      }
      var rain = 0, snow = 0;
      var thunder = false;
      final code = row['wxString'];
      if (code is String && code.length <= 128) {
        for (final word in code.split(RegExp(r'\s+'))) {
          if (word == 'RMK') break;
          final match = _group.firstMatch(word);
          if (match == null) continue;
          final severity = switch (match[1]) {
            '-' => 1,
            '+' => 3,
            _ => 2,
          };
          final type = match[3]!;
          if (severity > rain && (type.contains('RA') || type.contains('DZ'))) {
            rain = severity;
          }
          if (severity > snow && (type.contains('SN') || type.contains('SG'))) {
            snow = severity;
          }
          thunder |= match[2] == 'TS';
        }
      }
      final from = row['wdir'], knots = row['wspd'];
      final directed =
          from is num &&
          from >= 1 &&
          from <= 360 &&
          knots is num &&
          knots > 0 &&
          knots <= 250;
      reports[id] = (
        observed: observed,
        rain: rain,
        snow: snow,
        thunder: thunder,
        from: directed ? from.toDouble() : 0.0,
        knots: directed ? knots.toDouble() : 0.0,
      );
    }
    return reports;
  }

  bool _closed = false;
  bool _initialized = false;
  bool _busy = false;
  DateTime? _lastAttempt;
  StationBatch _latest = const {};
  File get _cache => File('${directory.path}/stations.json');
  File get _check => File('${directory.path}/stations.check');

  void close() => _closed = true;

  Future<void> refresh(void Function(StationBatch) publish) async {
    if (_closed || _busy) return;
    _busy = true;
    final now = clock().toUtc();
    void accept(StationBatch batch) {
      if (_closed) return;
      _latest = Map.unmodifiable(batch);
      publish(_latest);
    }

    try {
      if (!_initialized) {
        _initialized = true;
        try {
          await directory.create(recursive: true);
          if (await _check.exists()) {
            _lastAttempt = (await _check.lastModified()).toUtc();
          }
          if (await _cache.exists() && await _cache.length() <= _limit) {
            accept(decode(await _cache.readAsBytes(), now));
          }
        } on FileSystemException {
          // Keep using the in-memory request limit if storage is unavailable.
        } on FormatException {
          if (!_closed) onFailure?.call('stations', 'cache');
          // A corrupt cache cannot create a weather event.
        }
      }
      final seconds = now.millisecondsSinceEpoch ~/ 1000;
      if (_latest.values.any((r) => !_fresh(r.observed, seconds))) {
        accept({
          for (final entry in _latest.entries)
            if (_fresh(entry.value.observed, seconds)) entry.key: entry.value,
        });
      }
      final last = _lastAttempt;
      if (_closed ||
          (last != null &&
              !last.isAfter(now) &&
              now.difference(last) < cadence)) {
        return;
      }
      _lastAttempt = now;
      try {
        await _check.writeAsString('');
        await _check.setLastModified(now);
      } on FileSystemException {
        // The in-memory limit is still active.
      }
      if (_closed) return;
      final bytes = await get(uri);
      if (_closed) return;
      final batch = decode(bytes, clock().toUtc());
      accept(batch);
      try {
        final temp = File('${_cache.path}.part');
        await temp.writeAsBytes(bytes, flush: true);
        await temp.rename(_cache.path);
      } on FileSystemException {
        // A storage failure does not turn a valid fetch into a failure.
      }
    } on Exception catch (error) {
      final reason = weatherFailureReason(error);
      if (!_closed && reason != null) onFailure?.call('stations', reason);
      // Only previously validated, unexpired observations can survive an outage.
    } finally {
      _busy = false;
    }
  }
}
