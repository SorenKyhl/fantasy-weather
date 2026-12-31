import 'dart:async';

import 'package:flutter/widgets.dart';

import '../game/design/design.dart';
import '../globe/cast.dart';
import 'feel_look.dart';
import 'feel_moment.dart';
import 'feel_parts.dart';
import 'feel_screens.dart';
import 'feel_sound.dart';

/// What the lab shows: its menu, one board in one look, or one moment.
@immutable
class FeelPage {
  const FeelPage.menu()
    : look = FeelLook.recommended,
      board = null,
      moment = null;
  const FeelPage.board(this.look, FeelBoard this.board) : moment = null;
  const FeelPage.moment(
    FeelMoment this.moment, {
    this.look = FeelLook.recommended,
  }) : board = null;

  /// Reads "board:A:welcome", "moment:launch" or "moment:launch:B".
  factory FeelPage.parse(String text) {
    final parts = text.split(':');
    FeelLook look(int at) => FeelLook.all.firstWhere(
      (look) => parts.length > at && look.letter == parts[at],
      orElse: () => FeelLook.recommended,
    );
    if (parts.length < 2) return const FeelPage.menu();
    return switch (parts.first) {
      'board' => FeelPage.board(
        look(1),
        FeelBoard.values.firstWhere(
          (board) => board.name == parts.last,
          orElse: () => FeelBoard.welcome,
        ),
      ),
      'moment' => FeelPage.moment(
        FeelMoment.values.firstWhere(
          (moment) => moment.name == parts[1],
          orElse: () => FeelMoment.launch,
        ),
        look: look(2),
      ),
      _ => const FeelPage.menu(),
    };
  }

  final FeelLook look;
  final FeelBoard? board;
  final FeelMoment? moment;
}

/// The game-feel lab: three look directions on the same four screens, and
/// the twelve big moments. Look development only. It changes nothing in
/// the game.
class FeelLabView extends StatefulWidget {
  const FeelLabView({
    super.key,
    this.first = const FeelPage.menu(),
    this.bare = false,
    this.reduced,
    this.onClose,
    this.onFrames,
    this.cast,
    this.wait = const Duration(milliseconds: 700),
    this.controlsTop,
  });

  /// Where a free row for the lab's controls is, from the screen's top:
  /// in the lab's door, the row over the shell's "Back to the game"
  /// button. The page then has the whole height under that button. Null
  /// puts the controls at the foot, under the page.
  final double? controlsTop;

  /// The still before a moment's first play.
  final Duration wait;

  /// The live globe's cast, where the globe lies under the lab. A moment
  /// with a 3D take of the mascot then plays over the globe itself.
  final GlobeCast? cast;

  /// The page that is open at the start.
  final FeelPage first;

  /// True for a capture: a page with no lab controls over it.
  final bool bare;

  /// Reduce Motion, where the lab sets it itself. Null follows the phone.
  final bool? reduced;
  final VoidCallback? onClose;
  final void Function(FeelMoment moment, FeelFrames frames)? onFrames;

  @override
  State<FeelLabView> createState() => _FeelLabViewState();
}

class _FeelLabViewState extends State<FeelLabView> {
  late FeelPage _page = widget.first;
  late bool? _reduced = widget.reduced;
  final _stage = GlobalKey<FeelMomentViewState>();
  String _cost = '';

  @override
  void initState() {
    super.initState();
    // The lab's sounds load when the lab opens, and never before.
    unawaited(FeelSound.warm());
  }

