import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import 'wind.dart';

const recentLightningLabel = 'Recent lightning';

/// Fixed public rasters. No user, league, position or camera state enters a URL.
enum WeatherLayer {
  clouds(
    'Clouds',
    'nowcoast.noaa.gov',
    '/geoserver/observations/satellite/ows',
    'global_longwave_imagery_mosaic',
    Duration(hours: 1),
    Duration(hours: 6),
    '2026-12-27T19:00:00Z',
  ),
  goes(
    'US satellite',
    'nowcoast.noaa.gov',
    '/geoserver/observations/satellite/ows',
    'goes_longwave_imagery',
    Duration(minutes: 10),
    Duration(minutes: 45),
    '2026-12-27T20:03:00Z',
  ),
  radar(
    'US radar',
    'opengeo.ncep.noaa.gov',
    '/geoserver/conus/conus_bref_qcd/ows',
    'conus_bref_qcd',
    Duration(minutes: 5),
    Duration(minutes: 25),
    '2026-12-27T20:09:57Z',
  ),
  lightning(
    recentLightningLabel,
    'nowcoast.noaa.gov',
    '/geoserver/observations/lightning_detection/ows',
    'ldn_lightning_strike_density',
    Duration(minutes: 15),
    Duration(hours: 1),
    '2026-12-27T19:45:00Z',
  ),
  wind(
    'Surface wind',
    'nomads.ncep.noaa.gov',
    '/cgi-bin/filter_gfs_1p00.pl',
    'GFS',
    Duration(hours: 3),
    Duration(hours: 6),
    '2026-12-27T18:00:00Z',
  );

  const WeatherLayer(
    this.label,
    this.host,
    this.path,
    this.layer,
    this.refresh,
    this.maxAge,
    this.sampleTime,
  );

  final String label, host, path, layer, sampleTime;
  final Duration refresh, maxAge;
  static const service = {'service': 'WMS', 'version': '1.3.0'};

  Uri get capabilities =>
      Uri.https(host, path, {...service, 'request': 'GetCapabilities'});

  Uri map(DateTime time) {
    if (this == wind) return Uri.https(host, path, WindGrid.query(time));
    final ir = this == clouds || this == goes;
    return Uri.https(host, path, {
      ...service,
      'request': 'GetMap',
      'CRS': 'CRS:84',
      'STYLES': '',
      'LAYERS': layer,
      'FORMAT': ir ? 'image/jpeg' : 'image/png',
      if (!ir) 'TRANSPARENT': 'TRUE',
      'WIDTH': ir ? '4096' : '2048',
      'HEIGHT': ir ? '2048' : '1024',
      'BBOX': switch (this) {
        goes => '-135,11,-57,50',
        radar => '-130,20,-60,55',
        _ => '-180,-90,180,90',
      },
      'TIME': time.toUtc().toIso8601String().replaceFirst('.000Z', 'Z'),
    });
  }

  DateTime latest(Uint8List bytes) {
    final xml = XmlDocument.parse(utf8.decode(bytes));
    for (final item in xml.findAllElements('Layer')) {
      if (item.getElement('Name')?.innerText.trim() != layer) continue;
      for (final axis in item.findElements('Dimension')) {
        if (axis.getAttribute('name') != 'time') continue;
        final stamp = DateTime.tryParse(axis.getAttribute('default') ?? '');
        if (stamp != null && stamp.isUtc) return stamp;
      }
    }
    throw const FormatException('Missing WMS observation timestamp');
  }

  bool isFresh(DateTime observed, DateTime now) =>
      !observed.isAfter(now.add(const Duration(minutes: 5))) &&
      now.difference(observed) <= maxAge;
}

enum SourceState { sample, saved, current }

class Observation {
  const Observation(this.layer, this.time, this.source);

  factory Observation.sample(WeatherLayer layer) =>
      Observation(layer, DateTime.parse(layer.sampleTime), SourceState.sample);

  final WeatherLayer layer;
  final DateTime time;
  final SourceState source;

  String get utc =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')} UTC';
}
