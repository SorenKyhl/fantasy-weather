import 'package:flutter/widgets.dart';

import 'design/design.dart';
import 'format.dart';
import 'game_controller.dart';
import 'model.dart';

/// Next week's lineup: the one place where it changes.
class MyCitiesPage extends StatelessWidget {
  const MyCitiesPage({super.key, required this.game, required this.padding});

  final GameController game;
  final EdgeInsets padding;

  /// "Miami in, Denver out", or how many places change.
  static String describe(League league, Map<String, Slot> best) {
    final now = league.next;
    final ins = [
      for (final e in best.entries)
        if (e.value.starts && !now[e.key]!.starts) e.key,
    ];
    final outs = [
      for (final e in best.entries)
        if (!e.value.starts && now[e.key]!.starts) e.key,
    ];
    if (ins.isNotEmpty) return '${ins.join(', ')} in, ${outs.join(', ')} out';
    final moved = best.entries.where((e) => now[e.key] != e.value).length;
    return '$moved cities change places';
  }

  @override
  Widget build(BuildContext context) {
    final league = game.league!;
    final lineup = league.lineup;
    final best = game.best;
    final counts = [
      for (final row in lineup)
        if (row.$2.starts) row,
    ];
    final sits = [
      for (final row in lineup)
        if (!row.$2.starts) row,
    ];
    // A city keeps its row when the lineup changes: the row slides to its
    // new place.
    Widget row((String, Slot) entry) => Moves(
      key: ValueKey(entry.$1),
      child: CityRow(
        name: entry.$1,
        slot: entry.$2,
        hint: league.hint(entry.$1),
        guess: league.guess(entry.$1),
        picked: game.picked == entry.$1,
        onTap: () => game.pick(entry.$1),
      ),
    );
    // The list starts under the top inset: a row that scrolls up goes out
    // of sight there, not behind the system's status bar.
    return Padding(
      padding: EdgeInsets.only(top: padding.top),
      child: ListView(
        padding: padding.copyWith(top: 0),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.s24),
            child: ScreenTitle(
              'Next week',
              note: 'Choose by ${deadlineLabel(league.deadline)}',
              saved: game.saved,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(
              left: Space.screen,
              top: Space.s6,
              right: Space.screen,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // A banner and a notice grow into the list and make their
                // own room: the rows under them move, they do not jump.
                Appear(
                  child: switch ((game.swapped, best)) {
                    (final swap?, _) => ActionBanner(
                      key: const ValueKey('undo'),
                      id: 'cities.undo',
                      text: swap,
                      action: 'Undo',
                      primary: false,
                      onTap: game.undo,
                    ),
                    (_, final best?) => ActionBanner(
                      key: const ValueKey('best'),
                      id: 'cities.use_best',
                      lead: 'Best lineup: ',
                      text: describe(league, best),
                      action: 'Use it',
                      onTap: game.useBest,
                    ),
                    _ => null,
                  },
                ),
                Appear(
                  child: switch (game.notice) {
                    final notice? => NoticeLine(key: ValueKey(notice), notice),
                    null => null,
                  },
                ),
                const Gap.h(Space.s12),
                GroupTitle('Counts next week (${counts.length})', 'Projected'),
                for (final entry in counts) row(entry),
                const Gap.h(Space.s8),
                GroupTitle('Sits out (${sits.length})', null),
                for (final entry in sits) row(entry),
                const Gap.h(Space.s8),
                LinkRow(
                  id: 'cities.free',
                  label: 'Free cities',
                  onTap: () => game.open(GamePage.free),
                  child: Text(
                    'Free cities (${game.free.length})',
                    style: Txt.body,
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

/// The cities no team holds, the forecast's best first.
class FreeCitiesPage extends StatelessWidget {
  const FreeCitiesPage({super.key, required this.game, required this.padding});

  final GameController game;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final league = game.league!;
    final free = game.free;
    return SubPage(
      title: 'Free cities (${free.length})',
      onBack: game.back,
      padding: padding,
      link: (
        'See all ${league.cities.length} cities',
        () => game.open(GamePage.all),
      ),
      children: [
        if (free.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Space.s24),
            child: Text(
              'No free cities',
              textAlign: TextAlign.center,
              style: Txt.body.tint(Ink.soft),
            ),
          )
        else
          const Padding(
            padding: EdgeInsets.only(
              right: FreeRow.actionWidth,
              bottom: Space.s8,
            ),
            child: Align(
              alignment: Alignment.centerRight,
              child: ColumnLabel('Projected'),
            ),
          ),
        for (final city in free)
          FreeRow(
            name: city.name,
            line: league.hint(city.name, Slot.flex)?.text,
            guess: city.guess(Slot.flex),
            onAdd: () => game.startSwap(city.name),
          ),
      ],
    );
  }
}

/// Every city in the league and who holds it.
class AllCitiesPage extends StatelessWidget {
  const AllCitiesPage({super.key, required this.game, required this.padding});

  final GameController game;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final league = game.league!;
    final free = {for (final city in game.free) city.name};
    final cities = league.cities.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return SubPage(
      title: 'All cities (${cities.length})',
      onBack: game.back,
      padding: padding,
      children: [
        const Padding(
          padding: EdgeInsets.only(
            right: FreeRow.actionWidth,
            bottom: Space.s8,
          ),
          child: Align(
            alignment: Alignment.centerRight,
            child: ColumnLabel('Projected'),
          ),
        ),
        for (final city in cities)
          FreeRow(
            name: city.name,
            line: free.contains(city.name)
                ? 'Free'
                : league.next.containsKey(city.name)
                ? 'You'
                : city.owner,
            mint: free.contains(city.name),
            guess: city.guess(Slot.flex),
            onAdd: free.contains(city.name)
                ? () => game.startSwap(city.name)
                : null,
          ),
      ],
    );
  }
}

/// A free city, and which of my cities it replaces.
class SwapSheet extends StatefulWidget {
  const SwapSheet({super.key, required this.game, required this.city});

  final GameController game;
  final String city;

  @override
  State<SwapSheet> createState() => _SwapSheetState();
}

class _SwapSheetState extends State<SwapSheet> {
  late String _out = widget.game.league!.weakest;

  @override
  Widget build(BuildContext context) {
    final game = widget.game, league = game.league!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.sheet),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Grabber(),
          const Gap.h(Space.s6),
          FreeCityHead(
            name: widget.city,
            guess: points(league.cities[widget.city]?.guess(Slot.flex)),
          ),
          const Gap.h(Space.s14),
          const Padding(
            padding: EdgeInsets.only(
              left: Space.s10,
              right: ChoiceRow.trailing,
              bottom: Space.s6,
            ),
            child: Row(
              children: [
                Expanded(child: Text('Swap out', style: Txt.bodyBlack)),
                ColumnLabel('Projected'),
              ],
            ),
          ),
          for (final (name, slot) in league.lineup)
            ChoiceRow(
              name: name,
              slot: slot,
              guess: league.guess(name),
              selected: name == _out,
              onTap: () => setState(() => _out = name),
            ),
          const Gap.h(Space.s16),
          Row(
            children: [
              SizedBox(
                width: Sizes.cancelButton,
                child: PillButton(
                  'Cancel',
                  id: 'swap.cancel',
                  primary: false,
                  onTap: game.back,
                ),
              ),
              const Gap.w(Space.s10),
              Expanded(
                child: PillButton(
                  'Swap',
                  id: 'swap.confirm',
                  haptic: Haptic.confirm,
                  onTap: () => game.swapIn(widget.city, _out),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
