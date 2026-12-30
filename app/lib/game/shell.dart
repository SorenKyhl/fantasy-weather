import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/widgets.dart';

import 'city_sheet.dart';
import 'design/design.dart';
import 'draft.dart';
import 'format.dart';
import 'gallery.dart';
import 'game_controller.dart';
import 'label_layer.dart';
import 'league_page.dart';
import 'model.dart';
import 'my_cities.dart';
import 'perf.dart';
import 'sheet_motion.dart';
import 'week_layer.dart';

/// The game above the globe. [background] is the live Earth: on This week it
/// fills the screen behind the scores and the rows, and every touch that does
/// not land on a real control falls through to it. My cities and League put
/// a still, dim globe over it.
class GameShell extends StatefulWidget {
  const GameShell({
    super.key,
    required this.game,
    required this.background,
    this.lookDevelopment,
    this.route,
  });

  final GameController game;
  final Widget background;

  /// The globe lane's prototype controls, reachable from the review tools.
  final WidgetBuilder? lookDevelopment;

  /// A measurement to run once at launch: idle, drag, fly, rows, duel or tabs.
  final String? route;

  @override
  State<GameShell> createState() => GameShellState();
}

class GameShellState extends State<GameShell> with TickerProviderStateMixin {
  late final sheet = SheetMotion(this)
    ..onClosing = widget.game.closeCity
    ..onActive = (active) => widget.game.sheetMoves(#card, active);
  late final _fade = AnimationController(
    vsync: this,
    duration: Motion.reducedFade,
  );
  // The rest height that the rows sheet is at, or on its way to.
  double _rowsRest = WeekRows.tall;
  bool _lookDevelopment = false;
  bool _opening = false;

  // How many times the card has come up. A cross-fade is for a card that
  // is up already.
  int _rises = 0;
  bool _reduced = false;
  String? _card;
  String? _measured;

  // The warm-up draw: once, a moment after the app is ready.
  Timer? _warmUp;
  bool _warm = false;
  Size _size = Size.zero;
  double _tabHeight = 72;

  GameController get game => widget.game;

  @override
  void initState() {
    super.initState();
    game.addListener(_sync);
    // Long before the result page can open.
    unawaited(WaveReveal.warm());
    _armWarmUp();
    final route = widget.route;
    if (route != null && route.isNotEmpty) {
      unawaited(_whenReady().then((_) => measure(route)));
    }
  }

  Future<void> _whenReady() async {
    while (mounted && !(game.globe.ready && game.league != null)) {
      await pause(200);
    }
    // Let the first bars grow and the weather maps arrive.
    await pause(4000);
  }

  void _armWarmUp() {
    if (_warmUp == null && game.globe.ready && game.league != null) {
      _warmUp = Timer(Motion.warmAfter, _drawWarm);
    }
  }

  /// Draws the parts that a first page open would pay for, almost clear,
  /// for a few frames. Only with This week at rest: never during a change.
  void _drawWarm() {
    if (!mounted) return;
    final rest =
        game.tab == GameTab.week &&
        game.page == null &&
        game.city == null &&
        game.duel == null;
    if (!rest) {
      _warmUp = Timer(Motion.warmAfter, _drawWarm);
      return;
    }
    setState(() => _warm = true);
    _warmUp = Timer(Motion.warmFor, () {
      if (mounted) setState(() => _warm = false);
    });
  }

  void _sync() {
    if (!mounted) return;
    _armWarmUp();
    final open = game.city;
    if (open != null) {
      if (!sheet.isOpen && !_opening) _rises++;
      _card = open;
      if (!sheet.isOpen && _reduced) {
        sheet.open(animate: false);
        unawaited(_fade.forward(from: 0));
      } else if (!sheet.isOpen && !_opening) {
        // The frame that builds the card for a new city is the longest
        // one. The spring starts in the frame after it, so that no frame
        // of the move carries that cost.
        _opening = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _opening = false;
          if (mounted && game.city != null && !sheet.isOpen) sheet.open();
        });
      }
    } else if (sheet.isOpen) {
      sheet.close(animate: !_reduced);
    }
    _place();
    setState(() {});
  }

  /// The globe's home pose already sits low. A sheet lifts the planet so the
  /// cities stay in the clear band above it.
  void _place() {
    // In a duel the globe frames the pair itself.
    if (_size.isEmpty || game.duel != null) return;
    final double covered;
    if (game.city != null) {
      covered = sheet.height;
    } else if (game.fullGlobe) {
      covered = Sizes.globeClear;
    } else {
      // The globe moves once, when the finger lets go. It gives no more
      // room than the five rows take: above that the rows cover it.
      covered = _tabHeight + math.min(_rowsRest, WeekRows.tall);
    }
    game.globe.shift(
      Offset(0, -(covered - Sizes.globeClear) / 2 / _size.height),
    );
  }

  @override
  void dispose() {
    game.removeListener(_sync);
    _warmUp?.cancel();
    sheet.dispose();
    _fade.dispose();
    super.dispose();
  }

  // ---- Scripted measurement routes ----------------------------------------

  /// Runs one scripted route and saves its frame times. The globe cannot take
  /// scripted touches from Flutter, so a city is opened by the same call a
  /// tap on its bar makes.
  Future<FrameReport> measure(String route) async {
    Future<void> body() => runRoute(
      route,
      game: game,
      size: _size,
      cardHeight: sheet.height,
      rowsTop: _size.height - _tabHeight - WeekRows.tall,
    );

    final report = await recordFrames(route, body, globe: game.globe.measure);
    final file = await report.save();
    if (mounted) setState(() => _measured = '${report.summary}\n${file.path}');
    return report;
  }

  /// The review tools, in Settings.
  List<(String, VoidCallback)> get _tools => [
    ('Components', () => game.open(GamePage.gallery)),
    if (widget.lookDevelopment != null)
      (
        'Look development controls',
        () {
          game.show(GameTab.week);
          game.globe.shift(Offset.zero);
          setState(() => _lookDevelopment = true);
        },
      ),
    for (final (text, route) in const [
      ('Measure idle This week', 'idle'),
      ('Measure rows sheet', 'rows'),
      ('Measure city sheet drag', 'drag'),
      ('Measure city fly-to', 'fly'),
      ('Measure duel', 'duel'),
      ('Measure tab change', 'tabs'),
      ('Measure the first view of a win', 'win'),
    ])
      (
        text,
        () {
          game.show(GameTab.week);
          unawaited(measure(route));
        },
      ),
  ];

  // ---- Layout -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    _reduced = media.disableAnimations;
    final inset = media.padding;
    final size = media.size;
    final bottom = math.max(inset.bottom, 16.0);
    final sheetHeight = CitySheet.contentHeight + bottom;
    // The boards' bar is 72 with a 22-point home indicator zone.
    final tabHeight = 50 + bottom;
    if (size != _size || sheetHeight != sheet.height) {
      _size = size;
      _tabHeight = tabHeight;
      sheet.height = sheetHeight;
      WidgetsBinding.instance.addPostFrameCallback((_) => _place());
    }
    // The boards are an iPhone without a Dynamic Island: 62 to the header.
    final top = Space.top(inset.top);
    // This week shows the week in play, or a week that ended.
    final league = game.shown;
    final error = game.globe.error;

    if (_lookDevelopment) {
      return Stack(
        fit: StackFit.expand,
        children: [
          widget.background,
          widget.lookDevelopment!(context),
          Positioned(
            top: top + Sizes.underHeader,
            left: 0,
            right: 0,
            child: UnconstrainedBox(
              child: PillButton(
                'Back to the game',
                height: Sizes.smallButton,
                onTap: () {
                  setState(() => _lookDevelopment = false);
                  _place();
                },
              ),
            ),
          ),
        ],
      );
    }

    // Before the first tap the card is laid out for the first city and kept
    // offstage, so opening a card never pays for its first build.
    final card = game.find(_card) ?? league?.home.cities.firstOrNull;
    final quick = Motion.unless(_reduced, Motion.quick);
    final pagePadding = EdgeInsets.only(top: top, bottom: tabHeight);
    final page = league == null ? null : _page(pagePadding, bottom);
    final week = game.tab == GameTab.week && game.page == null;
    final bar = game.page != GamePage.draft && !game.fullGlobe;
    return PopScope(
      canPop:
          game.city == null &&
          game.page == null &&
          !game.fullGlobe &&
          game.duel == null,
      onPopInvokedWithResult: (popped, _) {
        if (popped) return;
        if (game.city != null) {
          game.closeCity();
        } else if (game.fullGlobe) {
          game.setFullGlobe(false);
        } else if (game.duel != null) {
          game.closeDuel();
        } else {
          game.back();
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.background,
          if (error != null)
            Center(child: Text(error, style: Txt.body.tint(Ink.soft))),
          // A shade under the scores keeps the type readable. It is shorter
          // over an open city card.
          AnimatedBuilder(
            animation: sheet.position,
            builder: (context, child) => Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                height:
                    top +
                    lerpDouble(
                      Sizes.shadeTall,
                      Sizes.shadeShort,
                      sheet.progress,
                    )!,
                child: child,
              ),
            ),
            child: const ScoreShade(),
          ),
          if (league != null) ...[
            // This week: the scores and the rows. They fade as
            // the city card rises, on the sheet's own position.
            SheetFade(
              sheet: sheet,
              shownWhenOpen: false,
              child: Shown(
                shown: !game.fullGlobe,
                time: quick,
                child: WeekLayer(
                  game: game,
                  league: league,
                  top: top,
                  tabHeight: tabHeight,
                  size: size,
                  reduced: _reduced,
                  onRows: (shown) {
                    _rowsRest = shown;
                    _place();
                  },
                ),
              ),
            ),
            // The globe alone: back, the weather switch and the legend.
            SheetFade(
              sheet: sheet,
              shownWhenOpen: false,
              child: Shown(
                shown: game.fullGlobe,
                time: quick,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (game.fullGlobe)
                      LabelLayer(
                        game: game,
                        league: league,
                        clearTop: top + Sizes.underHeader,
                        clearBottom: bottom + Sizes.switchClear,
                        reduced: _reduced,
                      ),
                    Positioned(
                      top: top,
                      left: Space.s12,
                      child: RoundButton(
                        GameIcon.back,
                        label: 'Back',
                        onTap: () => game.setFullGlobe(false),
                      ),
                    ),
                    Positioned(
                      left: Space.screen,
                      right: Space.screen,
                      bottom: bottom + Space.s16,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          MetricSwitch(
                            metric: game.metric,
                            onChanged: game.setMetric,
                          ),
                          IgnorePointer(child: BarLegend(game.metric)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // City card: back, and the amount beside the bar.
            SheetFade(
              sheet: sheet,
              shownWhenOpen: true,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ..._callouts(game.find(_card)),
                  Positioned(
                    top: top,
                    left: Space.s12,
                    child: RoundButton(
                      GameIcon.back,
                      label: 'Back',
                      onTap: game.closeCity,
                    ),
                  ),
                ],
              ),
            ),
            if (_warm)
              const WarmUp(
                children: [
                  DimGlobe(),
                  Align(
                    alignment: Alignment.topCenter,
                    child: SizedBox(
                      height: Sizes.waveHeight,
                      child: WaveReveal(play: false, at: 0.5),
                    ),
                  ),
                  // The glyphs of the result page.
                  Text('You won lost. Tied', style: Txt.result),
                  Text('0123456789. to', style: Txt.numResult),
                ],
              ),
            // My cities, League and the pages above them: opaque, with the
            // still globe behind.
            IgnorePointer(
              ignoring: week,
              child: AnimatedOpacity(
                opacity: week ? 0 : 1,
                duration: quick,
                curve: Curves.easeOut,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const DimGlobe(),
                    // Both tab pages stay laid out, so a tab change never
                    // pays for a first build.
                    for (final (tab, base) in [
                      (
                        GameTab.cities,
                        MyCitiesPage(game: game, padding: pagePadding),
                      ),
                      (
                        GameTab.league,
                        LeaguePage(game: game, padding: pagePadding),
                      ),
                    ])
                      Offstage(
                        offstage: game.tab != tab || game.page != null,
                        child: base,
                      ),
                    AnimatedSwitcher(
                      duration: quick,
                      child: KeyedSubtree(
                        key: ValueKey(game.page),
                        child: page ?? const SizedBox.shrink(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedBuilder(
              animation: sheet.position,
              builder: (context, child) => Transform.translate(
                offset: Offset(0, tabHeight * sheet.progress),
                child: child,
              ),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: IgnorePointer(
                  ignoring: !bar,
                  child: AnimatedOpacity(
                    opacity: bar ? 1 : 0,
                    duration: quick,
                    child: GameTabBar(
                      height: tabHeight,
                      current: game.tab,
                      glass: week,
                      onChanged: game.show,
                    ),
                  ),
                ),
              ),
            ),
            if (card != null) _sheet(league, card, sheetHeight),
            if (game.adding case final city?) _swap(city, bottom),
          ],
          if (_measured != null)
            Positioned(
              top: top + Sizes.readoutTop,
              left: Space.screen,
              right: Space.screen,
              child: Readout(
                _measured!,
                onTap: () => setState(() => _measured = null),
              ),
            ),
        ],
      ),
    );
  }

  /// The page above the open tab.
  Widget? _page(EdgeInsets padding, double bottom) => switch (game.page) {
    GamePage.free => FreeCitiesPage(game: game, padding: padding),
    GamePage.all => AllCitiesPage(game: game, padding: padding),
    GamePage.howTo => HowToPlayPage(game: game, padding: padding),
    GamePage.settings => SettingsPage(
      game: game,
      padding: padding,
      tools: _tools,
    ),
    GamePage.result => ResultPage(game: game, padding: padding),
    GamePage.draft => PickPage(
      game: game,
      padding: EdgeInsets.only(top: padding.top, bottom: bottom),
    ),
    GamePage.gallery => GalleryPage(
      league: game.league!,
      onBack: game.back,
      padding: padding,
    ),
    null => null,
  };

  /// The open city's amount, beside the top of its bar.
  List<Widget> _callouts(RosterCity? city) {
    final at = city == null ? null : game.globe.anchors?[city.name];
    if (city == null || at == null) return const [];
    final metric = city.metricFor(game.metric);
    return [
      Anchored(
        at: at,
        width: _size.width,
        child: IgnorePointer(
          child: BarCallout(
            amount(metric, city.weather(metric)?.actual),
            mine: game.isMine(city.name),
          ),
        ),
      ),
    ];
  }

  Widget _sheet(League league, RosterCity city, double height) {
    // Taller than it shows, so a pull past the top never opens a gap below.
    const slack = 420.0;
    return Positioned(
      left: 0,
      right: 0,
      bottom: -slack,
      height: height + slack,
      child: AnimatedBuilder(
        animation: Listenable.merge([sheet.position, _fade]),
        builder: (context, child) => Offstage(
          offstage: !sheet.isOpen && sheet.position.value <= 0,
          child: Transform.translate(
            offset: Offset(0, height - sheet.position.value),
            child: Opacity(opacity: _reduced ? _fade.value : 1, child: child),
          ),
        ),
        child: GestureDetector(
          key: const ValueKey('city-sheet'),
          behavior: HitTestBehavior.opaque,
          onVerticalDragDown: (_) => sheet.hold(),
          onVerticalDragUpdate: (drag) => sheet.drag(drag.delta.dy),
          onVerticalDragEnd: (drag) => sheet.release(
            drag.velocity.pixelsPerSecond.dy,
            animate: !_reduced,
          ),
          onVerticalDragCancel: () => sheet.release(0, animate: !_reduced),
          child: SheetSurface(
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: CitySheet.contentHeight,
                // Another city in an open card: its content cross-fades in
                // place. A card that rises shows its city at once.
                child: AnimatedSwitcher(
                  key: ValueKey(_rises),
                  // A fade is right with Reduce Motion too.
                  duration: Motion.quick,
                  child: CitySheet(
                    key: ValueKey(city.name),
                    league: league,
                    city: city,
                    mine: game.isMine(city.name),
                    metric: city.metricFor(game.metric),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The swap sheet above a dimmed page.
  Widget _swap(String city, double bottom) => Stack(
    fit: StackFit.expand,
    children: [
      Scrim(onTap: game.back, deep: true),
      Align(
        alignment: Alignment.bottomCenter,
        child: SheetSurface(
          child: Padding(
            padding: EdgeInsets.only(bottom: bottom + Space.s8),
            child: SwapSheet(key: ValueKey(city), game: game, city: city),
          ),
        ),
      ),
    ],
  );
}

/// The measurement to run at launch. Dart on iOS cannot read the process
/// environment, so the host puts the route's name in a file in the app's
/// caches folder (see test/game/tool/measure-screens.sh). Read once.
String? get launchRoute {
  try {
    final file = File(
      '${Directory.systemTemp.parent.path}/Library/Caches/screens-route.txt',
    );
    if (!file.existsSync()) return null;
    final route = file.readAsStringSync().trim();
    file.deleteSync();
    return route;
  } on FileSystemException {
    return null;
  }
}
