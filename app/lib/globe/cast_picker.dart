import 'package:cupertino_ui/cupertino_ui.dart';

import 'bar_sample.dart';
import 'cast.dart';
import 'city.dart';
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

enum CastShelf {
  gauges('Preview a gauge', 'Weather gauges', CupertinoIcons.thermometer),
  avatars('Preview an avatar', 'Avatars', CupertinoIcons.person_2),
  cities('Preview a city', 'City objects', CupertinoIcons.building_2_fill),
  pieces('Preview a reward or prop', 'Rewards and props', CupertinoIcons.gift);

  const CastShelf(this.button, this.title, this.icon);
  final String button, title;
  final IconData icon;

  List<CastExample> examples(BarSample? week) => switch (this) {
    gauges => gaugeExamples(week),
    avatars => _entries(const {
      CastModel.bearAvatar: 'Polar bear',
      CastModel.boltAvatar: 'Storm cloud',
      CastModel.cactusAvatar: 'Cactus',
      CastModel.dropAvatar: 'Raindrop',
      CastModel.penguinAvatar: 'Penguin',
      CastModel.snowmanAvatar: 'Snowman',
      CastModel.sunAvatar: 'Sun',
      CastModel.yetiAvatar: 'Yeti',
    }),
    pieces => _entries(const {
      CastModel.weekTrophy: 'Weekly trophy',
      CastModel.seasonTrophy: 'Season trophy',
      CastModel.snowBadge: 'Snow badge',
      CastModel.upsetBadge: 'Upset badge',
      CastModel.lineupBadge: 'Lineup badge',
      CastModel.inviteTicket: 'Invite ticket',
      CastModel.stamp: 'Stamp',
      CastModel.crown: 'Crown',
      CastModel.snowPuff: 'Snow puff',
      CastModel.snowDump: 'Snow dump',
      CastModel.rainBurst: 'Rain burst',
      CastModel.heatShimmer: 'Heat shimmer',
      CastModel.coldSnap: 'Cold snap',
      CastModel.titleGauge: 'Fantasy Snowfall title',
    }),
    cities => _entries({
      for (final city in globeCities) ?CastModel.forCity(city.id): city.name,
    }),
  };

  static List<CastExample> _entries(Map<CastModel, String> entries) => [
    for (final entry in entries.entries)
      (model: entry.key, caption: entry.value, fill: 1.0),
  ];
}

class CastPicker extends StatelessWidget {
  const CastPicker(this.globe, this.shelf, {super.key});
  final GlobeController globe;
  final CastShelf shelf;

  Future<void> _choose(BuildContext context) async {
    final samples = shelf.examples(globe.bars);
    final sample = await showCupertinoModalPopup<CastExample>(
      context: context,
      builder: (context) => CupertinoTheme(
        data: const CupertinoThemeData(brightness: Brightness.dark),
        child: CupertinoActionSheet(
          title: Text(shelf.title, style: label(17)),
          message: shelf == CastShelf.gauges
              ? Text(
                  'Sample week · Dec 21–27\nTemperature shows the difference from normal.',
                  style: label(13, color: secondary, weight: 600),
                )
              : null,
          actions: [
            for (final row in samples)
              CupertinoActionSheetAction(
                onPressed: () => Navigator.of(context).pop(row),
                child: shelf == CastShelf.gauges
                    ? Text(row.caption, style: label(16, color: mint))
                    : Row(
                        children: [
                          const SizedBox(width: 13),
                          SizedBox.square(
                            dimension: 34,
                            child: Image.asset(
                              row.model.art(points: 34),
                              cacheWidth: 102,
                              excludeFromSemantics: true,
                              errorBuilder: (_, _, _) =>
                                  Icon(shelf.icon, size: 22, color: secondary),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              row.caption,
                              textAlign: TextAlign.start,
                              style: label(16, color: mint),
                            ),
                          ),
                        ],
                      ),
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
        Icon(shelf.icon, size: 22, color: mint),
        const SizedBox(width: 8),
        Expanded(
          child: Text(shelf.button, style: label(15, color: mint)),
        ),
        const Icon(CupertinoIcons.chevron_right, size: 17, color: secondary),
      ],
    ),
  );
}

/// This shelf uses the private preview slot, never a team's score.
class GaugePlayPicker extends StatelessWidget {
  const GaugePlayPicker(this.globe, {super.key});
  final GlobeController globe;

  static const _moves = <CastInteraction, String>{
    CastInteraction.welcome: 'Carry and plant',
    CastInteraction.lean: 'Lean on the cap',
    CastInteraction.measure: 'Measure the snow',
    CastInteraction.hug: 'Hug a full gauge',
    CastInteraction.snow: 'Shake off snow',
    CastInteraction.bump: 'Score bump',
    CastInteraction.spin: 'Baton spin',
    CastInteraction.peek: 'Peek out',
    CastInteraction.slip: 'Slip and catch',
    CastInteraction.nudge: 'Yeti checks the gauge',
  };

  Future<void> _choose(BuildContext context) async {
    final snow = gaugeExamples(globe.bars)
        .where((row) => row.model == CastModel.snowGauge)
        .firstOrNull;
    final selected = await showCupertinoModalPopup<int>(
      context: context,
      builder: (context) => CupertinoTheme(
        data: const CupertinoThemeData(brightness: Brightness.dark),
        child: CupertinoActionSheet(
          title: Text('Snow gauge', style: label(17)),
          message: snow == null
              ? null
              : Text(
                  snow.caption,
                  style: label(13, color: secondary, weight: 600),
                ),
          actions: [
            CupertinoActionSheetAction(
              onPressed: () => Navigator.of(context).pop(-1),
              child: Text(
                'Play mascot sequence',
                style: label(16, color: mint),
              ),
            ),
            for (final entry in _moves.entries)
              CupertinoActionSheetAction(
                onPressed: () => Navigator.of(context).pop(entry.key.index),
                child: Text(entry.value, style: label(16)),
              ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Cancel', style: label(16)),
          ),
        ),
      ),
    );
    if (selected == null || !context.mounted) return;
    globe.previewGauge(
      action: selected < 0 ? null : CastInteraction.values[selected],
      fill: snow?.fill ?? .62,
    );
  }

  @override
  Widget build(BuildContext context) => CupertinoButton(
    onPressed: () => _choose(context),
    padding: EdgeInsets.zero,
    minimumSize: const Size(0, 48),
    child: Row(
      children: [
        const Icon(CupertinoIcons.snow, size: 22, color: mint),
        const SizedBox(width: 8),
        Expanded(
          child: Text('Snow gauge moves', style: label(15, color: mint)),
        ),
        const Icon(CupertinoIcons.chevron_right, size: 17, color: secondary),
      ],
    ),
  );
}
