import 'package:cupertino_ui/cupertino_ui.dart';

import '../weather/source.dart';
import 'cast.dart';
import 'cast_picker.dart';
import 'city.dart';
import 'controller.dart';
import 'controls.dart';
import 'effect.dart';

enum Section {
  weather('Weather', [
    Effect.clouds,
    Effect.cityWeather,
    Effect.radar,
    Effect.lightning,
    Effect.goes,
    Effect.wind,
    Effect.shadows,
    Effect.parallax,
    Effect.crests,
    Effect.fineClouds,
    Effect.drift,
  ]),
  earth('Earth', [
    Effect.cityBars,
    Effect.cities,
    Effect.night,
    Effect.terrain,
    Effect.detail,
    Effect.network,
    Effect.water,
    Effect.fresnel,
    Effect.atmosphere,
    Effect.rayleigh,
    Effect.mie,
    Effect.aerial,
    Effect.limb,
    Effect.twilight,
    Effect.sunset,
  ]),
  camera('Camera', [
    Effect.tone,
    Effect.bloom,
    Effect.stars,
    Effect.vignette,
    Effect.tilt,
    Effect.rotation,
    Effect.inertia,
    Effect.elastic,
    Effect.flight,
    Effect.haptics,
  ]);

  const Section(this.label, this.effects);
  final String label;
  final List<Effect> effects;
}

class ControlSheet extends StatefulWidget {
  const ControlSheet({super.key, required this.globe, required this.wide});

  final GlobeController globe;
  final bool wide;

  @override
  State<ControlSheet> createState() => _ControlSheetState();
}

class _ControlSheetState extends State<ControlSheet> {
  Section section = Section.weather;
  ControlPanel panel = ControlPanel.layers;
  double distance = 0;

