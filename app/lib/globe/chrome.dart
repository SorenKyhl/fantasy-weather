import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../weather/source.dart';
import 'bar_controls.dart';
import 'controller.dart';
import 'controls.dart';
import 'effect.dart';
import 'panel.dart';

class GlobeChrome extends StatefulWidget {
  const GlobeChrome({super.key, required this.globe});

  final GlobeController globe;

  @override
  State<GlobeChrome> createState() => _GlobeChromeState();
}

class _GlobeChromeState extends State<GlobeChrome> {
  Offset _shift = Offset.zero;

  @override
  void initState() {
    super.initState();
    if (widget.globe.mode.isEmpty) {
      widget.globe.centerForControls(Offset.zero);
    }
  }

  @override
  void dispose() {
    final globe = widget.globe;
    globe.centerForControls(null);
    if (globe.castPreview) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => globe.setCastPreview(false),
      );
    }
    if (globe.weatherReplay) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => globe.setWeatherReplay(false),
      );
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final globe = widget.globe;
    final visible = globe.panel != ControlPanel.hidden;
    final size = MediaQuery.sizeOf(context);
    final wide = size.width > size.height;
    final width = wide ? math.min(418.0, size.width * 0.47) : size.width;
    // Keep all six weather sources above the home indicator on tall
    // phones. The dated replay row only appears with active city bars.
    final replay = globe.ready && globe.showingBars && globe.mode.isEmpty;
    final height = wide
        ? size.height
        : globe.panel == ControlPanel.cities
        ? math.min(510.0, size.height * 0.48)
        : math.min(612.0, size.height * (replay ? 0.69 : 0.58));
    final shift = !visible
        ? Offset.zero
        : wide
        ? Offset(-width * 0.49 / size.width, 0)
        : Offset(
            0,
            -(height - MediaQuery.paddingOf(context).top) * 0.5 / size.height,
          );
    if (shift != _shift) {
      _shift = shift;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) globe.centerForControls(_shift);
      });
    }
    if (globe.mode == 'capture' &&
        globe.effects.contains(Effect.network) &&
        globe.effects.contains(Effect.detail)) {
      // A static export must carry the source directly on the image.
      // In the interactive map the same credit is available in Earth.
      return IgnorePointer(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ColoredBox(
            color: const Color(0xCA05080E),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Text(
                '$satelliteCredit\n$satelliteLicense',
                textAlign: TextAlign.center,
                style: label(
                  11,
                  color: const Color(0xFFE1E9F4),
                  number: true,
                  weight: 500,
                ).copyWith(height: 1.25),
              ),
            ),
          ),
        ),
      );
    }
    if (globe.clean ||
        globe.mode == 'capture' ||
        globe.mode == 'replay' ||
        globe.mode == 'weather' ||
        globe.mode == 'weatherViews' ||
        globe.mode == 'weatherCost') {
      return const SizedBox.shrink();
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        if (!visible && !globe.measuring) _HeroControls(globe),
        if (globe.measuring)
          SafeArea(
            child: Align(
              alignment: const Alignment(0, 0.9),
              child: globe.manualMeasure
                  ? DecoratedBox(
                      decoration: const ShapeDecoration(
                        color: navy,
                        shape: StadiumBorder(),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(left: 16),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                'Pan and pinch for 16 s',
                                style: label(14),
                              ),
                            ),
                            RoundButton(
                              'Cancel measurement',
                              CupertinoIcons.xmark,
                              globe.cancelMeasurement,
                              filled: false,
                              size: 16,
                            ),
                          ],
                        ),
                      ),
                    )
                  : IgnorePointer(
                      child: Text(
                        'Measuring frames · Tap to cancel',
                        style: label(14),
                      ),
                    ),
            ),
          ),
        Align(
          alignment: Alignment.bottomRight,
          child: AnimatedSlide(
            offset: visible
                ? Offset.zero
                : (wide ? const Offset(1, 0) : const Offset(0, 1)),
            curve: Curves.easeOutQuart,
            duration: Duration(
              milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 280,
            ),
            child: SizedBox(
              width: width,
              height: height,
              child: ControlSheet(globe: globe, wide: wide),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroControls extends StatelessWidget {
  const _HeroControls(this.globe);

  final GlobeController globe;

  @override
  Widget build(BuildContext context) {
    void layers() => globe.show(ControlPanel.layers);
    return SafeArea(
      minimum: const EdgeInsets.symmetric(horizontal: 20),
      child: Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 22),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Expanded(
                  child: IgnorePointer(
                    child: Row(
                      children: [
                        const Icon(
                          CupertinoIcons.cloud_bolt_fill,
                          size: 27,
                          color: mint,
                        ),
                        const SizedBox(width: 9),
                        Flexible(
                          child: Text(
                            globe.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: label(
                              19,
                              weight: 900,
                            ).copyWith(letterSpacing: -0.45),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (globe.showingBars) ...[
                  RoundButton(
                    'Skyline view',
                    CupertinoIcons.building_2_fill,
                    globe.skyline,
                  ),
                  const SizedBox(width: 10),
                ],
                RoundButton('Layers', CupertinoIcons.layers, layers),
              ],
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (globe.showingBars) BarControls(globe),
                Row(
                  children: [
                    Expanded(
                      child: globe.selected == null
                          ? _WeatherStatus(globe, layers)
                          : _Selection(globe),
                    ),
                    const SizedBox(width: 8),
                    RoundButton(
                      'Drafted cities',
                      CupertinoIcons.map_pin_ellipse,
                      () => globe.show(ControlPanel.cities),
                      size: 23,
                    ),
                    const SizedBox(width: 10),
                    RoundButton(
                      'Reset view',
                      CupertinoIcons.globe,
                      globe.home,
                      size: 22,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _WeatherStatus extends StatelessWidget {
  const _WeatherStatus(this.globe, this.action);
  final GlobeController globe;
  final VoidCallback action;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final feed = [
      if (globe.nearRadar) Effect.radar,
      if (!reduced && !globe.nearRadar) Effect.wind,
      Effect.clouds,
      if (!reduced) Effect.lightning,
      if (!reduced && globe.nearRadar) Effect.wind,
      if (!globe.nearRadar) Effect.radar,
    ].where(globe.effects.contains).firstOrNull;
    final observation = globe.observations[feed?.layer];
    final outside = feed == Effect.radar && !globe.nearRadar;
    final state = switch (observation?.source) {
      SourceState.current => switch (feed) {
        Effect.wind => 'Forecast',
        Effect.clouds || Effect.lightning => 'Latest',
        _ => 'Live',
      },
      SourceState.saved => 'Saved',
      SourceState.sample => 'Sample',
      null => '',
    };
    final description = switch (feed) {
      null => 'Weather off',
      Effect.radar => outside ? 'US radar' : '$state US radar',
      Effect.lightning => recentLightningLabel,
      _ => '$state ${feed.label.toLowerCase()}',
    };
    final timestamp = switch (feed) {
      Effect.lightning when observation != null =>
        '$state · ${observation.utc}',
      Effect.radar when outside => 'Outside US view',
      _ => observation?.utc ?? 'Show layers',
    };
    return Align(
      alignment: Alignment.centerLeft,
      child: CupertinoButton(
        onPressed: action,
        padding: EdgeInsets.zero,
        minimumSize: const Size(46, 48),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color:
                        !outside && observation?.source == SourceState.current
                        ? mint
                        : secondary,
                  ),
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    description,
                    style: label(15),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              timestamp,
              overflow: TextOverflow.ellipsis,
              style: label(12, number: true, weight: 600, color: secondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _Selection extends StatelessWidget {
  const _Selection(this.globe);
  final GlobeController globe;

  @override
  Widget build(BuildContext context) {
    final city = globe.city!;
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          Expanded(
            child: CupertinoButton(
              onPressed: globe.atCity
                  ? globe.back
                  : () => globe.focus(globe.selected!),
              alignment: Alignment.centerLeft,
              padding: EdgeInsets.zero,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${city.name}, ${city.state}',
                    style: label(17, number: true),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          globe.atCity
                              ? 'Back to previous view'
                              : 'Fly to city',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: label(13, color: mint),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        globe.atCity
                            ? CupertinoIcons.arrow_down_left
                            : CupertinoIcons.arrow_up_right,
                        color: mint,
                        size: 13,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          RoundButton(
            'Clear selection',
            CupertinoIcons.xmark,
            globe.clear,
            size: 16,
            filled: false,
          ),
        ],
      ),
    );
  }
}
