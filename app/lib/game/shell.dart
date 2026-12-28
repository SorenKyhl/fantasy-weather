import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:cupertino_ui/cupertino_ui.dart';

import 'city_sheet.dart';
import 'game_controller.dart';
import 'home.dart';
import 'icons.dart';
import 'model.dart';
import 'perf.dart';
import 'sheet_motion.dart';
import 'theme.dart';

/// The game above the globe. [background] is the live Earth: it fills the
/// screen behind the status bar and the tab bar, and every touch that does not
/// land on a real control falls through to it.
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

  /// The globe lane's prototype controls, reachable from the debug entry.
  final WidgetBuilder? lookDevelopment;

  /// A measurement to run once at launch: idle, drag, fly or tabs.
  final String? route;

  @override
  State<GameShell> createState() => GameShellState();
}

class GameShellState extends State<GameShell> with TickerProviderStateMixin {
  late final sheet = SheetMotion(this)..onClosing = widget.game.closeCity;
  late final _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  bool _lookDevelopment = false;
  bool _reduced = false;
  String? _card;
  // The page a tab last opened, kept while it fades out.
  GameTab _page = GameTab.matchup;
  String? _measured;
  // The last positions the globe reported, kept for the fade out.
  Map<String, Offset> _anchors = const {};
  final _leaders = _Leaders();
  Size _size = Size.zero;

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
    if (game.tab != GameTab.home) _page = game.tab;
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

  /// The globe's home pose already sits low, under the matchup card. The
  /// city card lifts the planet so the city is in the clear half above it.
  void _place() {
    if (_size.isEmpty) return;
    final lift = game.city == null
        ? 0.0
        : -(sheet.height - 150) / 2 / _size.height;
    game.globe.shift(Offset(0, lift));
  }

  @override
  void dispose() {
    game.removeListener(_sync);
    sheet.dispose();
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
        case 'fly':
          for (final name in [names[2], names[1], names[0]]) {
            game.openCity(name, haptic: false);
            await pause(2600);
            game.closeCity();
            await pause(1900);
          }
        case 'tabs':
          for (final tab in [...GameTab.values.skip(1), GameTab.home]) {
            game.show(tab);
            await pause(700);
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

  void _debugMenu() {
    unawaited(
      showCupertinoModalPopup<void>(
        context: context,
        builder: (sheet) {
          Widget item(String text, VoidCallback action) =>
              CupertinoActionSheetAction(
                onPressed: () {
                  Navigator.of(sheet).pop();
                  action();
                },
                child: Text(text),
              );
          return CupertinoActionSheet(
            title: const Text('Debug'),
            actions: [
              if (widget.lookDevelopment != null)
                item('Look development controls', () {
                  game.closeCity();
                  game.globe.shift(Offset.zero);
                  setState(() => _lookDevelopment = true);
                }),
              item('Measure idle Home', () => unawaited(measure('idle'))),
              item('Measure sheet drag', () => unawaited(measure('drag'))),
              item('Measure city fly-to', () => unawaited(measure('fly'))),
              item('Measure tab change', () => unawaited(measure('tabs'))),
            ],
            cancelButton: CupertinoActionSheetAction(
              onPressed: () => Navigator.of(sheet).pop(),
              child: const Text('Cancel'),
            ),
          );
        },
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
    if (size != _size || sheetHeight != sheet.height) {
      _size = size;
      sheet.height = sheetHeight;
      WidgetsBinding.instance.addPostFrameCallback((_) => _place());
    }
    // The boards are an iPhone without a Dynamic Island: 47 + 11 = 58.
    final top = inset.top + (inset.top > 50 ? 3 : 11);
    final tabHeight = 50 + bottom;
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
              child: _PillButton('Back to the game', () {
                setState(() => _lookDevelopment = false);
                _place();
              }),
            ),
          ),
        ],
      );
    }