  void _open(FeelPage page) => setState(() {
    _page = page;
    _cost = '';
  });

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final reduced = _reduced ?? MediaQuery.disableAnimationsOf(context);
    final Widget body;
    if (page.board case final board?) {
      body = FeelBoardView(look: page.look, board: board);
    } else if (page.moment case final moment?) {
      body = FeelMomentView(
        key: _stage,
        moment: moment,
        look: page.look,
        reduced: reduced,
        mark: widget.bare,
        wait: widget.wait,
        cast: widget.cast,
        onFrames: (frames) {
          widget.onFrames?.call(moment, frames);
          if (mounted) setState(() => _cost = frames.line);
        },
      );
    } else {
      return _menu(context);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        // With the cast, a moment paints its own space: the live globe
        // shows through the moments that have a 3D mascot.
        if (page.moment == null || widget.cast == null)
          const ColoredBox(color: Ink.space),
        _fit(context, body),
        if (!widget.bare) _controls(context, page),
      ],
    );
  }

  /// The pages are drawn for a phone of 400 by 860 points or more. On a
  /// smaller screen the whole page gets smaller, so nothing is cut. With
  /// the lab's controls on, the page ends above them.
  Widget _fit(BuildContext context, Widget page) => LayoutBuilder(
    builder: (context, box) {
      final media = MediaQuery.of(context);
      final inset = media.padding.copyWith(
        bottom:
            media.padding.bottom +
            (widget.bare || widget.controlsTop != null ? 0 : 44),
      );
      // A page needs 400 by 764 points between its insets.
      final scale = [
        1.0,
        box.maxWidth / 400,
        (box.maxHeight - inset.vertical) / 764,
      ].reduce((a, b) => a < b ? a : b);
      return FittedBox(
        child: SizedBox(
          width: box.maxWidth / scale,
          height: box.maxHeight / scale,
          child: MediaQuery(
            data: media.copyWith(padding: inset / scale),
            child: page,
          ),
        ),
      );
    },
  );

  /// Over a page: back to the menu, play again, and what the play cost.
  Widget _controls(BuildContext context, FeelPage page) {
    const look = FeelLook.recommended;
    return Positioned(
      left: 12,
      right: 12,
      top: widget.controlsTop,
      bottom: widget.controlsTop == null
          ? MediaQuery.paddingOf(context).bottom + 4
          : null,
      child: Row(
        children: [
          FeelButton(
            'Lab',
            look: look,
            rank: FeelRank.second,
            height: 36,
            wide: false,
            onTap: () => _open(const FeelPage.menu()),
          ),
          const SizedBox(width: 8),
          if (page.moment != null)
            FeelButton(
              'Again',
              look: look,
              rank: FeelRank.second,
              height: 36,
              wide: false,
              onTap: () => _stage.currentState?.play(),
            ),
          const SizedBox(width: 8),
          // The cost of the play, in two lines at most: on a narrow phone
          // it gets smaller, and it stays in the row.
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => SizedBox(
                height: 36,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: box.maxWidth < 200 ? 200 : box.maxWidth,
                    child: Text(_cost, maxLines: 2, style: Txt.mono),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _menu(BuildContext context) {
    const look = FeelLook.recommended;
    final inset = MediaQuery.paddingOf(context);
    final reduced = _reduced ?? MediaQuery.disableAnimationsOf(context);
    Widget link(String text, VoidCallback onTap, {bool on = false}) => Padding(
      padding: const EdgeInsets.only(right: 8, bottom: 10),
      child: FeelButton(
        text,
        look: look,
        rank: on ? FeelRank.first : FeelRank.second,
        height: 42,
        wide: false,
        onTap: onTap,
      ),
    );
    final list = ListView(
      padding: EdgeInsets.fromLTRB(18, 16, 18, inset.bottom + 24),
      children: [
        Row(
          children: [
            const Expanded(
              child: FeelTitle(['Game feel', 'lab'], look: look, size: 34),
            ),
            if (widget.onClose case final close?)
              FeelButton(
                'Close',
                look: look,
                rank: FeelRank.second,
                height: 42,
                wide: false,
                onTap: close,
              ),
          ],
        ),
        const SizedBox(height: 14),
        // A sound fault is said here, never kept quiet.
        ValueListenableBuilder(
          valueListenable: FeelSound.problem,
          builder: (context, problem, _) => problem == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    problem,
                    style: FeelType.body(look).copyWith(color: look.reward),
                  ),
                ),
        ),
        Wrap(
          children: [
            ValueListenableBuilder(
              valueListenable: FeelSound.on,
              builder: (context, on, _) => link(
                on ? 'Sound on' : 'Sound off',
                () => FeelSound.on.value = !on,
                on: on,
              ),
            ),
            link(
              reduced ? 'Reduce Motion on' : 'Reduce Motion off',
              () => setState(() => _reduced = !reduced),
              on: reduced,
            ),
          ],
        ),
        for (final direction in FeelLook.all) ...[
          const SizedBox(height: 12),
          Text(
            '${direction.letter}. ${direction.name}',
            style: FeelType.name(look),
          ),
          const SizedBox(height: 4),
          Text(direction.rule, style: FeelType.body(look)),
          const SizedBox(height: 10),
          Wrap(
            children: [
              for (final board in FeelBoard.values)
                link(
                  board.title,
                  () => _open(FeelPage.board(direction, board)),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        Text('The big moments', style: FeelType.name(look)),
        const SizedBox(height: 10),
        for (final moment in FeelMoment.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: FeelPanel(
              look: look,
              well: true,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(moment.title, style: FeelType.name(look)),
                  const SizedBox(height: 2),
                  Text(moment.effect, style: FeelType.body(look)),
                  const SizedBox(height: 8),
                  Wrap(
                    children: [
                      for (final direction in FeelLook.all)
                        link(
                          'Play in ${direction.letter}',
                          () => _open(FeelPage.moment(moment, look: direction)),
                          on: direction == FeelLook.recommended,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
    // The list starts under the top inset and is cut there: a row never
    // scrolls under what stands in the inset.
    return ColoredBox(
      color: look.ground,
      child: Padding(
        padding: EdgeInsets.only(top: inset.top),
        child: ClipRect(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: list,
          ),
        ),
      ),
    );
  }
}
