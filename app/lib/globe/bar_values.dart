import 'bar_sample.dart';
import 'city.dart';

export 'bar_sample.dart' show BarMetric, BarReading;
export 'city.dart' show DraftRoster, cityId;

/// Measured strengths independent of the scoring totals. Each channel runs
/// from 0 (absent) to 1 (heavy). Mixed precipitation and thunder can coexist.
class BarWeather {
  const BarWeather({this.rain = 0, this.snow = 0, this.thunder = 0});

  final double rain, snow, thunder;

  Map<String, double> toMap() => {
    'rain': rain,
    'snow': snow,
    'thunder': thunder,
  };
}

/// One member of a complete week. A missing reading leaves a marker, while
/// a measured zero has a short solid base. Omit the entire city to remove it.
class CityBarValues {
  CityBarValues({
    required this.id,
    required Map<BarMetric, BarReading?> readings,
    this.ring,
    this.metric,
    this.weather,
  }) : readings = Map.unmodifiable(readings);

  /// The backend city_id. Use cityId(city.name) for the sample league.
  final String id;
  final Map<BarMetric, BarReading?> readings;

  /// Defaults to the sample's team, or none for cities outside that draft.
  final DraftRoster? ring;

  /// Leave unset to follow the metric switch. Set for a mixed lineup.
  final BarMetric? metric;
  final BarWeather? weather;

  Map<String, Object> toMap() => {
    'id': id,
    if (ring != null) 'ring': ring!.name,
    if (metric != null) 'metric': metric!.name,
    if (weather != null) 'weather': weather!.toMap(),
    'readings': {
      for (final type in BarMetric.values)
        type.name: switch (readings[type]) {
          null => null,
          final r => {'actual': r.actual, 'normal': r.normal, 'days': r.days},
        },
    },
  };
}
