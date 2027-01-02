import 'dart:async';

import 'package:flutter/widgets.dart';

import '../globe/cast.dart';
import 'backend/session.dart';
import 'design/design.dart';
import 'model.dart';

/// What the first pages ask of the live globe, beside its cast.
class GlobeStage {
  const GlobeStage({required this.edge, required this.weather});

  /// Puts the globe's upper edge at a share of the screen's height from
  /// the top. More than 1 is out of sight. Null gives the globe back to
  /// the game, in its home place.
  final void Function(double? share) edge;

  /// Shows a weather on the globe's map. Null: the map as it was.
  final void Function(IntroWeather? weather) weather;

  /// The globe's upper edge on the welcome, where the mascot stands, and
  /// out of sight, as shares of the height.
  static const top = 0.285;

  /// The globe's upper edge in its home place, with no shift.
  static const home = 0.418;
  static const away = 1.25;
}

/// The first screen: the mascot on top of the live globe, in one weather
/// after the other, and three ways on.
class WelcomePage extends StatefulWidget {
  const WelcomePage({
    super.key,
    required this.session,
    required this.padding,
    this.globe,
  });

  final Session session;
  final EdgeInsets padding;
  final GlobeStage? globe;

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  /// The weather that plays now. None before the first one, and at rest.
  final _weather = ValueNotifier<IntroWeather?>(null);

