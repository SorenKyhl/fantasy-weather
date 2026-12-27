import 'package:cupertino_ui/cupertino_ui.dart';

import 'bar_sample.dart';
import 'controller.dart';
import 'controls.dart';

/// Only drawn when the layer is enabled. Keep both switches in thumb reach
/// and the top half of the screen clear for the tips of distant columns.
class BarControls extends StatelessWidget {
  const BarControls(this.globe, {super.key});

  final GlobeController globe;

  @override
  Widget build(BuildContext context) {
    final data = globe.bars;
    if (data == null) return const SizedBox.shrink();
    final metric = globe.metric;
    final period = globe.period;
    final date = data.dateRange(period);
    final labelLeft = period == BarPeriod.week
        ? 'Week ${data.week}  ·  $date'
        : 'Season  ·  $date';
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 432),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Legend(globe, labelLeft),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, box) {
              final icons =
                  box.maxWidth >= 340 &&
                  MediaQuery.textScalerOf(context).scale(13) <= 16;
              return Row(
                children: [
                  Expanded(
                    flex: 62,
                    child: _Picker<BarMetric>(
                      values: BarMetric.values,
                      current: metric,
                      title: 'Weather metric',
                      text: (m) => m.label,
                      tint: metric.color,
                      icon: !icons
                          ? null
                          : (m) => switch (m) {
                              BarMetric.rain => CupertinoIcons.drop_fill,
                              BarMetric.snow => CupertinoIcons.snow,
                              BarMetric.temperature =>
                                CupertinoIcons.thermometer,
                            },
                      onChanged: (item) => globe.setBars(metric: item),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    flex: 38,
                    child: _Picker<BarPeriod>(
                      values: BarPeriod.values,
                      current: period,
                      title: 'Scoring period',
                      text: (p) => p == BarPeriod.week ? 'Week' : 'Season',
                      onChanged: (item) => globe.setBars(period: item),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _Picker<T extends Object> extends StatelessWidget {
  const _Picker({
    required this.current,
    required this.values,
    required this.title,
    required this.text,
    required this.onChanged,
    this.icon,
    this.tint,
  });

  final T current;
  final List<T> values;
  final String title;
  final String Function(T) text;
  final IconData Function(T)? icon;
  final Color? tint;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: title,
      child: CupertinoSlidingSegmentedControl<T>(
        padding: const EdgeInsets.all(3),
        backgroundColor: const Color(0xf2141c2c),
        thumbColor: tint ?? const Color(0xff35435b),
        groupValue: current,
        onValueChanged: (value) {
          if (value != null) onChanged(value);
        },
        children: {for (final item in values) item: _item(item)},
      ),
    );
  }

  Widget _item(T item) {
    final color = current == item
        ? (tint != null ? const Color(0xff061427) : white)
        : secondary;
    return SizedBox(
      height: 40,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon!(item), size: 15, color: color),
                const SizedBox(width: 4),
              ],
              Text(text(item), style: label(14, color: color, weight: 850)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.globe, this.date);

  final GlobeController globe;
  final String date;

  @override
  Widget build(BuildContext context) {
    final metric = globe.metric;
    final reading = globe.reading;
    final selected = globe.city != null;
    final days = globe.period == BarPeriod.week ? 7 : globe.bars!.week * 7;
    final left = reading == null ? date : '${reading.days} of $days days';
    final temperature = metric == BarMetric.temperature;
    final keyColor = selected ? mint : metric.color;
    final value = reading == null
        ? (temperature ? 'Departure' : 'Actual')
        : (temperature
              ? reading.signedTemperature
              : reading.amount(metric, reading.actual));
    final normal = reading == null
        ? 'Normal'
        : '${reading.amount(metric, reading.normal)} normal';
    return Semantics(
      liveRegion: true,
      child: DefaultTextStyle(
        style: label(13, weight: 650, color: secondary, number: true).copyWith(
          shadows: const [Shadow(blurRadius: 5, color: Color(0xff000000))],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Row(
            children: [
              Expanded(
                flex: selected ? 29 : 46,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(left, maxLines: 1),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                flex: selected ? 71 : 54,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: selected && reading == null
                      ? const Text('No comparison available')
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 11,
                              decoration: BoxDecoration(
                                color: keyColor,
                                borderRadius: BorderRadius.circular(1.7),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              value,
                              style: TextStyle(color: selected ? mint : white),
                            ),
                            if (temperature && reading != null)
                              Text(' (${reading.actual.toStringAsFixed(1)}°)'),
                            const SizedBox(width: 14),
                            Container(width: 11, height: 2, color: white),
                            const SizedBox(width: 6),
                            Text(normal, style: const TextStyle(color: white)),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
