import 'package:flutter/widgets.dart';

import '../../model.dart';
import '../design.dart';

/// Solid = this week, outline = normal, in the metric's colour.
class BarLegend extends StatelessWidget {
  const BarLegend(this.metric, {super.key});

  final Metric metric;

  @override
  Widget build(BuildContext context) {
    const corner = Corners.r3;
    Widget row(Decoration key, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(dimension: 10, child: DecoratedBox(decoration: key)),
        const SizedBox(width: 7),
        Text(text, style: Txt.captionBold),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        row(
          BoxDecoration(color: Ink.metric(metric), borderRadius: corner),
          'This week',
        ),
        const SizedBox(height: 6),
        row(
          BoxDecoration(
            border: Border.all(color: Ink.text, width: 2),
            borderRadius: corner,
          ),
          'Normal',
        ),
      ],
    );
  }
}
