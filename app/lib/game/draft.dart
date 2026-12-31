import 'dart:async';

import 'package:flutter/widgets.dart';

import '../globe/cast.dart';
import 'backend/session.dart';
import 'design/design.dart';
import 'game_controller.dart';
import 'model.dart';

/// Before the season: the teams pick eight cities each, in turn. No tab bar.
/// The other teams take the best city left, by its usual points.
class PickPage extends StatefulWidget {
  const PickPage({super.key, required this.game, required this.padding});

  final GameController game;
  final EdgeInsets padding;

  @override
  State<PickPage> createState() => _PickPageState();
}

class _PickPageState extends State<PickPage> {
  static const _need = 8;
  final _mine = <String>[];
  final _taken = <String>{};
  String? _selected;

  /// The team that picks now. Null on my turn.
  String? _choosing;
  Timer? _turn;

  League get _league => widget.game.league!;

  List<CityInfo> get _left => [
    for (final city in _league.cities.values)
      if (!_taken.contains(city.name) && city.usual != null) city,
  ]..sort((a, b) => b.usual!.compareTo(a.usual!));

  @override
  void dispose() {
    _turn?.cancel();
    super.dispose();
  }

  void _pick() {
    final name = _selected;
    if (name == null) return;
    setState(() {
      _mine.add(name);
      _taken.add(name);
      _selected = null;
    });
    if (_mine.length < _need) _others(0);
  }

  /// Each other team takes a city, one after the other.
  void _others(int at) {
    final teams = [
      for (final row in _league.table)
        if (row.id != _league.you) row.name,
    ];
    if (at >= teams.length) {
      setState(() => _choosing = null);
      return;
    }
    setState(() => _choosing = teams[at]);
    _turn = Timer(Motion.draftTurn, () {
      if (!mounted) return;
      final left = _left;
      if (left.isNotEmpty) _taken.add(left.first.name);
      _others(at + 1);
    });
  }

  @override
  Widget build(BuildContext context) => DraftPage(
    padding: widget.padding,
    mine: _mine,
    left: _mine.length == _need
        ? [for (final name in _mine) _league.cities[name]!]
        : _left,
    choosing: _choosing,
    onPick: _pick,
    onDone: widget.game.back,
    selected: _selected,
    onSelect: (name) => setState(() => _selected = name),
  );
}

/// The draft as one screen: whose turn it is, my picks so far, the cities
/// that are left, and the one button that picks. The sample draft and a
/// league's draft both show it.
class DraftPage extends StatelessWidget {
  const DraftPage({
    super.key,
    required this.padding,
    required this.mine,
    required this.left,
    required this.choosing,
    required this.selected,
    required this.onSelect,
    required this.onPick,
    required this.onDone,
    this.wait,
  });

  final EdgeInsets padding;

  /// My picks so far, by name, in order.
  final List<String> mine;

  /// The cities that can still be picked. At the end: my own eight.
  final List<CityInfo> left;

  /// The team that picks now. Null on my turn.
  final String? choosing;

  /// "You pick in 2 turns." while another team picks.
  final String? wait;
  final String? selected;
  final ValueChanged<String> onSelect;
  final VoidCallback onPick, onDone;

  static const _need = 8;

  @override
  Widget build(BuildContext context) {
    final done = mine.length == _need;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: padding.top),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.screen),
          child: TitleRow(
            done
                ? 'Your 8 cities'
                : choosing == null
                ? 'Your turn'
                : '$choosing is picking…',
            quiet: choosing != null,
            trailing: done
                ? null
                : CapsPill('Pick ${mine.length + 1} of $_need', accent: true),
          ),
        ),
        SizedBox(
          height: Sizes.strip,
          child: ListView(
            scrollDirection: Axis.horizontal,
            reverse: mine.length > 2,
            padding: const EdgeInsets.symmetric(
              horizontal: Space.s16,
              vertical: Space.s10,
            ),
            children: () {
              final strip = <Widget>[
                for (final name in mine)
                  Padding(
                    padding: const EdgeInsets.only(right: Space.s6),
                    child: PickChip(name),
                  ),
                for (var n = mine.length + 1; n <= _need; n++)
                  Padding(
                    padding: const EdgeInsets.only(right: Space.s6),
                    child: Center(
                      child: PickSlot(n, next: n == mine.length + 1),
                    ),
                  ),
              ];
              return mine.length > 2 ? strip.reversed.toList() : strip;
            }(),
          ),
        ),
        if (!done)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.screen,
              Space.s4,
              Space.screen,
              0,
            ),
            child: GroupTitle(wait ?? 'Cities left', 'Usually, a week'),
          ),
        Expanded(
          child: IgnorePointer(
            ignoring: choosing != null || done,
            child: AnimatedOpacity(
              opacity: choosing == null ? 1 : 0.45,
              duration: Motion.dim,
              child: ListView(
                key: const ValueKey('cities-left'),
                padding: const EdgeInsets.symmetric(horizontal: Space.s16),
                children: [
                  for (final city in left)
                    PickRow(
                      city: city,
                      selected: city.name == selected,
                      onTap: () => onSelect(city.name),
                    ),
                ],
              ),
            ),
          ),
        ),
        BottomBar(
          inset: padding.bottom,
          child: done
              ? PillButton('Done', id: 'draft.done', onTap: onDone)
              : Opacity(
                  opacity: selected == null ? 0.4 : 1,
                  child: PillButton(
                    selected == null ? 'Pick a city' : 'Pick $selected',
                    id: 'draft.pick',
                    haptic: Haptic.confirm,
                    onTap: selected == null ? null : onPick,
                  ),
                ),
        ),
      ],
    );
  }
}

