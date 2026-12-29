import 'dart:convert';

import 'package:flutter/services.dart';

enum BarMetric {
  rain('Rain', Color(0xff5b9dff)),
  snow('Snow', Color(0xff7fe3f5)),
  temperature('Temp', Color(0xffff8e6b));

  const BarMetric(this.label, this.color);
  final String label;
  final Color color;
}

enum BarPeriod {
  week('This week'),
  season('Season');

  const BarPeriod(this.label);
  final String label;
}

class BarReading {
  const BarReading(this.actual, this.normal, this.days);

  /// A scorer can have days but no calibrated comparison for the metric.
  static BarReading? report(double? actual, double? normal, int days) =>
      actual == null || normal == null || days == 0
      ? null
      : BarReading(actual, normal, days);

  final double actual;
  final double normal;
  final int days;

  String amount(BarMetric metric, double n) => switch (metric) {
    BarMetric.rain => '${n.toStringAsFixed(2)} in',
    BarMetric.snow => '${n.toStringAsFixed(1)} in',
    BarMetric.temperature => '${n.toStringAsFixed(1)}°F',
  };

  String get signedTemperature {
    final departure = actual - normal;
    if (departure.abs() < .05) return '0.0°F';
    final sign = departure < 0 ? '−' : '+';
    return '$sign${departure.abs().toStringAsFixed(1)}°F';
  }
}

/// The sample is packaged at build time. It never falls back to live radar,
/// which is a different observation and cannot establish a league score.
class BarSample {
  const BarSample(
    this.cities,
    this.week,
    this.weekStart,
    this.seasonStart,
    this.asOf,
  );

  factory BarSample.decode(String source) {
    final data = jsonDecode(source) as Map<String, dynamic>;
    return BarSample(
      data['cities'] as Map<String, dynamic>,
      data['week'] as int,
      DateTime.parse(data['weekStart']),
      DateTime.parse(data['seasonStart']),
      DateTime.parse(data['asOf']),
    );
  }

  static Future<BarSample> load() async => BarSample.decode(
    await rootBundle.loadString('assets/draft/city-bars.json'),
  );

  final Map<String, dynamic> cities;
  final int week;
  final DateTime weekStart, seasonStart, asOf;

  BarReading? reading(String city, BarMetric metric, BarPeriod period) {
    final row = cities[city]?[metric.name]?[period.name];
    if (row == null) return null;
    return BarReading(
      (row['actual'] as num).toDouble(),
      (row['normal'] as num).toDouble(),
      row['days'] as int,
    );
  }

  String dateRange(BarPeriod period) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final start = period == BarPeriod.week ? weekStart : seasonStart;
    final endMonth = start.month == asOf.month
        ? ''
        : '${months[asOf.month - 1]} ';
    return '${months[start.month - 1]} ${start.day}–$endMonth${asOf.day}';
  }
}
