import 'package:flutter/widgets.dart';

import 'game_controller.dart';
import 'icons.dart';
import 'model.dart';
import 'parts.dart';
import 'theme.dart';
import 'this_week.dart';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "Mon 12 PM".
String deadlineLabel(DateTime at) {
  final hour = at.hour % 12 == 0 ? 12 : at.hour % 12;
  final minutes = at.minute == 0
      ? ''
      : ':${at.minute.toString().padLeft(2, '0')}';
  return '${_weekdays[at.weekday - 1]} $hour$minutes ${at.hour < 12 ? 'AM' : 'PM'}';
}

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
    final best = league.bestLineup;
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
                      Text(
                        'Next week',
                        style: nunito(26, 32, weight: 900, tracking: -0.01),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Choose by ${deadlineLabel(league.deadline)}',
                        style: nunito(14, 18, color: Ink.amber),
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
                          const GameIconView(GameIcon.check, color: Ink.mint),
                          const SizedBox(width: 4),
                          Text('Saved', style: nunito(13, 16, color: Ink.mint)),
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
                _Banner(
                  text: swap,
                  action: 'Undo',
                  primary: false,
                  onTap: game.undo,
                )
              else if (best != null)
                _Banner(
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
                    child: Text(
                      notice,
                      style: nunito(14, 18, color: Ink.amber),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              _GroupTitle('Counts next week (${counts.length})', 'App’s guess'),
              for (final entry in counts) row(entry),
              const SizedBox(height: 8),
              _GroupTitle('Sits out (${sits.length})', null),
              for (final entry in sits) row(entry),
              const SizedBox(height: 8),
              LinkRow(
                label: 'Free cities',
                height: 46,
                padding: 8,
                onTap: () => game.open(GamePage.free),
                child: Text(
                  'Free cities (${league.free.length})',
                  style: nunito(15, 20),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.title, this.column);

  final String title;
  final String? column;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: Text(title, style: nunito(15, 20, weight: 900))),
        if (column != null) ColumnLabel(column!),
      ],
    ),
  );
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.text,
    required this.action,
    required this.onTap,
    this.lead,
    this.primary = true,
  });

  final String? lead;
  final String text, action;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) => Container(
    height: 52,
    padding: const EdgeInsets.only(left: 16, right: 8),
    decoration: const BoxDecoration(
      color: Ink.panel,
      borderRadius: BorderRadius.all(Radius.circular(16)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                if (lead != null)
                  TextSpan(
                    text: lead,
                    style: const TextStyle(color: Ink.soft),
                  ),
                TextSpan(text: text),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: nunito(14, 18),
          ),
        ),
        const SizedBox(width: 8),
        PillButton(action, onTap: onTap, primary: primary, height: 36),
      ],
    ),
  );
}

/// One of my cities next week: its place, its weather ahead, the app's guess.
class CityRow extends StatelessWidget {
  const CityRow({
    super.key,
    required this.name,
    required this.slot,
    required this.hint,
    required this.guess,
    required this.onTap,
    this.picked = false,
    this.height = 54,
    this.tagWidth = 114,
    this.trailing,
  });

  final String name;
  final Slot slot;
  final Hint? hint;
  final double? guess;
  final VoidCallback onTap;
  final bool picked;
  final double height, tagWidth;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: picked,
    label:
        '$name, ${slot.label}'
        '${hint == null ? '' : ', ${hint!.text}'}'
        ', ${points(guess)}',
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: picked ? const Color(0x1f00ceb8) : null,
          border: Border.all(
            color: picked ? Ink.teal : const Color(0x00000000),
            width: 1.5,
          ),
          borderRadius: const BorderRadius.all(Radius.circular(12)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: tagWidth,
              child: Align(
                alignment: Alignment.centerLeft,
                child: SlotTag(slot),
              ),
            ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: nunito(15, 20),
                  ),
                  if (hint != null)
                    Text(
                      hint!.text,
                      maxLines: 1,
                      style: nunito(
                        12,
                        16,
                        weight: 700,
                        color: hint!.quiet ? Ink.dim : Ink.soft,
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(
              width: 48,
              child: Text(
                points(guess),
                textAlign: TextAlign.right,
                style: inter(
                  16,
                  22,
                  tracking: -0.02,
                  color: slot.starts ? Ink.text : Ink.soft,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    ),
  );
}

class _PageHeader extends StatelessWidget {
  const _PageHeader({required this.title, required this.onBack, this.link});

  final String title;
  final VoidCallback onBack;
  final (String, VoidCallback)? link;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 12, right: 16),
    child: SizedBox(
      height: 48,
      child: Row(
        children: [
          RoundButton(GameIcon.back, label: 'Back', onTap: onBack),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: nunito(20, 26, weight: 900),
            ),
          ),
          if (link case (final text, final action)?)
            Semantics(
              button: true,
              label: text,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: action,
                child: SizedBox(
                  height: 44,
                  child: Center(
                    child: Text(text, style: nunito(13, 18, color: Ink.mint)),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// A page above a tab: back, a title, then its list.
class SubPage extends StatelessWidget {
  const SubPage({
    super.key,
    required this.title,
    required this.onBack,
    required this.padding,
    required this.children,
    this.link,
  });

  final String title;
  final VoidCallback onBack;
  final EdgeInsets padding;
  final List<Widget> children;
  final (String, VoidCallback)? link;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(height: padding.top),
      _PageHeader(title: title, onBack: onBack, link: link),
      Expanded(
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 8, 16, padding.bottom + 16),
          children: children,
        ),
      ),
    ],
  );
}

/// The cities no team holds, the forecast's best first.
class FreeCitiesPage extends StatelessWidget {
  const FreeCitiesPage({super.key, required this.game, required this.padding});

  final GameController game;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final league = game.league!;
    final free = league.free;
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
              style: nunito(15, 20, color: Ink.soft),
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
          _FreeRow(
            name: city.name,
            line: league.hint(city.name, Slot.flex)?.text,
            guess: city.guess(Slot.flex),
            onAdd: () => game.startSwap(city.name),
          ),
      ],
    );
  }
}