/// A league's draft: the same board as the sample draft, with the turns
/// and the picks of the league itself.
class LeagueDraftPage extends StatefulWidget {
  const LeagueDraftPage({
    super.key,
    required this.session,
    required this.padding,
  });

  final Session session;
  final EdgeInsets padding;

  @override
  State<LeagueDraftPage> createState() => _LeagueDraftPageState();
}

class _LeagueDraftPageState extends State<LeagueDraftPage> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final turn = session.turn;
    final wait = session.turnsUntilMine;
    return ColoredBox(
      color: Ink.ground,
      child: DraftPage(
        padding: widget.padding,
        mine: [for (final city in session.myPicks) session.cityName(city)],
        left: session.freeCities,
        choosing: session.myTurn ? null : turn?.data['name'] as String? ?? '',
        wait: session.myTurn || wait == null
            ? session.failure?.userMessage
            : 'You pick in $wait ${wait == 1 ? 'turn' : 'turns'}.',
        selected: _selected,
        onSelect: (name) => setState(() => _selected = name),
        onPick: () {
          final name = _selected;
          if (name == null || session.busy) return;
          // The choice stays when the pick fails, for one more try.
          unawaited(
            session.pick(session.cityId(name)).then((_) {
              if (mounted && session.failure == null) {
                setState(() => _selected = null);
              }
            }),
          );
        },
        // The season opens by itself when the last team has its eight.
        onDone: () {},
      ),
    );
  }
}

/// One time, when the draft ends: the mascot cheers over the globe, the
/// eight cities stand in a row, and one button goes to the lineup.
class DraftDonePage extends StatelessWidget {
  const DraftDonePage({
    super.key,
    required this.cities,
    required this.deadline,
    required this.onChoose,
    this.cast,
    this.live = false,
  });

  /// True where the cast can play an authored take: the eight toys line
  /// up over the globe, one after the other. Else their pictures stand in
  /// the sheet.
  final bool live;

  /// My eight cities, by name.
  final List<String> cities;

  /// "Mon 12 PM".
  final String deadline;
  final VoidCallback onChoose;
  final GlobeCast? cast;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const Spacer(),
      LiveMascot(
        cast: cast,
        clip: CastClip.landing,
        cue: live ? Cues.cheerBig : null,
        size: live
            ? Sizes.take(MediaQuery.sizeOf(context).width)
            : Sizes.mascot,
      ),
      if (live && cast != null)
        Padding(
          padding: const EdgeInsets.only(top: Space.s4, bottom: Space.s10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final (i, city) in cities.indexed)
                SizedBox(
                  width: Cues.linePitch(MediaQuery.sizeOf(context).width),
                  child: Center(
                    child: LiveToy(
                      city,
                      cast: cast,
                      cue: Cues.lineUp,
                      wait: Cues.stagger * i,
                      size:
                          Cues.linePitch(MediaQuery.sizeOf(context).width) -
                          Space.s4,
                    ),
                  ),
                ),
            ],
          ),
        ),
      SheetSurface(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            Space.s24,
            Space.s24,
            Space.s24,
            MediaQuery.paddingOf(context).bottom + Space.s16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Headline(['You have', '${cities.length} cities.'], center: true),
              const Gap.h(Space.s14),
              if (!live || cast == null) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final city in cities) CityToy(city, size: Space.s36),
                  ],
                ),
                const Gap.h(Space.s14),
              ],
              Text(
                'Choose the 7 that count by $deadline.',
                textAlign: TextAlign.center,
                style: Txt.body.tint(Ink.soft),
              ),
              const Gap.h(Space.s20),
              PillButton(
                'Choose my 7',
                id: 'draft_done.choose',
                onTap: onChoose,
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
