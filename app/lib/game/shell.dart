import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:cupertino_ui/cupertino_ui.dart';

import 'city_sheet.dart';
import 'draft.dart';
import 'game_controller.dart';
import 'home.dart';
import 'icons.dart';
import 'league_page.dart';
import 'model.dart';
import 'my_cities.dart';
import 'parts.dart';
import 'perf.dart';
import 'sheet_motion.dart';
import 'theme.dart';
import 'this_week.dart';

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

  /// A measurement to run once at launch: idle, drag, fly, rows or tabs.
  final String? route;

  /// The rows sheet's two rest heights: two rows, and five.
  static const rowsShort = Grabber.height + 2 * WeekRow.height;
  static const rowsTall = Grabber.height + 5 * WeekRow.height;

  @override
  State<GameShell> createState() => GameShellState();
}

class GameShellState extends State<GameShell> with TickerProviderStateMixin {
  late final sheet = SheetMotion(this)..onClosing = widget.game.closeCity;
  late final _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  final rows = DraggableScrollableController();
  bool _lookDevelopment = false;
  bool _reduced = false;
  String? _card;
  String? _measured;
  // The last positions the globe reported, kept for the fade out.
  Map<String, Offset> _anchors = const {};
  final _leaders = _Leaders();
  Size _size = Size.zero;
  double _tabHeight = 72;

  GameController get game => widget.game;