  @override
  Widget build(BuildContext context) {
    final globe = widget.globe;
    if (globe.panel != ControlPanel.hidden) panel = globe.panel;
    final cities = panel == ControlPanel.cities;
    const corner = Radius.circular(30);
    final radius = widget.wide
        ? const BorderRadius.horizontal(left: corner)
        : const BorderRadius.vertical(top: corner);
    return ExcludeSemantics(
      excluding: globe.panel == ControlPanel.hidden,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: navy,
          borderRadius: radius,
          border: Border.all(color: border, width: 0.5),
        ),
        child: SafeArea(
          top: widget.wide,
          left: false,
          child: Column(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragStart: (_) => distance = 0,
                onVerticalDragUpdate: (d) => distance += d.delta.dy,
                onVerticalDragEnd: (d) {
                  if (distance > 34 || d.velocity.pixelsPerSecond.dy > 300) {
                    globe.closePanel();
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(21, 9, 10, 5),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          cities ? 'Drafted cities' : 'Layers',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: label(21, weight: 900),
                        ),
                      ),
                      if (!cities)
                        RoundButton(
                          'Hide controls until next tap',
                          CupertinoIcons.eye_slash,
                          globe.hideControls,
                          filled: false,
                          size: 20,
                        ),
                      RoundButton(
                        'Close',
                        CupertinoIcons.xmark,
                        globe.closePanel,
                        filled: false,
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
              if (!cities)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: SizedBox(
                    width: double.infinity,
                    child: CupertinoSlidingSegmentedControl<Section>(
                      groupValue: section,
                      backgroundColor: const Color(0xff0e1420),
                      thumbColor: raised,
                      children: {
                        for (final tab in Section.values)
                          tab: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            child: Text(
                              tab.label,
                              style: label(
                                14,
                                color: section == tab ? white : secondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      },
                      onValueChanged: (value) {
                        if (value != null) setState(() => section = value);
                      },
                    ),
                  ),
                ),
              Expanded(
                child: cities
                    ? _Cities(globe)
                    : LayoutBuilder(
                        builder: (context, box) {
                          // Leave two lines for the lightning explanation.
                          // Shorter screens and larger fonts can scroll.
                          final replay =
                              globe.ready &&
                              globe.showingBars &&
                              globe.mode.isEmpty;
                          final inset = section == Section.weather
                              ? 58 + (replay ? 94 : 0)
                              : 9;
                          final row =
                              ((box.maxHeight - inset) /
                                      (WeatherLayer.values.length + 1))
                                  .clamp(48.0, 62.0);
                          return _Effects(section, globe, row);
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Cities extends StatelessWidget {
  const _Cities(this.globe);
  final GlobeController globe;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
    children: [
      for (final (i, city) in sampleDraft.indexed) ...[
        if (i == 0 || sampleDraft[i - 1].roster != city.roster)
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 3),
            child: Text(
              city.roster == DraftRoster.mine ? 'Your cities' : 'Opponent',
              style: label(
                13,
                color: city.roster == DraftRoster.mine ? mint : white,
              ),
            ),
          ),
        CupertinoButton(
          onPressed: () => globe.focus(i),
          padding: EdgeInsets.zero,
          minimumSize: const Size(0, 53),
          child: Row(
            children: [
              Icon(
                i == globe.selected
                    ? CupertinoIcons.checkmark_circle_fill
                    : CupertinoIcons.map_pin,
                size: 20,
                color: city.roster == DraftRoster.mine ? teal : white,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  '${city.name}, ${city.state}',
                  style: label(16, number: true),
                ),
              ),
              const Icon(
                CupertinoIcons.arrow_up_right,
                color: secondary,
                size: 17,
              ),
            ],
          ),
        ),
      ],
    ],
  );
}

class _Effects extends StatelessWidget {
  const _Effects(this.section, this.globe, this.feedHeight);

  final double feedHeight;
  final Section section;
  final GlobeController globe;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return ListView(
      key: ValueKey(section),
      padding: const EdgeInsets.fromLTRB(21, 9, 19, 18),
      children: [
        if (section == Section.earth)
          Row(
            children: [
              for (final (target, icon) in [
                ('Day', CupertinoIcons.sun_max),
                ('Dusk', CupertinoIcons.sunset),
                ('Night', CupertinoIcons.moon_stars),
              ])
                Expanded(
                  child: CupertinoButton(
                    onPressed: () => globe.light(target.toLowerCase()),
                    padding: EdgeInsets.zero,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, size: 17, color: mint),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            target,
                            style: label(14, color: mint),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        if (section == Section.camera) ...[
          if (globe.ready && globe.mode.isEmpty)
            CupertinoButton(
              onPressed: () => globe.setCastPreview(!globe.castPreview),
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 48),
              child: Row(
                children: [
                  Icon(
                    globe.castPreview
                        ? CupertinoIcons.stop_circle
                        : CupertinoIcons.play_circle,
                    size: 22,
                    color: mint,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(switch (globe.previewModel) {
                      CastModel.mascot => 'Stop mascot reel',
                      null => reduced ? 'Show mascot' : 'Play mascot reel',
                      _ => 'Hide model',
                    }, style: label(15, color: mint)),
                  ),
                ],
              ),
            ),
          if (globe.ready && globe.mode.isEmpty) ...[
            GaugePlayPicker(globe),
            for (final shelf in CastShelf.values) CastPicker(globe, shelf),
          ],
          const SizedBox(height: 5),
          Text('Rendering quality', style: label(15)),
          const SizedBox(height: 10),
          GlobePicker<RenderQuality>(
            title: 'Rendering quality',
            values: RenderQuality.values,
            current: globe.quality,
            text: (quality) => quality.label,
            onChanged: globe.setQuality,
          ),
          const SizedBox(height: 8),
          Text(
            switch (globe.quality) {
              RenderQuality.automatic => 'As the phone warms up, the sky softens first, then distant ground. Zoom in for full terrain detail.',
              RenderQuality.full =>
                'Draws the entire globe at full resolution.',
              RenderQuality.efficient => 'Draws the sky and distant terrain at up to 2×. City bars and close terrain stay sharp.',
            },
            style: label(
              13,
              color: secondary,
              number: true,
              weight: 500,
            ).copyWith(height: 1.4),
          ),
          const SizedBox(height: 7),
        ],
        if (section == Section.camera)
          for (final manual in [if (!reduced) false, true])
            CupertinoButton(
              onPressed: () => measureFrames(context, globe, manual),
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 48),
              child: Row(
                children: [
                  Icon(
                    manual
                        ? CupertinoIcons.hand_draw
                        : CupertinoIcons.speedometer,
                    size: 20,
                    color: mint,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      manual ? 'Measure my gestures' : 'Measure frame times',
                      style: label(15, color: mint),
                    ),
                  ),
                ],
              ),
            ),
        for (final effect in section.effects) ...[
          _Switch(effect, globe, feedHeight, reduced: reduced && effect.moves),
          if (effect == Effect.cityWeather &&
              globe.ready &&
              globe.showingBars &&
              globe.mode.isEmpty)
            IgnorePointer(
              ignoring: !globe.effects.contains(effect),
              child: Opacity(
                opacity: globe.effects.contains(effect) ? 1 : 0.48,
                child: _StationSource(globe),
              ),
            ),
        ],
        const SizedBox(height: 12),
        Text(
          switch (section) {
            Section.weather => 'NOAA global infrared and US radar. US satellite blends finer, more recent GOES cloud detail into the global image. Surface wind follows the GFS 10 m forecast at an accelerated speed. Times are in UTC. For play only.',
            Section.earth =>
              'Column colors show rain, snow or temperature. Teal rings mark your cities and white rings mark your opponent’s. The white tick marks normal. Tap a column for its numbers, or the buildings for a skyline view. Day, dusk and night move the camera with the real UTC sun. Imagery by NASA Earth Observatory and NOAA. Relief adapted from GEBCO_08.\n\nSatellite detail uses map tiles for the area in view. NASA GIBS • Blue Marble and VIIRS Black Marble (2016). ASTER GDEM is a product of METI and NASA.\n\n$satelliteCredit\n$satelliteLicense',
            Section.camera => 'Drag to spin, pinch to zoom or double-tap to fly. Hide controls with the crossed eye. Tap the globe to bring them back.',
          },
          style: label(
            13,
            color: secondary,
            number: true,
            weight: 500,
          ).copyWith(height: 1.5),
        ),
      ],
    );
  }
}

Future<void> measureFrames(
  BuildContext context,
  GlobeController globe,
  bool manual,
) async {
  final report = await globe.measure(manual: manual);
  if (report == null || !context.mounted) return;
  final totals = report['totals'] as Map;
  final presented = (totals['presentFPS'] as num) > 0;
  final fps = (totals[presented ? 'presentFPS' : 'submitFPS'] as num)
      .toStringAsFixed(1);
  final frame =
      totals[presented ? 'presentationIntervalMS' : 'drawIntervalMS'] as Map;
  final gpu = totals['gpuMS'] as Map;
  final input =
      totals[presented ? 'inputToDisplayMS' : 'inputToCommitMS'] as Map;
  await showCupertinoDialog<void>(
    context: context,
    builder: (context) => CupertinoAlertDialog(
      title: Text('$fps fps · ${presented ? 'display' : 'submission'}'),
      content: Text(
        [
          report['environment'],
          '${totals['submitted']} frames in ${report['durationSeconds']} seconds',
          'Interval p50 / p95  ${frame['p50']} / ${frame['p95']} ms',
          if (gpu['p95'] != null) 'GPU p95  ${gpu['p95']} ms',
          if (manual && input['p95'] != null)
            'Move to ${presented ? 'display' : 'commit'} p95  ${input['p95']} ms',
          if (manual && input['p95'] == null) 'No movement samples',
          '${totals['intervalsOver1_5Frames']} long draw intervals',
        ].join('\n'),
      ),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}

class _StationSource extends StatelessWidget {
  const _StationSource(this.globe);
  final GlobeController globe;

  @override
  Widget build(BuildContext context) {
    final stations = globe.stationReports;
    String status;
    if (globe.weatherReplay) {
      status =
          'Dec 23–29, 2026 · Bangor rain, Buffalo snow, New Orleans thunder';
    } else if (stations.isEmpty) {
      status = 'No current station reports';
    } else {
      final latest = stations.values
          .map((r) => r.observed)
          .reduce((a, b) => a > b ? a : b);
      final time = DateTime.fromMillisecondsSinceEpoch(
        latest * 1000,
        isUtc: true,
      );
      status =
          '${stations.length} NOAA stations · Latest ${time.toIso8601String().substring(11, 16)} UTC';
    }
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlobePicker<bool>(
            values: const [false, true],
            current: globe.weatherReplay,
            title: 'City weather source',
            text: (v) => v ? 'Storm replay' : 'Latest',
            onChanged: globe.setWeatherReplay,
          ),
          const SizedBox(height: 6),
          Text(
            status,
            style: label(12, weight: 550, number: true, color: secondary),
          ),
        ],
      ),
    );
  }
}

class _Switch extends StatelessWidget {
  const _Switch(
    this.effect,
    this.globe,
    this.feedHeight, {
    required this.reduced,
  });

  final double feedHeight;

  final Effect effect;
  final GlobeController globe;
  final bool reduced;

  @override
  Widget build(BuildContext context) {
    final active =
        !reduced &&
        (effect != Effect.cityBars || globe.bars != null) &&
        (effect.parent == null || globe.effects.contains(effect.parent)) &&
        (effect != Effect.goes || globe.goesAvailable);
    final value = active && globe.effects.contains(effect);
    final frame = globe.observations[effect.layer];
    final detail = reduced
        ? 'Reduce Motion is on'
        : effect == Effect.cityBars
        ? (globe.bars == null
              ? 'Draft data unavailable'
              : 'Rain, snow and temperature vs normal')
        : effect == Effect.cityWeather
        ? 'Observed intensity · Simulated drops, flakes and bolts'
        : effect == Effect.goes && !globe.goesAvailable
        ? 'Using newer global clouds'
        : effect == Effect.wind && !value
        ? 'GFS forecast · 10 m'
        : frame == null
        ? null
        : _stamp(frame);
    return MergeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: active ? () => globe.toggle(effect, !value) : null,
        child: Container(
          padding: effect == Effect.lightning
              ? const EdgeInsets.symmetric(vertical: 7)
              : null,
          constraints: BoxConstraints(
            minHeight: detail == null ? 51 : feedHeight,
          ),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: border, width: 0.5)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      effect.label,
                      style: label(
                        15,
                        number: true,
                        weight: 650,
                        color: active ? white : secondary,
                      ),
                    ),
                    if (detail != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          detail,
                          style: label(
                            12,
                            weight: 550,
                            number: true,
                            color: secondary,
                          ),
                        ),
                      ),
                    if (effect == Effect.lightning)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'NOAA’s 15-minute density map shows active areas. Flash times are simulated.',
                          style: label(
                            12,
                            color: secondary,
                            weight: 500,
                          ).copyWith(height: 1.24),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              CupertinoSwitch(
                activeTrackColor: teal,
                value: value,
                onChanged: active ? (on) => globe.toggle(effect, on) : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _stamp(Observation frame) {
    final state = switch (frame.source) {
      SourceState.current => 'Current',
      SourceState.saved => 'Saved',
      SourceState.sample => 'Sample',
    };
    final date = frame.time.toIso8601String().split('T').first;
    final kind = switch (frame.layer) {
      WeatherLayer.wind when frame.source == SourceState.current => 'Forecast',
      WeatherLayer.lightning when frame.source == SourceState.current =>
        'Latest',
      _ => state,
    };
    return '$kind · $date · ${frame.utc}';
  }
}
