import 'dart:async';
import 'dart:ui';

import 'package:flutter/widgets.dart';

import 'design/design.dart';
import 'game_controller.dart';
import 'label_layer.dart';
import 'model.dart';
import 'week_picker.dart';

/// This week above the live globe: the score bar, the rows in their glass
/// sheet, the week menu, the app's guess, and the caption of a duel. Every
/// touch that lands on none of them falls through to the globe.
class WeekLayer extends StatefulWidget {
  const WeekLayer({
    super.key,
    required this.game,
    required this.league,
    required this.top,
    required this.tabHeight,
    required this.size,
    required this.reduced,
    required this.onRows,
  });

  final GameController game;

  /// The week that shows: the week in play, or one that ended.
  final League league;

  /// Where the header starts, and the height of the tab bar.
  final double top, tabHeight;
  final Size size;
  final bool reduced;

  /// The height of the rows sheet when it comes to rest, so the globe can
  /// keep its cities clear of it.
  final ValueChanged<double> onRows;

  @override
  State<WeekLayer> createState() => WeekLayerState();
}

class WeekLayerState extends State<WeekLayer> with TickerProviderStateMixin {
  final rows = DraggableScrollableController();

  // 0 with the list of rows, 1 with the caption of a duel.
  late final _duel = AnimationController(vsync: this, duration: Motion.week);

  // Where the tapped row was, so the caption starts its move there.
  Rect? _duelFrom;
  double _swipe = 0, _pull = 0;

  // The rows sheet moves: a finger drags it, or it goes to a rest height.
  late final _watch = createTicker(_watchRows);
  int _fingers = 0, _stillFrames = 0;
  double _seen = 0;
  Duration _since = Duration.zero;

