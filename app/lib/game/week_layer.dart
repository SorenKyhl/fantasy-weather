import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import 'design/design.dart';
import 'game_controller.dart';
import 'label_layer.dart';
import 'model.dart';
import 'sheet_motion.dart';
import 'week_picker.dart';

/// This week above the live globe: the score bar, the rows in their glass
/// sheet, the weather filter that shows when the sheet is down, the week
/// menu, the app's guess, and the caption of a duel. Every touch that lands
/// on none of them falls through to the globe.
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

  /// The rest height that the rows sheet goes to, so the globe can keep
  /// its cities clear of it.
  final ValueChanged<double> onRows;

  @override
  State<WeekLayer> createState() => WeekLayerState();
}

class WeekLayerState extends State<WeekLayer> with TickerProviderStateMixin {
  /// The rows sheet: a sheet with detents, as iOS has them. It rests at its
  /// handle alone, at two rows, at five, and at all of them where the
  /// screen has the room.
  late final rows =
      SheetMotion(
          this,
          detents: const [WeekRows.handle, WeekRows.short, WeekRows.tall],
          at: WeekRows.tall,
        )
        ..onActive = ((active) => widget.game.sheetMoves(#rows, active))
        ..onTarget = ((height, fromFinger) {
          widget.onRows(height);
          // Only what a person did: a drag, or a tap on the handle. Not a
          // week with another count of rows.
          final by = fromFinger ? 'drag' : _restBy;
          _restBy = null;
          if (by != null) {
            widget.game.sheetRests(
              _detentName(height),
              from: _detentName(_restFrom),
              by: by,
            );
          }
          _restFrom = height;
        });
  final _list = ScrollController();
  late final _drag = SheetDrag(rows, _list);

  // 0 with the list of rows, 1 with the caption of a duel.
  late final _duel = AnimationController(vsync: this, duration: Motion.week);

  // 0 without the app's guess, 1 with it. A spring moves it, so a tap in
  // the middle of the move turns it round with no step.
  late final _guess = AnimationController(vsync: this);
  bool _guessOn = false;

  // Where the guess points: the centre of the tapped score, from the left
  // edge of the card.
  double _guessAt = Space.s36;

  // Where the tapped row was, so the caption starts its move there.
  Rect? _duelFrom;
  double _swipe = 0, _pull = 0;

  // What the last drag of the caption did, for its record.
  String _did = 'none';

  // The rows sheet: where it rested before, and what asked for the next
  // rest when it was not a finger.
  double _restFrom = WeekRows.tall;
  String? _restBy;

  static String _detentName(double height) => height == WeekRows.handle
      ? 'handle'
      : height == WeekRows.short
      ? 'short'
      : height == WeekRows.tall
      ? 'tall'
      : 'full';

  void _duelMoves(AnimationStatus status) =>
      widget.game.sheetMoves(#duel, status.isAnimating);

  @override
  void initState() {
    super.initState();
    _duel.addStatusListener(_duelMoves);
    _fit(first: true);
  }

  double get _block => widget.top + ScoreBar.height;

  // False until the sheet got its rest heights from a real screen size.
  bool _placed = false;

  // The rest heights that this screen has room for. A screen with no size
  // yet (the first layout of a launch can have none) decides nothing: a
  // choice made there would leave the sheet at two rows.
  void _fit({bool first = false}) {
    if (widget.size.isEmpty) return;
    final room =
        widget.size.height - _block - Sizes.labelsClear - widget.tabHeight;
    final full = math.min(WeekRows.full(widget.league.rows.length), room);
    final detents = [
      WeekRows.handle,
      WeekRows.short,
      if (room >= WeekRows.tall) WeekRows.tall,
      if (full > WeekRows.tall) full,
    ];
    if (_placed && rows.hasDetents(detents)) return;
    final start = !_placed;
    _placed = true;
    // The first real size: the sheet starts on five rows, with no move.
    void place() {
      rows.setDetents(detents, animate: !start && !widget.reduced);
      if (start) rows.rest(WeekRows.tall, animate: false);
    }

    if (first) return place();
    // After this build, not in it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) place();
    });
  }

  @override
  void didUpdateWidget(WeekLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _fit();
    // The caption follows the duel, from wherever the move is.
    final target = widget.game.duel == null ? 0.0 : 1.0;
    if (_duel.value != target && !_duel.isAnimating ||
        _duel.isAnimating &&
            (_duel.status == AnimationStatus.forward) != (target == 1)) {
      unawaited(_duel.animateTo(target, curve: Motion.ease));
    }
    final guess = widget.game.guessOpen;
    if (guess != _guessOn) {
      _guessOn = guess;
      unawaited(
        _guess.animateWith(
          SpringSimulation(
            Motion.pop,
            _guess.value,
            guess ? 1 : 0,
            _guess.velocity,
            // Exactly open, and exactly gone.
            snapToEnd: true,
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    rows.dispose();
    _list.dispose();
    _duel.dispose();
    _guess.dispose();
    widget.game.sheetMoves(#duel, false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game, league = widget.league;
    final top = widget.top, tabHeight = widget.tabHeight;
    final block = _block;
    final at = rows.position;
    // What a duel leaves to the globe: from the header to the caption.
    game.duelInsets = (block, tabHeight + WeekRows.caption);
    // The sheet's height as it shows: the rows, or on the way to a caption.
    double shown() => lerpDouble(at.value, WeekRows.caption, _duel.value)!;
    final moving = Listenable.merge([at, _duel]);
    // 1 with the sheet down at its handle, 0 from two rows up.
    double down() =>
        1 -
        ((at.value - WeekRows.handle) / (WeekRows.short - WeekRows.handle))
            .clamp(0.0, 1.0);
    final weekLabel = 'Week ${league.week}, choose a week';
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
                clearBottom:
                    tabHeight +
                    at.value +
                    Space.s12 +
                    down() * Sizes.filterClear,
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
        // The rows sheet. A drag anywhere on it moves all of it. It gets
        // lower and fades as a duel opens.
        AnimatedBuilder(
          animation: moving,
          builder: (context, child) => Positioned(
            left: 0,
            right: 0,
            bottom: tabHeight,
            height: shown(),
            child: IgnorePointer(
              ignoring: _duel.value > 0,
              child: Opacity(
                opacity: 1 - _duel.value,
                child: ClipRect(
                  // The content keeps the height of the highest detent, so
                  // it lays out once. Past it, the sheet itself gets longer.
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: math.max(rows.top, at.value),
                    maxHeight: math.max(rows.top, at.value),
                    child: child,
                  ),
                ),
              ),
            ),
          ),
          child: Drag(
            key: const ValueKey('rows-sheet'),
            id: 'week.rows_sheet',
            onDown: _drag.down,
            onVertical: _drag.update,
            onVerticalEnd: (speed) => _drag.up(speed, animate: !widget.reduced),
            outcome: () => _detentName(rows.target),
            child: WeekRows(
              league: league,
              scroll: _list,
              physics: const SheetListPhysics(),
              onCity: game.openCity,
              onHandle: () {
                _restBy = 'handle';
                rows.rest(
                  rows.target == WeekRows.handle
                      ? WeekRows.tall
                      : WeekRows.handle,
                  animate: !widget.reduced,
                );
              },
              onPair: (row, at) {
                // With Reduce Motion the caption does not travel.
                _duelFrom = widget.reduced ? null : at;
                game.openDuel(row);
              },
            ),
          ),
        ),
        _caption(league, tabHeight),
        // The weather filter, over the globe: only with the sheet down at
        // its handle.
        AnimatedBuilder(
          animation: moving,
          builder: (context, child) {
            final shown = down() * (1 - _duel.value);
            return shown <= 0
                ? const SizedBox.shrink()
                : Positioned(
                    left: Space.screen,
                    right: Space.screen,
                    bottom: tabHeight + WeekRows.handle + Space.s12,
                    child: IgnorePointer(
                      ignoring: shown < 1,
                      child: Opacity(opacity: shown, child: child),
                    ),
                  );
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IgnorePointer(child: BarLegend(game.filter, across: true)),
              const Gap.h(Space.s10),
              MetricSwitch(metric: game.filter, onChanged: game.setFilter),
            ],
          ),
        ),
        // Behind the guess, under the scores: a tap anywhere else closes
        // it, and a tap on the other score moves it there.
        AnimatedBuilder(
          animation: _guess,
          builder: (context, child) => _guess.value <= 0 && !game.guessOpen
              ? const SizedBox.shrink()
              : IgnorePointer(
                  ignoring: !game.guessOpen,
                  child: Opacity(
                    opacity: _guess.value.clamp(0, 1),
                    child: child,
                  ),
                ),
          child: Scrim(
            id: 'week.guess_scrim',
            onTap: () => game.toggleGuess(false, 'scrim'),
          ),
        ),
        Positioned(
          top: top,
          left: Space.screen,
          right: Space.screen,
          child: ScoreBar(
            mine: league.home.score,
            theirs: league.away.score,
            opponent: league.away.name,
            pair: switch (game.duel) {
              final at? when at < league.rows.length => (
                league.rows[at].$1.scored?.points ?? 0,
                league.rows[at].$2.scored?.points ?? 0,
              ),
              _ => null,
            },
            // A week that ended has a winner, unless it was a tie.
            winner: !league.past || league.margin.abs() < 0.05
                ? null
                : league.margin > 0,
            // The app guesses only about a week that is still in play.
            onTapScores: league.projects
                ? (mine, number) {
                    _guessAt = number.center.dx - Space.screen;
                    game.showGuess(mine);
                  }
                : null,
            // The way back to the week in play is the first line of the
            // menu. The chip's text is teal while another week shows.
            center: SystemMenu(
              system: game.globe.systemMenus,
              label: weekLabel,
              entries: weekEntries(game.league!, league.week),
              onSelected: game.selectWeek,
              onClosed: game.weekMenuClosed,
              onOpened: () {
                game.weekMenuOpened();
                game.toggleGuess(false, 'week_menu');
              },
              child: ChipButton(
                'Week ${league.week}',
                id: 'week.week_chip',
                label: weekLabel,
                menu: true,
                accent: league.past,
                onTap: () => game.setWeekMenu(!game.weekMenu),
              ),
            ),
          ),
        ),
        AnimatedBuilder(
          animation: _guess,
          builder: (context, _) => _guess.value <= 0 && !game.guessOpen
              ? const SizedBox.shrink()
              : Positioned(
                  top: block - Space.s6,
                  left: Space.screen,
                  right: Space.screen,
                  child: IgnorePointer(
                    child: GuessCard(league, caret: _guessAt, shown: _guess),
                  ),
                ),
        ),
        if (game.weekMenu) ...[
          // A tap anywhere else closes the menu, as the system menu does.
          Tap(
            id: 'week_menu.outside',
            onTap: () => game.setWeekMenu(false),
            child: const SizedBox.expand(),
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
          return Drag(
            key: const ValueKey('duel-caption'),
            id: 'duel.caption',
            onHorizontal: (dx) => _swipe += dx,
            onHorizontalEnd: (speed) {
              _did = 'none';
              if (_swipe.abs() > Sizes.swipe || speed.abs() > Sizes.fling) {
                final step = _swipe + speed / Sizes.fling < 0 ? 1 : -1;
                _did = step > 0 ? 'next' : 'previous';
                game.stepDuel(step);
              }
              _swipe = 0;
            },
            onVertical: (dy) => _pull += dy,
            onVerticalEnd: (speed) {
              _did = 'none';
              if (_pull < -Sizes.swipe || speed < -Sizes.fling) {
                _did = 'closed';
                game.closeDuel(by: 'pull');
              }
              _pull = 0;
            },
            outcome: () => _did,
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
                        onCity: (name) => game.openCity(name, from: 'duel'),
                        onScores: () => game.closeDuel(by: 'scores'),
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