  @override
  void dispose() {
    _weather.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session, padding = widget.padding;
    final screen = MediaQuery.sizeOf(context);
    // The mascot's feet are on the globe's upper edge. Its head stays
    // under the phone's own top.
    final feet = GlobeStage.top * screen.height;
    final room = feet - padding.top - Space.s8;
    final size = room < 88 ? 88.0 : (room > 132 ? 132.0 : room);
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          top: feet - size,
          left: 0,
          right: 0,
          child: Center(
            child: WeatherMascot(
              size: size,
              feet: feet / screen.height,
              onWeather: widget.globe?.weather,
              weather: _weather,
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const FlowGround(),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  Space.s24,
                  Space.s24,
                  Space.s24,
                  padding.bottom + Space.s8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const FlowPart(
                      child: Headline([
                        'Draft cities.',
                        'Play the',
                        'weather.',
                      ]),
                    ),
                    const Gap.h(Space.s12),
                    FlowPart(index: 1, child: ScoreLine(weather: _weather)),
                    const Gap.h(Space.s20),
                    FlowAction(
                      child: PillButton(
                        'Start a league',
                        id: 'welcome.start',
                        onTap: () => session.want(Goal.start),
                      ),
                    ),
                    const Gap.h(Space.s10),
                    FlowPart(
                      index: 2,
                      child: PillButton(
                        'I have an invite code',
                        id: 'welcome.join',
                        primary: false,
                        onTap: () => session.want(Goal.join),
                      ),
                    ),
                    FlowPart(
                      index: 3,
                      child: Center(
                        child: TextLink(
                          'Look around first',
                          id: 'welcome.look_around',
                          onTap: session.lookAround,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// How weather makes points: three gauges, each with its rate on one
/// line, and the seven of eight cities that score.
class RulesPage extends StatefulWidget {
  const RulesPage({super.key, required this.session, required this.padding});

  final Session session;
  final EdgeInsets padding;

  /// How high the page's sheet is, and how much of the globe shows over
  /// it as a horizon.
  static double sheet(EdgeInsets padding) =>
      Space.s20 +
      Sizes.tray +
      Space.s10 +
      20 +
      Space.s16 +
      54 +
      padding.bottom +
      Space.s14;
  static double horizon(double height) =>
      height < Sizes.shortScreen ? 0 : Sizes.horizon;

  @override
  State<RulesPage> createState() => _RulesPageState();
}

class _RulesPageState extends State<RulesPage> with TickerProviderStateMixin {
  static const _cities = [
    'Buffalo',
    'Seattle',
    'Phoenix',
    'Denver',
    'Miami',
    'Chicago',
    'Boston',
    'Reno',
  ];

  static const _rules = [
    (Metric.snow, CastModel.snowGauge, '0.2 in', null),
    (Metric.rain, CastModel.rainGauge, '0.1 in', null),
    (Metric.temperature, CastModel.heatGauge, '0.5°F', 'above or below normal'),
  ];

  /// The gauges fill one after the other, this far apart, when the page
  /// is in its place.

  final _plays = [0, 0, 0];
  late final _pops = [
    for (var i = 0; i < 3; i++)
      AnimationController(vsync: this, duration: Motion.grow),
  ];
  final _waits = <Timer>[];
  FlowScope? _flow;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final flow = FlowScope.of(context);
    if (!identical(flow?.presence, _flow?.presence)) {
      _flow?.presence.removeListener(_sync);
      flow?.presence.addListener(_sync);
    }
    _flow = flow;
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  void _sync() {
    final flow = _flow;
    final here = flow == null || flow.live && flow.presence.value > 0.995;
    if (!mounted || here == _started) return;
    _started = here;
    for (final wait in _waits) {
      wait.cancel();
    }
    _waits.clear();
    if (!here || CastScope.of(context) == null) return;
    for (var i = 0; i < 3; i++) {
      _waits.add(
        Timer(Motion.fillFirst + Motion.fillApart * i, () => _fill(i)),
      );
    }
  }

  void _fill(int i) {
    if (mounted) setState(() => _plays[i]++);
  }

  @override
  void dispose() {
    _flow?.presence.removeListener(_sync);
    for (final wait in _waits) {
      wait.cancel();
    }
    for (final pop in _pops) {
      pop.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session, padding = widget.padding;
    return Padding(
      padding: EdgeInsets.only(top: padding.top),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StepHeader(onBack: session.back, step: 1),
          const Padding(
            padding: EdgeInsets.fromLTRB(
              Space.screen,
              Space.s12,
              Space.screen,
              0,
            ),
            child: FlowPart(child: Headline(['Weather', 'makes points.'])),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.screen,
                vertical: Space.s8,
              ),
              child: LayoutBuilder(
                builder: (context, box) {
                  // Three lines share the room. A gauge is never higher
                  // than its line, and a line that is too high for a
                  // short screen is drawn smaller: never cut.
                  final line = box.maxHeight / 3;
                  final gauge = line.clamp(Sizes.gaugeSmall, Sizes.gauge);
                  return Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (final (i, (metric, model, amount, note))
                          in _rules.indexed)
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: SizedBox(
                              width: box.maxWidth,
                              child: FlowPart(
                                index: i + 1,
                                child: RuleLine(
                                  metric: metric,
                                  model: model,
                                  amount: amount,
                                  note: note,
                                  size: gauge,
                                  play: _plays[i],
                                  pop: _pops[i],
                                  onHit: () => _pops[i].forward(from: 0),
                                  onTap: () => _fill(i),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
          // The globe's upper edge shows here, over the sheet.
          SizedBox(
            height: RulesPage.horizon(MediaQuery.sizeOf(context).height),
          ),
          const FlowGround(),
          Padding(
            padding: EdgeInsets.fromLTRB(
              Space.screen,
              Space.s20,
              Space.screen,
              padding.bottom + Space.s14,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const FlowPart(index: 4, child: CityTray(_cities)),
                const Gap.h(Space.s10),
                FlowPart(
                  index: 4,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '7 of your 8 cities',
                          style: Txt.body.tint(Ink.text),
                        ),
                        const TextSpan(text: ' score each week.'),
                      ],
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    style: Txt.body.tint(Ink.soft),
                  ),
                ),
                const Gap.h(Space.s16),
                FlowAction(
                  child: PillButton(
                    'Continue',
                    id: 'rules.continue',
                    onTap: session.next,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