class _FreeRow extends StatelessWidget {
  const _FreeRow({
    required this.name,
    required this.line,
    required this.guess,
    this.onAdd,
    this.mint = false,
  });

  final String name;
  final String? line;
  final double? guess;
  final VoidCallback? onAdd;

  /// The line under the name is "Free".
  final bool mint;

  @override
  Widget build(BuildContext context) => Container(
    height: 60,
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: Ink.rule)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: nunito(16, 22),
              ),
              if (line != null)
                Text(
                  line!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: nunito(
                    12,
                    16,
                    weight: 700,
                    color: mint ? Ink.mint : Ink.soft,
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          width: 56,
          child: Text(
            points(guess),
            textAlign: TextAlign.right,
            style: inter(17, 22, weight: 900, tracking: -0.02),
          ),
        ),
        SizedBox(
          width: 52,
          child: onAdd == null
              ? null
              : Align(
                  alignment: Alignment.centerRight,
                  child: RoundButton(
                    GameIcon.plus,
                    label: 'Add $name',
                    onTap: onAdd!,
                    color: Ink.teal,
                    ink: Ink.bar,
                  ),
                ),
        ),
      ],
    ),
  );
}

/// Every city in the league and who holds it.
class AllCitiesPage extends StatelessWidget {
  const AllCitiesPage({super.key, required this.game, required this.padding});

  final GameController game;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final league = game.league!;
    final free = {for (final city in league.free) city.name};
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
          _FreeRow(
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
                      style: nunito(26, 28, weight: 900),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 22,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: const BoxDecoration(
                        color: Ink.tealWash,
                        borderRadius: BorderRadius.all(Radius.circular(6)),
                      ),
                      child: Text(
                        'FREE',
                        style: nunito(
                          11,
                          22,
                          weight: 900,
                          tracking: 0.08,
                          color: Ink.mint,
                        ),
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
                    style: inter(
                      30,
                      34,
                      weight: 900,
                      tracking: -0.02,
                      color: Ink.mint,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'App’s guess',
                    style: nunito(12, 16, weight: 700, color: Ink.soft),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 46, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text('Swap out', style: nunito(15, 20, weight: 900)),
                ),
                const ColumnLabel('App’s guess'),
              ],
            ),
          ),
          for (final (name, slot) in league.lineup)
            _OutRow(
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

class _OutRow extends StatelessWidget {
  const _OutRow({
    required this.name,
    required this.slot,
    required this.guess,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final Slot slot;
  final double? guess;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: '$name, ${slot.label}, ${points(guess)}',
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? Ink.card : null,
          borderRadius: const BorderRadius.all(Radius.circular(14)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 120,
              child: Align(
                alignment: Alignment.centerLeft,
                child: SlotTag(slot, large: true),
              ),
            ),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: nunito(16, 22),
              ),
            ),
            SizedBox(
              width: 56,
              child: Text(
                points(guess),
                textAlign: TextAlign.right,
                style: inter(
                  15,
                  22,
                  tracking: -0.02,
                  color: selected ? Ink.text : Ink.soft,
                ),
              ),
            ),
            SizedBox(
              width: 36,
              child: Align(
                alignment: Alignment.centerRight,
                child: Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? Ink.teal : null,
                    border: selected
                        ? null
                        : Border.all(color: Ink.line, width: 2),
                    shape: BoxShape.circle,
                  ),
                  child: selected
                      ? const FittedBox(
                          child: Padding(
                            padding: EdgeInsets.all(3),
                            child: GameIconView(GameIcon.check, color: Ink.bar),
                          ),
                        )
                      : null,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
