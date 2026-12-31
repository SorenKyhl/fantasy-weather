import 'package:flutter/widgets.dart';

import '../../model.dart';
import '../design.dart';

/// All / Snow / Rain / Temp: chooses what the globe's bars measure. "All"
/// is no choice: each bar shows the weather of its city's own place.
class MetricSwitch extends StatelessWidget {
  const MetricSwitch({
    super.key,
    required this.metric,
    required this.onChanged,
  });

  /// Null is "All".
  final Metric? metric;
  final ValueChanged<Metric?> onChanged;

  @override
  Widget build(BuildContext context) {
    Color fill(Metric? item) => item == null ? Ink.text : Ink.metric(item);
    final time = Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 180,
    );
    return Semantics(
      container: true,
      label: 'Weather type',
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: const BoxDecoration(
          color: Ink.control,
          borderRadius: Corners.pill,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in <Metric?>[null, ...Metric.shown])
              Semantics(
                button: true,
                selected: item == metric,
                label: item?.label ?? 'All',
                excludeSemantics: true,
                child: Tap(
                  id: 'filter.${item?.name ?? 'all'}',
                  onTap: () => onChanged(item),
                  // The drawn pill is 40 high as on the board. The target
                  // is the full 48 of the switch.
                  child: SizedBox(
                    height: 48,
                    child: Center(
                      widthFactor: 1,
                      child: AnimatedContainer(
                        key: ValueKey('metric-${item?.name ?? 'all'}'),
                        duration: time,
                        curve: Curves.easeOut,
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: item == metric
                              ? fill(item)
                              : fill(item).withValues(alpha: 0),
                          borderRadius: Corners.pill,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (item != null && item == metric) ...[
                              GameIconView(switch (item) {
                                Metric.rain => GameIcon.drop,
                                Metric.snow => GameIcon.snowflake,
                                Metric.temperature => GameIcon.thermometer,
                              }, color: Ink.bar),
                              const SizedBox(width: 6),
                            ],
                            Text(
                              item?.label ?? 'All',
                              style:
                                  (item == metric ? Txt.smallBlack : Txt.small)
                                      .tint(
                                        item == metric ? Ink.bar : Ink.soft,
                                      ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
