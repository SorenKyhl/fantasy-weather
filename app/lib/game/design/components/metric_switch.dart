import 'package:flutter/widgets.dart';

import '../../model.dart';
import '../design.dart';

/// Rain / Snow / Temp: chooses what the globe's bars measure.
class MetricSwitch extends StatelessWidget {
  const MetricSwitch({
    super.key,
    required this.metric,
    required this.onChanged,
  });

  final Metric metric;
  final ValueChanged<Metric> onChanged;

  @override
  Widget build(BuildContext context) {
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
            for (final item in Metric.values)
              Semantics(
                button: true,
                selected: item == metric,
                label: item.label,
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(item),
                  // The drawn Corners.pill is 40 high as on the board. The target
                  // is the full 48 of the switch.
                  child: SizedBox(
                    height: 48,
                    child: Center(
                      widthFactor: 1,
                      child: AnimatedContainer(
                        key: ValueKey('metric-${item.name}'),
                        duration: time,
                        curve: Curves.easeOut,
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: item == metric
                              ? Ink.metric(item)
                              : Ink.metric(item).withValues(alpha: 0),
                          borderRadius: Corners.pill,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (item == metric) ...[
                              GameIconView(switch (item) {
                                Metric.rain => GameIcon.drop,
                                Metric.snow => GameIcon.snowflake,
                                Metric.temperature => GameIcon.thermometer,
                              }, color: Ink.bar),
                              const SizedBox(width: 6),
                            ],
                            Text(
                              item.label,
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
