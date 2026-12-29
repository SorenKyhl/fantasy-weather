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
    Widget row((String, Slot) entry) => CityRow(
      name: entry.$1,
      slot: entry.$2,
      hint: league.hint(entry.$1),
      guess: league.guess(entry.$1),
      picked: game.picked == entry.$1,
      onTap: () => game.pick(entry.$1),
    );
    return ListView(
      padding: padding,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: SizedBox(
            height: 60,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Next week', style: Txt.screenTitle),
                      const SizedBox(height: 2),
                      Text(
                        'Choose by ${deadlineLabel(league.deadline)}',
                        style: Txt.small.tint(Ink.notice),
                      ),
                    ],
                  ),
                ),
                if (game.saved)
                  Semantics(
                    liveRegion: true,
                    child: SizedBox(
                      height: 32,
                      child: Row(
                        children: [
                          const GameIconView(
                            GameIcon.check,
                            color: Ink.accentBright,
                          ),
                          const SizedBox(width: 4),
                          Text('Saved', style: Txt.note.tint(Ink.accentBright)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (game.swapped case final swap?)
                ActionBanner(
                  text: swap,
                  action: 'Undo',
                  primary: false,
                  onTap: game.undo,
                )
              else if (best != null)
                ActionBanner(
                  lead: 'Best lineup: ',
                  text: describe(league, best),
                  action: 'Use it',
                  onTap: game.useBest,
                ),
              if (game.notice case final notice?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(notice, style: Txt.small.tint(Ink.notice)),
                  ),
                ),
              const SizedBox(height: 12),
              GroupTitle('Counts next week (${counts.length})', 'App’s guess'),
              for (final entry in counts) row(entry),
              const SizedBox(height: 8),
              GroupTitle('Sits out (${sits.length})', null),
              for (final entry in sits) row(entry),
              const SizedBox(height: 8),
              LinkRow(
                label: 'Free cities',
                height: 46,
                padding: 8,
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
            padding: const EdgeInsets.only(top: 24),
            child: Text(
              'No free cities',
              textAlign: TextAlign.center,
              style: Txt.body.tint(Ink.soft),
            ),
          )
        else
          const Padding(
            padding: EdgeInsets.only(right: 52, bottom: 8),
            child: Align(
              alignment: Alignment.centerRight,
              child: ColumnLabel('App’s guess'),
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
          padding: EdgeInsets.only(right: 52, bottom: 8),
          child: Align(
            alignment: Alignment.centerRight,
            child: ColumnLabel('App’s guess'),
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
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Grabber(),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.city,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Txt.sheetTitle,
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 22,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: const BoxDecoration(
                        color: Ink.accentWash,
                        borderRadius: Corners.r6,
                      ),
                      child: Text(
                        'FREE',
                        style: Txt.tagLarge.tint(Ink.accentBright),
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    points(league.cities[widget.city]?.guess(Slot.flex)),
                    style: Txt.numHero.tint(Ink.accentBright),
                  ),
                  const SizedBox(height: 2),
                  Text('App’s guess', style: Txt.caption.tint(Ink.soft)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 46, 6),
            child: Row(
              children: [
                Expanded(child: Text('Swap out', style: Txt.bodyBlack)),
                const ColumnLabel('App’s guess'),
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
          const SizedBox(height: 16),
          Row(
            children: [
              SizedBox(
                width: 116,
                child: PillButton('Cancel', primary: false, onTap: game.back),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PillButton(
                  'Swap',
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