  @override
  void initState() {
    super.initState();
    game.addListener(_sync);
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

  void _sync() {
    if (!mounted) return;
    final open = game.city;
    if (open != null) {
      _card = open;
      if (!sheet.isOpen) {
        sheet.open(animate: !_reduced);
        if (_reduced) unawaited(_fade.forward(from: 0));
      }
    } else if (sheet.isOpen) {
      sheet.close(animate: !_reduced);
    }
    _place();
    setState(() {});
  }

  /// How much of the rows sheet shows, in points.
  double get _rowsShown => rows.isAttached ? rows.pixels : GameShell.rowsTall;

  /// The globe's home pose already sits low. A sheet lifts the planet so the
  /// cities stay in the clear band above it.
  void _place() {
    if (_size.isEmpty) return;
    final double covered;
    if (game.city != null) {
      covered = sheet.height;
    } else if (game.fullGlobe) {
      covered = 150;
    } else {
      // At rest only: the globe moves once, after the finger lets go.
      covered =
          _tabHeight +
          (_rowsShown > (GameShell.rowsShort + GameShell.rowsTall) / 2
              ? GameShell.rowsTall
              : GameShell.rowsShort);
    }
    game.globe.shift(Offset(0, -(covered - 150) / 2 / _size.height));
  }

  @override
  void dispose() {
    game.removeListener(_sync);
    sheet.dispose();
    rows.dispose();
    _fade.dispose();
    _leaders.dispose();
    super.dispose();
  }

  // ---- Scripted measurement routes ----------------------------------------

  /// Runs one scripted route and saves its frame times. The globe cannot take
  /// scripted touches from Flutter, so a city is opened by the same call a
  /// tap on its bar makes.
  Future<FrameReport> measure(String route) async {
    final names = [for (final c in game.league!.home.cities) c.name];
    final w = _size.width, h = _size.height;
    Future<void> body() async {
      switch (route) {
        case 'drag':
          game.openCity(names.first, haptic: false);
          await pause(1800);
          final top = h - sheet.height + 24;
          for (var i = 0; i < 2; i++) {
            final finger = ScriptedFinger(Offset(w / 2, top))..down();
            const slow = Duration(milliseconds: 700);
            await finger.move(Offset(w / 2, top + 190), slow);
            await finger.move(Offset(w / 2, top - 170), slow);
            await finger.move(Offset(w / 2, top + 60), slow);
            finger.up();
            await pause(900);
          }
          final flick = ScriptedFinger(Offset(w / 2, top))..down();
          await flick.move(
            Offset(w / 2, top + 150),
            const Duration(milliseconds: 160),
            ease: false,
          );
          flick.up();
          await pause(1500);
        case 'rows':
          // The rows sheet: down to two rows, up to five, twice, then a
          // scroll of the rows.
          final top = h - _tabHeight - GameShell.rowsTall + 12;
          for (var i = 0; i < 2; i++) {
            const slow = Duration(milliseconds: 600);
            final down = ScriptedFinger(Offset(w / 2, top))..down();
            await down.move(Offset(w / 2, top + 200), slow);
            down.up();
            await pause(900);
            final up = ScriptedFinger(Offset(w / 2, top + 180))..down();
            await up.move(Offset(w / 2, top - 20), slow);
            up.up();
            await pause(900);
          }
          final scroll = ScriptedFinger(Offset(w / 2, top + 200))..down();
          await scroll.move(
            Offset(w / 2, top + 80),
            const Duration(milliseconds: 500),
          );
          scroll.up();
          await pause(1200);
        case 'fly':
          for (final name in [names[2], names[1], names[0]]) {
            game.openCity(name, haptic: false);
            await pause(2600);
            game.closeCity();
            await pause(1900);
          }
        case 'tabs':
          for (final tab in [...GameTab.values.skip(1), GameTab.week]) {
            game.show(tab);
            await pause(900);
          }
        default:
          await pause(12000);
      }
    }

    final report = await recordFrames(route, body, globe: game.globe.measure);
    final file = await report.save();
    if (mounted) setState(() => _measured = '${report.summary}\n${file.path}');
    return report;
  }

  /// The review tools, on a hold of the league mark and in Settings.
  List<(String, VoidCallback)> get _tools => [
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
      ('Measure tab change', 'tabs'),
    ])
      (
        text,
        () {
          game.show(GameTab.week);
          unawaited(measure(route));
        },
      ),
  ];

  void _debugMenu() {
    unawaited(
      showCupertinoModalPopup<void>(
        context: context,
        builder: (sheet) => CupertinoActionSheet(
          title: const Text('Review tools'),
          actions: [
            for (final (text, action) in _tools)
              CupertinoActionSheetAction(
                onPressed: () {
                  Navigator.of(sheet).pop();
                  action();
                },
                child: Text(text),
              ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.of(sheet).pop(),
            child: const Text('Cancel'),
          ),
        ),
      ),
    );
  }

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
    final top = inset.top + (inset.top > 50 ? 3 : 15);
    final league = game.league;
    final error = game.globe.error;

    if (_lookDevelopment) {
      return Stack(
        fit: StackFit.expand,
        children: [
          widget.background,
          widget.lookDevelopment!(context),
          Positioned(
            top: top + 52,
            left: 0,
            right: 0,
            child: UnconstrainedBox(
              child: PillButton(
                'Back to the game',
                height: 44,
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
    final quick = Duration(milliseconds: _reduced ? 0 : 160);
    final pagePadding = EdgeInsets.only(top: top, bottom: tabHeight);
    final page = league == null ? null : _page(pagePadding, bottom);
    final week = game.tab == GameTab.week && game.page == null;
    final bar = game.page != GamePage.draft && !game.fullGlobe;
    return PopScope(
      canPop: game.city == null && game.page == null && !game.fullGlobe,
      onPopInvokedWithResult: (popped, _) {
        if (popped) return;
        if (game.city != null) {
          game.closeCity();
        } else if (game.fullGlobe) {
          game.setFullGlobe(false);
        } else {
          game.back();
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.background,
          if (error != null)
            Center(
              child: Text(error, style: nunito(15, 20, color: Ink.soft)),
            ),
          // A scrim under the scores keeps the type readable. It takes no
          // touches.
          IgnorePointer(
            child: AnimatedBuilder(
              animation: sheet.position,
              builder: (context, _) => Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  height: lerpDouble(top + 188, top + 60, sheet.progress),
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xe6000000),
                          Color(0xb3000000),
                          Color(0x00000000),
                        ],
                        stops: [0, 0.7, 1],
                      ),
                    ),
                    child: SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
          if (league != null) ...[
            // This week: the scores and the rows. They fade as
            // the city card rises, on the sheet's own position.
            _Fading(
              sheet: sheet,
              shownWhenOpen: false,
              child: _Shown(
                shown: !game.fullGlobe,
                time: quick,
                child: _week(league, top, tabHeight),
              ),
            ),
            // The globe alone: back, the weather switch and the legend.
            _Fading(
              sheet: sheet,
              shownWhenOpen: false,
              child: _Shown(
                shown: game.fullGlobe,
                time: quick,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (game.fullGlobe) _labels(league, top + 52, bottom + 80),
                    Positioned(
                      top: top,
                      left: 12,
                      child: RoundButton(
                        GameIcon.back,
                        label: 'Back',
                        onTap: () => game.setFullGlobe(false),
                      ),
                    ),
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: bottom + 16,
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
            _Fading(
              sheet: sheet,
              shownWhenOpen: true,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ..._callouts(game.find(_card)),
                  Positioned(
                    top: top,
                    left: 12,
                    child: RoundButton(
                      GameIcon.back,
                      label: 'Back',
                      onTap: game.closeCity,
                    ),
                  ),
                ],
              ),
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
                    const ColoredBox(color: Ink.deep),
                    const Image(
                      image: AssetImage('assets/ui/dim-globe.jpg'),
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                    ),
                    // Both tab pages stay laid out, so a tab change never
                    // pays for a first build.
                    for (final (tab, base) in [
                      (
                        GameTab.cities,
                        MyCitiesPage(game: game, padding: pagePadding),
                      ),
                      (
                        GameTab.league,
                        LeaguePage(
                          game: game,
                          padding: pagePadding,
                          onLongPressMark: _debugMenu,
                        ),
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
                    child: _TabBar(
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
              top: top + 180,
              left: 16,
              right: 16,
              child: GestureDetector(
                onTap: () => setState(() => _measured = null),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: const BoxDecoration(
                    color: Ink.pill,
                    borderRadius: BorderRadius.all(Radius.circular(16)),
                  ),
                  child: Text(_measured!, style: inter(11, 15, weight: 600)),
                ),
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
    null => null,
  };

  Widget _week(League league, double top, double tabHeight) {
    final block = top + 44 + ScoreBlock.height;
    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedBuilder(
          animation: rows,
          builder: (context, _) =>
              _labels(league, block + 44, tabHeight + _rowsShown + 12),
        ),
        // The rows cast a soft shadow up onto the globe, round their own
        // corners.
        AnimatedBuilder(
          animation: rows,
          builder: (context, child) => Positioned(
            left: 0,
            right: 0,
            bottom: tabHeight,
            height: _rowsShown + _SheetShadow.reach,
            child: child!,
          ),
          child: const IgnorePointer(
            child: CustomPaint(painter: _SheetShadow()),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          bottom: tabHeight,
          child: NotificationListener<DraggableScrollableNotification>(
            onNotification: (_) {
              _place();
              return false;
            },
            child: LayoutBuilder(
              builder: (context, box) => DraggableScrollableSheet(
                controller: rows,
                minChildSize: GameShell.rowsShort / box.maxHeight,
                maxChildSize: GameShell.rowsTall / box.maxHeight,
                initialChildSize: GameShell.rowsTall / box.maxHeight,
                snap: true,
                builder: (context, scroll) => _Rows(
                  league: league,
                  scroll: scroll,
                  onCity: game.openCity,
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: top,
          left: 16,
          right: 16,
          child: LeagueTitle(
            league,
            week: 'Week ${league.week}',
            onLongPressMark: _debugMenu,
          ),
        ),
        Positioned(
          top: top + 44,
          left: 16,
          right: 16,
          child: ScoreBlock(league, onTapScores: game.toggleGuess),
        ),
        Positioned(
          top: block + 6,
          left: 6,
          child: RoundButton(
            GameIcon.expand,
            label: 'Globe',
            size: 32,
            color: const Color(0xcc0f1522),
            onTap: () => game.setFullGlobe(true),
          ),
        ),
        if (game.guessOpen) ...[
          // A tap anywhere closes the guess.
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => game.toggleGuess(false),
            child: const ColoredBox(color: Color(0x73000000)),
          ),
          Positioned(
            top: block - 6,
            left: 16,
            right: 16,
            child: IgnorePointer(child: GuessCard(league)),
          ),
        ],
      ],
    );
  }

  /// Labels only for the selected city and the top movers, and only where
  /// the globe says the bar is. They fade while the camera moves, because
  /// positions arrive when it rests.
  Widget _labels(League league, double clearTop, double clearBottom) {
    final anchors = game.globe.anchors;
    if (anchors != null) _anchors = anchors;
    // In rank order: the selection, then the movers. A label that finds no
    // free place gives way to the ones before it.
    final shown = <RosterCity>{
      ?game.find(game.globe.selected),
      ...topMovers(league.home, game.metric),
    }.where((city) => _anchors.containsKey(city.name)).toList();
    final names = {for (final city in shown) city.name};
    return IgnorePointer(
      ignoring: anchors == null,
      child: AnimatedOpacity(
        opacity: anchors == null ? 0 : 1,
        duration: Duration(
          milliseconds: _reduced ? 0 : (anchors == null ? 120 : 220),
        ),
        curve: Curves.easeOut,
        child: CustomPaint(
          painter: _LeaderPainter(_leaders),
          child: CustomMultiChildLayout(
            delegate: _LabelLayout(
              _leaders,
              [for (final city in shown) _anchors[city.name]!],
              [
                for (final entry in _anchors.entries)
                  if (!names.contains(entry.key)) entry.value,
              ],
              EdgeInsets.fromLTRB(8, clearTop, 8, clearBottom),
            ),
            children: [
              for (final (i, city) in shown.indexed)
                LayoutId(
                  id: i,
                  child: CityLabel(
                    name: city.name,
                    value: points(city.shown?.points),
                    mine: game.isMine(city.name),
                    onTap: () => game.openCity(city.name),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The open city's amount, beside the top of its bar.
  List<Widget> _callouts(RosterCity? city) {
    final at = city == null ? null : game.globe.anchors?[city.name];
    if (city == null || at == null) return const [];
    final metric = city.metricFor(game.metric);
    return [
      _Anchored(
        at: at,
        width: _size.width,
        child: IgnorePointer(
          child: Container(
            height: 26,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              // Teal is the manager's own team. The opponent is white.
              color: game.isMine(city.name) ? Ink.teal : Ink.text,
              borderRadius: pill,
            ),
            child: Text(
              amount(metric, city.weather(metric)?.actual),
              style: inter(13, 16, weight: 900, color: Ink.bar),
            ),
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
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: Ink.ground,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: CitySheet.contentHeight,
                child: CitySheet(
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
    );
  }

  /// The swap sheet above a dimmed page.
  Widget _swap(String city, double bottom) => Stack(
    fit: StackFit.expand,
    children: [
      Semantics(
        button: true,
        label: 'Cancel',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: game.back,
          child: const ColoredBox(color: Color(0x99000000)),
        ),
      ),
      Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          padding: EdgeInsets.only(bottom: bottom + 8),
          decoration: const BoxDecoration(
            color: Ink.ground,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SwapSheet(key: ValueKey(city), game: game, city: city),
        ),
      ),
    ],
  );
}

/// The shadow the rows sheet casts on the globe: up and out from its top
/// edge, round its corners, and none under the glass itself. A hairline on
/// the edge keeps the sheet's shape over a night globe, where a shadow does
/// not show.
class _SheetShadow extends CustomPainter {
  const _SheetShadow();

  /// How far above the sheet the shadow is painted.
  static const reach = 56.0;

  @override
  void paint(Canvas canvas, Size size) {
    final sheet = RRect.fromRectAndCorners(
      Rect.fromLTRB(0, reach, size.width, size.height + 24),
      topLeft: const Radius.circular(24),
      topRight: const Radius.circular(24),
    );
    final outline = Path()..addRRect(sheet);
    canvas
      ..save()
      // Only outside the sheet: the glass stays as clear as it was.
      ..clipPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRect(Offset.zero & size),
          outline,
        ),
      );
    for (final (sigma, lift, alpha) in const [
      (24.0, 10.0, 0xa6),
      (7.0, 2.0, 0x73),
    ]) {
      canvas.drawRRect(
        sheet.shift(Offset(0, -lift)),
        Paint()
          ..color = Color.fromARGB(alpha, 0, 0, 0)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
      );
    }
    canvas
      ..restore()
      ..drawPath(
        outline,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0x24ffffff),
      );
  }

  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_SheetShadow old) => false;
}

/// The rows of This week, in glass over the globe.
class _Rows extends StatelessWidget {
  const _Rows({
    required this.league,
    required this.scroll,
    required this.onCity,
  });

  final League league;
  final ScrollController scroll;
  final ValueChanged<String> onCity;

  @override
  Widget build(BuildContext context) {
    final pairs = league.rows;
    return ClipRRect(
      key: const ValueKey('week-rows'),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: ColoredBox(
          color: Ink.sheet,
          child: ListView(
            controller: scroll,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              const Grabber(),
              for (final (i, (mine, theirs)) in pairs.indexed)
                WeekRow(
                  mine: mine,
                  theirs: theirs,
                  started: league.day > 0,
                  first: i == 0,
                  onCity: onCity,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fades a layer in or out and stops its touches while it is hidden.
class _Shown extends StatelessWidget {
  const _Shown({required this.shown, required this.time, required this.child});

  final bool shown;
  final Duration time;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !shown,
    child: AnimatedOpacity(
      opacity: shown ? 1 : 0,
      duration: time,
      curve: Curves.easeOut,
      child: child,
    ),
  );
}

/// Fades with the sheet and stops taking touches while it is hidden.
class _Fading extends StatelessWidget {
  const _Fading({
    required this.sheet,
    required this.shownWhenOpen,
    required this.child,
  });

  final SheetMotion sheet;
  final bool shownWhenOpen;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: sheet.position,
    builder: (context, child) {
      final t = shownWhenOpen ? sheet.progress : 1 - sheet.progress;
      // The outgoing layer is gone by the halfway point.
      final opacity = ((t - 0.5) * 2).clamp(0.0, 1.0);
      return IgnorePointer(
        ignoring: opacity < 0.5,
        child: Opacity(opacity: opacity, child: child),
      );
    },
    child: child,
  );
}

/// Places each label by its bar's roof. A pill never covers another pill or
/// the roof of another city's bar: it takes the first free side (above, the
/// upper corners, right, left, below), and a label with no free side is not
/// shown. A label has 9 points of touch padding above and below its pill.
class _LabelLayout extends MultiChildLayoutDelegate {
  _LabelLayout(this.leaders, this.anchors, this.others, this.clear);

  /// Where the painter learns which roof each placed pill points at.
  final _Leaders leaders;

  /// The roofs of the labelled cities, in rank order.
  final List<Offset> anchors;

  /// The roofs of every other visible city.
  final List<Offset> others;
  final EdgeInsets clear;

  static const _touch = 9.0;
  static const _roof = 9.0;

  /// The visible pill inside a label's touch target.
  static Rect _pill(Offset corner, Size box) => Rect.fromLTRB(
    corner.dx,
    corner.dy + _touch,
    corner.dx + box.width,
    corner.dy + box.height - _touch,
  );

  @override
  void performLayout(Size size) {
    final area = clear.deflateRect(Offset.zero & size);
    final pills = <Rect>[];
    final lines = <(Offset, Rect)>[];
    for (var i = 0; i < anchors.length; i++) {
      final box = layoutChild(i, BoxConstraints.loose(size));
      final at = anchors[i];
      final w = box.width, h = box.height;
      final above = at.dy - h + _touch - 6;
      final options = [
        Offset(at.dx - w / 2, above),
        Offset(at.dx + 6, above),
        Offset(at.dx - 6 - w, above),
        Offset(at.dx + 12, at.dy - h / 2),
        Offset(at.dx - 12 - w, at.dy - h / 2),
        Offset(at.dx - w / 2, at.dy + 6 - _touch),
      ];
      bool free(Offset corner) {
        final pill = _pill(corner, box);
        if (pill.left < area.left ||
            pill.right > area.right ||
            pill.top < area.top ||
            pill.bottom > area.bottom) {
          return false;
        }
        if (pills.any((other) => other.inflate(4).overlaps(pill))) return false;
        // Its own bar may pass under it. No other roof may.
        final roofs = [
          ...others,
          for (var j = 0; j < anchors.length; j++)
            if (j != i) anchors[j],
        ];
        return !roofs.any((roof) => pill.inflate(_roof).contains(roof));
      }

      // Of the free sides, the one furthest from the nearest other bar, so
      // the pill reads as this bar's. Earlier sides win a near tie.
      double room(Offset corner) {
        final centre = _pill(corner, box).center;
        var nearest = 80.0;
        for (final roof in others) {
          final d = (roof - centre).distance;
          if (d < nearest) nearest = d;
        }
        return nearest;
      }

      Offset? corner;
      var best = double.negativeInfinity;
      for (final (rank, option) in options.indexed) {
        if (!free(option)) continue;
        final score = room(option) - 5.0 * rank;
        if (score > best) {
          best = score;
          corner = option;
        }
      }
      if (corner == null) {
        // Out of sight and out of reach.
        positionChild(i, Offset(0, -2 * size.height - h));
        continue;
      }
      lines.add((at, _pill(corner, box)));
      pills.add(_pill(corner, box));
      positionChild(i, corner);
    }
    leaders.set(lines);
  }

  @override
  bool shouldRelayout(_LabelLayout old) =>
      old.clear != clear ||
      !_same(old.anchors, anchors) ||
      !_same(old.others, others);

  static bool _same(List<Offset> a, List<Offset> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// The placed pills and their roofs, from layout to paint.
class _Leaders extends ChangeNotifier {
  List<(Offset, Rect)> lines = const [];

  void set(List<(Offset, Rect)> next) {
    lines = next;
    notifyListeners();
  }
}

/// A dot on the roof and a hairline to the pill, so each label has one owner.
class _LeaderPainter extends CustomPainter {
  _LeaderPainter(this.leaders) : super(repaint: leaders);

  final _Leaders leaders;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = Ink.text
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;
    for (final (roof, pill) in leaders.lines) {
      final end = Offset(
        roof.dx.clamp(pill.left + 10, pill.right - 10),
        roof.dy.clamp(pill.top, pill.bottom),
      );
      canvas
        ..drawLine(roof, end, line)
        ..drawCircle(roof, 2.5, line);
    }
  }

  // The painter fills Home. Without this answer the render object counts
  // every point as a hit, and the globe under it gets no touch.
  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_LeaderPainter old) => old.leaders != leaders;
}

/// Puts [child] beside a point on the globe: to its right when there is room.
class _Anchored extends StatelessWidget {
  const _Anchored({required this.at, required this.width, required this.child});

  final Offset at;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final left = at.dx > width * 0.7;
    return Positioned(
      top: at.dy - 13,
      left: left ? null : at.dx + 14,
      right: left ? width - at.dx + 14 : null,
      child: child,
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({
    required this.height,
    required this.current,
    required this.glass,
    required this.onChanged,
  });

  final double height;
  final GameTab current;

  /// Over the live globe the bar is glass. Over the lists it is solid.
  final bool glass;
  final ValueChanged<GameTab> onChanged;

  static const _icons = {
    GameTab.week: GameIcon.week,
    GameTab.cities: GameIcon.cities,
    GameTab.league: GameIcon.league,
  };

  @override
  Widget build(BuildContext context) {
    final bar = Container(
      height: height,
      color: glass ? Ink.glass : Ink.bar,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      alignment: Alignment.topCenter,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          for (final tab in GameTab.values)
            Semantics(
              button: true,
              selected: tab == current,
              label: tab.label,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(tab),
                child: SizedBox(
                  width: 96,
                  height: 48,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      GameIconView(
                        _icons[tab]!,
                        color: tab == current ? Ink.teal : Ink.dim,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tab.label,
                        style: nunito(
                          11,
                          14,
                          color: tab == current ? Ink.teal : Ink.dim,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    if (!glass) return bar;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: bar,
      ),
    );
  }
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
