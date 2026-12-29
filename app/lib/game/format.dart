import 'model.dart';

/// One sentence for a place, shown on a tap of its tag.
String explain(League league, Slot slot) {
  String each(Metric metric, String unit) {
    final per = league.perPoint[metric];
    if (per == null) return '';
    var amount = per.toStringAsFixed(2);
    while (amount.endsWith('0')) {
      amount = amount.substring(0, amount.length - 1);
    }
    if (amount.endsWith('.')) amount = amount.substring(0, amount.length - 1);
    return '1 point for each $amount$unit';
  }

  return switch (slot) {
    Slot.rain => 'Rain: ${each(Metric.rain, ' in')}.',
    Slot.snow => 'Snow: ${each(Metric.snow, ' in')}.',
    Slot.temperature =>
      'Temp: ${each(Metric.temperature, '°F')} from normal, warm or cold.',
    Slot.flex => 'Any weather: this place takes the city’s best weather type.',
    Slot.bench => 'Sits out: this city scores no points.',
  };
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "Mon 12 PM".
String deadlineLabel(DateTime at) {
  final hour = at.hour % 12 == 0 ? 12 : at.hour % 12;
  final minutes = at.minute == 0
      ? ''
      : ':${at.minute.toString().padLeft(2, '0')}';
  return '${_weekdays[at.weekday - 1]} $hour$minutes ${at.hour < 12 ? 'AM' : 'PM'}';
}

String ordinal(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

String points(double? value) => value == null ? '—' : value.toStringAsFixed(1);

/// "2.67 in", "7.3 in", "36.7°F".
String amount(Metric metric, double? value) => value == null
    ? '—'
    : switch (metric) {
        Metric.rain => '${value.toStringAsFixed(2)} in',
        Metric.snow => '${value.toStringAsFixed(1)} in',
        Metric.temperature => '${value.toStringAsFixed(1)}°F',
      };
