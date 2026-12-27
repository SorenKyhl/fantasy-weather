import 'dart:io';
import 'dart:typed_data';

import 'package:fantasy_weather/weather/repository.dart';
import 'package:fantasy_weather/weather/source.dart';
import 'package:fantasy_weather/weather/wind.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sample = File('assets/weather/wind.grib2').readAsBytesSync();
  final time = DateTime.utc(2026, 12, 27, 18);
  const wind = WeatherLayer.wind;

  test('the 3-hour selection crosses month and UTC day boundaries', () {
    final valid = WindGrid.validAt(DateTime.parse('2027-01-01T04:59:59Z'));
    expect(valid, DateTime.utc(2027, 1, 1, 3));
    final url = wind.map(valid);
    expect(url.host, 'nomads.ncep.noaa.gov');
    expect(url.scheme, 'https');
    expect(url.queryParameters, {
      'dir': '/gfs.20261231/18/atmos',
      'file': 'gfs.t18z.pgrb2.1p00.f009',
      'var_UGRD': 'on',
      'var_VGRD': 'on',
      'lev_10_m_above_ground': 'on',
    });
  });

  test('GFS U/V values match independent second-difference integration', () {
    final field = WindGrid.decode(sample, time);
    expect(field.length, 360 * 181 * 4);
    final vectors = Int16List.view(field.buffer);
    List<int> windAt(int lat, int lon) {
      final offset = 2 * ((90 - lat) * 360 + (lon % 360));
      return vectors.sublist(offset, offset + 2);
    }

    expect(windAt(90, 0), [-2232, -52]);
    expect(windAt(90, 90), [-54, 2234]);
    expect(windAt(43, -79), [-407, -341]);
    expect(windAt(0, 0), [425, 1225]);
    expect(windAt(-50, 55), [3113, 703]);
    expect(windAt(-90, 359), [394, -1360]);
  });

  test(
    'reject wrong run, grid, parameter, packing, lengths and missing bytes',
    () {
      expect(
        () => WindGrid.decode(sample, time.add(const Duration(hours: 3))),
        throwsFormatException,
      );
      for (final cut in [0, 19, 80, 10000, sample.length - 1]) {
        expect(
          () => WindGrid.decode(Uint8List.sublistView(sample, 0, cut), time),
          throwsFormatException,
        );
      }
      for (final location in [
        0,
        7,
        15,
        16,
        37 + 30,
        109 + 10,
        143 + 9,
        143 + 31,
        143 + 46,
        143 + 47,
      ]) {
        final invalid = Uint8List.fromList(sample)..[location] = 0xff;
        expect(() => WindGrid.decode(invalid, time), throwsFormatException);
      }
    },
  );

  test('only one GFS download per 3 hours, with no WMS request', () async {
    final dir = await Directory.systemTemp.createTemp('wind-test-');
    addTearDown(() => dir.delete(recursive: true));
    final downloaded = <Uri>[];
    final seen = <Observation>[];
    final uploaded = <DateTime>[];
    var now = time.add(const Duration(minutes: 10));
    final repo = WeatherRepository(
      directory: dir,
      clock: () => now,
      get: (uri) async {
        downloaded.add(uri);
        return sample;
      },
      upload: (layer, bytes, valid) async {
        WindGrid.decode(bytes, valid);
        uploaded.add(valid);
      },
    );
    await repo.refresh(wind, seen.add);
    expect(seen.last.source, SourceState.current);
    expect(uploaded, [time]);
    now = now.add(const Duration(hours: 2));
    await repo.refresh(wind, seen.add);
    expect(downloaded, [wind.map(time)]);
    now = now.add(const Duration(hours: 1));
    await repo.refresh(wind, seen.add);
    expect(downloaded, [
      wind.map(time),
      wind.map(time.add(const Duration(hours: 3))),
    ]);
    expect(uploaded, [
      time,
    ]); // Previous sample rejected for the new valid time.
    expect(seen.last.source, SourceState.saved);
    repo.close();
  });
}
