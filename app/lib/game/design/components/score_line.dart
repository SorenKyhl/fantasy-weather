import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../model.dart';
import '../design.dart';

/// "Real snow, rain and temperature score points." The word of the
/// weather that the mascot plays takes that weather's colour.
class ScoreLine extends StatelessWidget {
  const ScoreLine({super.key, required this.weather});

  final ValueListenable<IntroWeather?> weather;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Real snow, rain and temperature score points.',
    excludeSemantics: true,
    child: ValueListenableBuilder(
      valueListenable: weather,
      builder: (context, now, _) => Text.rich(
        TextSpan(
          children: [
            const TextSpan(text: 'Real '),
            _word('snow', Metric.snow, now),
            const TextSpan(text: ', '),
            _word('rain', Metric.rain, now),
            const TextSpan(text: ' and '),
            _word('temperature', Metric.temperature, now),
            const TextSpan(text: ' score points.'),
          ],
        ),
        style: Txt.body.tint(Ink.soft),
      ),
    ),
  );

  static InlineSpan _word(String word, Metric metric, IntroWeather? now) =>
      WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: AnimatedDefaultTextStyle(
          duration: Motion.grow,
          style: Txt.body.tint(
            now?.metric == metric ? Ink.metric(metric) : Ink.soft,
          ),
          child: Text(word),
        ),
      );
}
