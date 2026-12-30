import 'package:flutter/widgets.dart';

import '../../model.dart';
import '../design.dart';

/// Solid = this week, outline = normal. The solid key has the metric's
/// colour, or white for all of them. [across] puts the two on one line.
class BarLegend extends StatelessWidget {
  const BarLegend(this.metric, {super.key, this.across = false});

  final Metric? metric;
  final bool across;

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
    final metric = this.metric;
    return Flex(
      direction: across ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: across
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        row(
          BoxDecoration(
            color: metric == null ? Ink.text : Ink.metric(metric),
            borderRadius: corner,
          ),
          'This week',
        ),
        SizedBox(width: across ? 14 : 0, height: across ? 0 : 6),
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