    // Before the first tap the card is laid out for the first city and kept
    // offstage, so opening a card never pays for its first build.
    final card = game.find(_card) ?? league?.home.cities.firstOrNull;
    final home = game.tab == GameTab.home;
    final quick = Duration(milliseconds: _reduced ? 0 : 160);
    return PopScope(
      canPop: game.city == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) game.closeCity();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.background,
          if (error != null)
            Center(
              child: Text(error, style: nunito(15, 20, color: Ink.soft)),
            ),
          // Space above and a scrim below keep the type readable. Neither
          // takes touches.
          IgnorePointer(
            child: AnimatedBuilder(
              animation: sheet.position,
              builder: (context, _) {
                final t = sheet.progress;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: lerpDouble(top + 204, top + 92, t),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: const [
                              Ink.space,
                              Ink.space,
                              Color(0x00000000),
                            ],
                            stops: [0, lerpDouble(0.88, 0.82, t)!, 1],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: tabHeight,
                      height: 140,
                      child: Opacity(
                        opacity: 1 - t,
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0x00000000), Color(0x99000000)],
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
          if (league != null) ...[
            // Home: header, matchup, switch and legend. They fade as the
            // city card rises, on the sheet's own position.
            _Fading(
              sheet: sheet,
              shownWhenOpen: false,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _labels(league, top + 54 + 118 + 8, tabHeight + 16 + 48 + 8),
                  Positioned(
                    top: top,
                    left: 20,
                    right: 20,
                    child: LeagueHeader(league, onLongPressMark: _debugMenu),
                  ),
                  Positioned(
                    top: top + 54,
                    left: 16,
                    right: 16,
                    child: MatchupCard(
                      league,
                      onTap: () => game.show(GameTab.matchup),
                    ),
                  ),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: tabHeight + 16,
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
            // City card: back and the day of the week.
            _Fading(
              sheet: sheet,
              shownWhenOpen: true,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ..._callouts(game.find(_card)),
                  Positioned(
                    top: top,
                    left: 16,
                    right: 16,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _BackButton(game.closeCity),
                        IgnorePointer(
                          child: WeekPill(
                            'Week ${league.week} · Day ${league.day} of 7',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // The other tabs, above the globe and under the tab bar.
            IgnorePointer(
              ignoring: home,
              child: AnimatedOpacity(
                opacity: home ? 0 : 1,
                duration: quick,
                curve: Curves.easeOut,
                child: _ComingSoon(_page),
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
                child: _TabBar(
                  height: tabHeight,
                  current: game.tab,
                  onChanged: game.show,
                ),
              ),
            ),
            if (card != null) _sheet(league, card, sheetHeight, bottom),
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
              borderRadius: const BorderRadius.all(Radius.circular(999)),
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

  Widget _sheet(League league, RosterCity city, double height, double bottom) {
    final mine = game.isMine(city.name);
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
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: CitySheet.contentHeight,
                child: CitySheet(
                  city: city,
                  team: mine ? league.home : league.away,
                  mine: mine,
                  metric: city.metricFor(game.metric),
                  day: league.day,
                  notice: game.notice,
                  onStart: () => game.setStarting(true),
                  onBench: () => game.setStarting(false),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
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

class _BackButton extends StatelessWidget {
  const _BackButton(this.action);

  final VoidCallback action;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Back',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: action,
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: Ink.card,
          shape: BoxShape.circle,
        ),
        child: const GameIconView(GameIcon.back, color: Ink.text),
      ),
    ),
  );
}

class _PillButton extends StatelessWidget {
  const _PillButton(this.text, this.action);

  final String text;
  final VoidCallback action;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: action,
    child: Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: Ink.teal,
        borderRadius: BorderRadius.all(Radius.circular(999)),
      ),
      child: Text(text, style: nunito(14, 18, weight: 900, color: Ink.bar)),
    ),
  );
}

class _ComingSoon extends StatelessWidget {
  const _ComingSoon(this.tab);

  final GameTab tab;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Ink.ground,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(tab.label, style: nunito(26, 28, weight: 900)),
          const SizedBox(height: 6),
          Text(
            'Coming soon',
            style: nunito(15, 22, weight: 700, color: Ink.soft),
          ),
        ],
      ),
    ),
  );
}

class _TabBar extends StatelessWidget {
  const _TabBar({
    required this.height,
    required this.current,
    required this.onChanged,
  });

  final double height;
  final GameTab current;
  final ValueChanged<GameTab> onChanged;

  static const _icons = {
    GameTab.home: GameIcon.home,
    GameTab.matchup: GameIcon.matchup,
    GameTab.team: GameIcon.team,
    GameTab.cities: GameIcon.cities,
    GameTab.league: GameIcon.league,
  };

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    color: Ink.bar,
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
    alignment: Alignment.topCenter,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                width: 68,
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