  void _rowsMoved() {
    if (_watch.isActive) return;
    _seen = _rowsShown;
    _since = Duration.zero;
    _stillFrames = 0;
    widget.game.sheetMoves(#rows, true);
    unawaited(_watch.start());
  }

  // Still means: no finger on the sheet, and the same height for a moment
  // and for some frames (a spring to a rest height starts a frame late).
  void _watchRows(Duration now) {
    if (_rowsShown != _seen || _fingers > 0) {
      _seen = _rowsShown;
      _since = now;
      _stillFrames = 0;
    } else if (++_stillFrames > 2 && now - _since >= Motion.quick) {
      _watch.stop();
      widget.game.sheetMoves(#rows, false);
    }
  }

  void _duelMoves(AnimationStatus status) =>
      widget.game.sheetMoves(#duel, status.isAnimating);

  @override
  void initState() {
    super.initState();
    _duel.addStatusListener(_duelMoves);
  }

  /// How much of the rows sheet shows, in points.
  double get _rowsShown => rows.isAttached ? rows.pixels : WeekRows.tall;

  @override
  void didUpdateWidget(WeekLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The caption follows the duel, from wherever the move is.
    final target = widget.game.duel == null ? 0.0 : 1.0;
    if (_duel.value != target && !_duel.isAnimating ||
        _duel.isAnimating &&
            (_duel.status == AnimationStatus.forward) != (target == 1)) {
      unawaited(_duel.animateTo(target, curve: Motion.ease));
    }
  }

  @override
  void dispose() {
    rows.dispose();
    _duel.dispose();
    _watch.dispose();
    widget.game
      ..sheetMoves(#rows, false)
      ..sheetMoves(#duel, false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game, league = widget.league;
    final top = widget.top, tabHeight = widget.tabHeight;
    final block = top + ScoreBar.height;
    // What a duel leaves to the globe: from the header to the caption.
    game.duelInsets = (block, tabHeight + WeekRows.caption);
    // The sheet's height as it shows: the rows, or on the way to a caption.
    double shown() => lerpDouble(_rowsShown, WeekRows.caption, _duel.value)!;
    final moving = Listenable.merge([rows, _duel]);
    return Stack(
      fit: StackFit.expand,
      children: [
        // No labels while two cities stand alone.
        AnimatedBuilder(
          animation: moving,
          builder: (context, _) => IgnorePointer(
            ignoring: _duel.value > 0,
            child: Opacity(
              opacity: 1 - _duel.value,
              child: LabelLayer(
                game: game,
                league: league,
                clearTop: block + Sizes.labelsClear,
                clearBottom: tabHeight + _rowsShown + Space.s12,
                reduced: widget.reduced,
              ),
            ),
          ),
        ),
        // The sheet casts a soft shadow up onto the globe, round its own
        // corners.
        AnimatedBuilder(
          animation: moving,
          builder: (context, child) => Positioned(
            left: 0,
            right: 0,
            bottom: tabHeight,
            height: shown() + Effects.sheetShadowReach,
            child: child!,
          ),
          child: const IgnorePointer(
            child: CustomPaint(painter: SheetShadow()),
          ),
        ),
        // The rows lower and fade as a duel opens.
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          bottom: tabHeight,
          child: AnimatedBuilder(
            animation: moving,
            builder: (context, child) => IgnorePointer(
              ignoring: _duel.value > 0,
              child: Transform.translate(
                offset: Offset(0, _rowsShown - shown()),
                child: Opacity(opacity: 1 - _duel.value, child: child),
              ),
            ),
            child: NotificationListener<DraggableScrollableNotification>(
              onNotification: (_) {
                widget.onRows(_rowsShown);
                _rowsMoved();
                return false;
              },
              child: Listener(
                onPointerDown: (_) => _fingers++,
                onPointerUp: (_) => _fingers--,
                onPointerCancel: (_) => _fingers--,
                child: LayoutBuilder(
                  builder: (context, box) => DraggableScrollableSheet(
                    controller: rows,
                    minChildSize: WeekRows.short / box.maxHeight,
                    maxChildSize: WeekRows.tall / box.maxHeight,
                    initialChildSize: WeekRows.tall / box.maxHeight,
                    snap: true,
                    builder: (context, scroll) => WeekRows(
                      league: league,
                      scroll: scroll,
                      onCity: game.openCity,
                      onPair: (row, at) {
                        // With Reduce Motion the caption does not travel.
                        _duelFrom = widget.reduced ? null : at;
                        game.openDuel(row);
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        _caption(league, tabHeight),
        Positioned(
          top: top,
          left: Space.screen,
          right: Space.screen,
          child: ScoreBar(
            mine: league.home.score,
            theirs: league.away.score,
            opponent: league.away.name,
            // The app guesses only about a week that is still in play.
            onTapScores: league.live ? game.toggleGuess : null,
            center: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (league.past) ...[
                  ChipButton(
                    'Now',
                    label: 'Week ${game.league!.week}, now',
                    accent: true,
                    onTap: () => game.selectWeek(game.league!.week),
                  ),
                  const Gap.w(Space.s6),
                ],
                SystemMenu(
                  system: game.globe.systemMenus,
                  label: 'Week ${league.week}, choose a week',
                  entries: weekEntries(game.league!, league.week),
                  onSelected: game.selectWeek,
                  onOpened: () => game.toggleGuess(false),
                  child: ChipButton(
                    'Week ${league.week}',
                    label: 'Week ${league.week}, choose a week',
                    menu: true,
                    onTap: () => game.setWeekMenu(!game.weekMenu),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          top: block + Space.s6,
          left: Space.s6,
          child: AnimatedBuilder(
            animation: _duel,
            builder: (context, child) => IgnorePointer(
              ignoring: _duel.value > 0,
              child: Opacity(opacity: 1 - _duel.value, child: child),
            ),
            child: RoundButton(
              GameIcon.expand,
              label: 'Globe',
              size: Sizes.floatingButton,
              color: Ink.floating,
              onTap: () => game.setFullGlobe(true),
            ),
          ),
        ),
        if (game.guessOpen) ...[
          // A tap anywhere closes the guess.
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => game.toggleGuess(false),
            child: const ColoredBox(color: Ink.scrim),
          ),
          Positioned(
            top: block - Space.s6,
            left: Space.screen,
            right: Space.screen,
            child: IgnorePointer(child: GuessCard(league)),
          ),
        ],
        if (game.weekMenu) ...[
          // A tap anywhere else closes the menu, as the system menu does.
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => game.setWeekMenu(false),
          ),
          // Under the chip, in the centre.
          Positioned(
            top: top + ScoreBar.line + Space.s4,
            left: Space.screen,
            right: Space.screen,
            child: Center(
              child: WeekMenu(
                entries: weekEntries(game.league!, league.week),
                onSelected: game.selectWeek,
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// The caption of a duel: one row in a one-row sheet. The row moves there
  /// from where it was tapped. A swipe to the side shows the next pair, a
  /// pull up or a tap on the scores goes back to the list, and a name opens
  /// its city.
  Widget _caption(League league, double tabHeight) {
    final game = widget.game;
    return Positioned(
      left: 0,
      right: 0,
      bottom: tabHeight,
      height: WeekRows.caption,
      child: AnimatedBuilder(
        animation: _duel,
        builder: (context, _) {
          final t = _duel.value;
          final at = game.duel;
          if (t == 0 || at == null && !_duel.isAnimating) {
            return const SizedBox.shrink();
          }
          final rest = widget.size.height - tabHeight - WeekRow.height;
          final from = _duelFrom?.top ?? rest;
          final row = at == null || at >= league.rows.length
              ? null
              : league.rows[at];
          return GestureDetector(
            key: const ValueKey('duel-caption'),
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) => _swipe = 0,
            onHorizontalDragUpdate: (drag) => _swipe += drag.delta.dx,
            onHorizontalDragEnd: (drag) {
              final speed = drag.primaryVelocity ?? 0;
              if (_swipe.abs() > Sizes.swipe || speed.abs() > Sizes.fling) {
                game.stepDuel(_swipe + speed / Sizes.fling < 0 ? 1 : -1);
              }
            },
            onVerticalDragStart: (_) => _pull = 0,
            onVerticalDragUpdate: (drag) => _pull += drag.delta.dy,
            onVerticalDragEnd: (drag) {
              if (_pull < -Sizes.swipe ||
                  (drag.primaryVelocity ?? 0) < -Sizes.fling) {
                game.closeDuel();
              }
            },
            child: Stack(
              clipBehavior: Clip.none,
              fit: StackFit.expand,
              children: [
                Opacity(
                  opacity: t,
                  child: const Glass(
                    tint: Ink.glassSheet,
                    corners: Corners.sheetTop,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Grabber(),
                    ),
                  ),
                ),
                if (row != null)
                  Positioned(
                    left: Space.screen,
                    right: Space.screen,
                    top: Grabber.height + (from - rest) * (1 - t),
                    child: AnimatedSwitcher(
                      duration: Motion.unless(widget.reduced, Motion.quick),
                      child: WeekRow(
                        key: ValueKey((league.week, at)),
                        mine: row.$1,
                        theirs: row.$2,
                        started: true,
                        first: true,
                        onCity: game.openCity,
                        onScores: game.closeDuel,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
