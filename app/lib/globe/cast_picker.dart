import 'package:cupertino_ui/cupertino_ui.dart';

import 'bar_sample.dart';
import 'cast.dart';
import 'controller.dart';
import 'controls.dart';

/// The units are those of a physical ruler. These are full-scale readings
/// for the look study only. Game scoring and team totals are independent.
typedef CastExample = ({CastModel model, String caption, double fill});

List<CastExample> gaugeExamples(BarSample? sample) {
  final result = <CastExample>[];
  void read(
    CastModel model,
    String label,
    String city,
    BarMetric metric,
    double capacity,
  ) {
    final row = sample?.reading(city, metric, BarPeriod.week);
    if (row == null) return;
    final temperature = metric == BarMetric.temperature;
    final reading = temperature ? row.actual - row.normal : row.actual;
    final text = temperature
        ? row.signedTemperature
        : row.amount(metric, row.actual);
    result.add((
      model: model,
      caption: '$label · $city $text',
      fill: (reading.abs() / capacity).clamp(0.0, 1.0),
    ));
  }

  read(CastModel.snowGauge, 'Snow', 'Buffalo', BarMetric.snow, 10);
  read(CastModel.rainGauge, 'Rain', 'New Orleans', BarMetric.rain, 5);
  read(CastModel.heatGauge, 'Warm', 'Chicago', BarMetric.temperature, 12);
  read(CastModel.coldGauge, 'Cold', 'Phoenix', BarMetric.temperature, 12);
  // Native uses the fixed Dec 23 KMSY thunderstorm from the weather study.
  result.add((
    model: CastModel.lightning,
    caption: 'Thunder · New Orleans',
    fill: 1.0,
  ));
  return result;
}

class CastPicker extends StatelessWidget {
  const CastPicker(this.globe, {super.key});
  final GlobeController globe;

  Future<void> _choose(BuildContext context) async {
    final samples = gaugeExamples(globe.bars);
    final sample = await showCupertinoModalPopup<CastExample>(
      context: context,
      builder: (context) => CupertinoTheme(
        data: const CupertinoThemeData(brightness: Brightness.dark),
        child: CupertinoActionSheet(
          title: Text('Weather gauges', style: label(17)),
          message: Text(
            'Sample week · Dec 21–27\nTemperature shows the difference from normal.',
            style: label(13, color: secondary, weight: 600),
          ),
          actions: [
            for (final row in samples)
              CupertinoActionSheetAction(
                onPressed: () => Navigator.of(context).pop(row),
                child: Text(row.caption, style: label(16, color: mint)),
              ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Cancel', style: label(16)),
          ),
        ),
      ),
    );
    if (sample != null && context.mounted) {
      globe.previewObject(sample.model, fill: sample.fill);
    }
  }

  @override
  Widget build(BuildContext context) => CupertinoButton(
    onPressed: () => _choose(context),
    padding: EdgeInsets.zero,
    minimumSize: const Size(0, 48),
    child: Row(
      children: [
        const Icon(CupertinoIcons.thermometer, size: 22, color: mint),
        const SizedBox(width: 8),
        Expanded(
          child: Text('Preview a gauge', style: label(15, color: mint)),
        ),
        const Icon(CupertinoIcons.chevron_right, size: 17, color: secondary),
      ],
    ),
  );
}
