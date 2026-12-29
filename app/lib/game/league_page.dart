import 'package:flutter/widgets.dart';

import 'game_controller.dart';
import 'icons.dart';
import 'model.dart';
import 'my_cities.dart';
import 'parts.dart';
import 'repository.dart';
import 'theme.dart';

/// The table, the week's other games, the rules and the settings.
class LeaguePage extends StatelessWidget {
  const LeaguePage({
    super.key,
    required this.game,
    required this.padding,
    this.onLongPressMark,
  });

  final GameController game;
  final EdgeInsets padding;
  final VoidCallback? onLongPressMark;

  @override
  Widget build(BuildContext context) {
    final league = game.league!;
    final last = league.lastWeek;
    return ListView(
      padding: padding + const EdgeInsets.symmetric(horizontal: 16),
      children: [
        LeagueTitle(league, onLongPressMark: onLongPressMark),
        const SizedBox(height: 6),
        if (last != null)
          Semantics(
            button: true,
            label:
                'Last week: You ${last.result.toLowerCase()} '
                '${points(last.score)} to ${points(last.against)}',
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => game.open(GamePage.result),
              child: Container(
                height: 50,
                padding: const EdgeInsets.only(left: 16, right: 10),
                decoration: const BoxDecoration(
                  color: Ink.panel,
                  borderRadius: BorderRadius.all(Radius.circular(16)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          text: 'Last week: ',
                          style: const TextStyle(color: Ink.soft),
                          children: [
                            TextSpan(
                              text: 'You ${last.result.toLowerCase()} ',
                              style: const TextStyle(color: Ink.text),
                            ),
                            TextSpan(
                              text:
                                  '${points(last.score)}–'
                                  '${points(last.against)}',
                              style: inter(15, 20, weight: 900),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: nunito(15, 20),
                      ),
                    ),
                    const GameIconView(GameIcon.forward, color: Ink.dim),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              SizedBox(
                width: 80,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: ColumnLabel('Won–Lost'),
                ),
              ),
              SizedBox(
                width: 64,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: ColumnLabel('Points'),
                ),
              ),
            ],
          ),
        ),
        for (final (i, row) in league.table.indexed)
          _TableRow(place: i + 1, row: row, you: row.id == league.you),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 5, 10, 5),
          child: Text(
            'This week’s other games',
            style: nunito(15, 20, weight: 900),
          ),
        ),
        for (final sides in league.games)
          _GameRow(sides.first, sides.last, started: league.day > 0),
        const SizedBox(height: 14),
        LinkRow(
          label: 'How to play',
          onTap: () => game.open(GamePage.howTo),
          child: Text('How to play', style: nunito(15, 20)),
        ),
        LinkRow(
          label: 'Settings',
          onTap: () => game.open(GamePage.settings),
          child: Text('Settings', style: nunito(15, 20)),
        ),
      ],
    );
  }
}

class _TableRow extends StatelessWidget {
  const _TableRow({required this.place, required this.row, required this.you});

  final int place;
  final Standing row;
  final bool you;

  @override
  Widget build(BuildContext context) => Semantics(
    label:
        '$place, ${row.name}${you ? ', you' : ''}, won ${row.won}, '
        'lost ${row.lost}, ${points(row.points)} points',
    excludeSemantics: true,
    child: Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: you
          ? const BoxDecoration(
              color: Ink.panel,
              borderRadius: BorderRadius.all(Radius.circular(12)),
            )
          : null,
      child: Row(
        children: [
          SizedBox(
            width: 22,
            child: Text(
              '$place',
              style: inter(13, 18, weight: 700, color: Ink.soft),
            ),
          ),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    row.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: nunito(15, 20),
                  ),
                ),
                if (you) ...[
                  const SizedBox(width: 8),
                  Container(
                    height: 18,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: Ink.teal,
                      borderRadius: BorderRadius.all(Radius.circular(6)),
                    ),
                    child: Text(
                      'YOU',
                      style: nunito(
                        10,
                        14,
                        weight: 900,
                        tracking: 0.06,
                        color: Ink.bar,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(
            width: 56,
            child: Text(
              row.record,
              textAlign: TextAlign.right,
              style: inter(14, 18, weight: 700, color: Ink.soft),
            ),
          ),
          SizedBox(
            width: 64,
            child: Text(
              points(row.points),
              textAlign: TextAlign.right,
              style: inter(14, 18, tracking: -0.02),
            ),
          ),
        ],
      ),
    ),
  );
}

class _GameRow extends StatelessWidget {
  const _GameRow(this.a, this.b, {required this.started});

  final Side a, b;
  final bool started;

  @override
  Widget build(BuildContext context) {
    final first = a.score > b.score, second = b.score > a.score;
    TextStyle name(bool wins) =>
        nunito(13, 18, color: wins || !started ? Ink.text : Ink.soft);
    TextStyle score(bool wins) => inter(
      14,
      18,
      weight: wins ? 900 : 700,
      tracking: -0.02,
      color: wins ? Ink.text : Ink.soft,
    );
    return Semantics(
      label: '${a.name} ${points(a.score)}, ${b.name} ${points(b.score)}',
      excludeSemantics: true,
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Ink.rule)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                a.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: name(first),
              ),
            ),
            SizedBox(
              width: 48,
              child: Text(
                points(a.score),
                textAlign: TextAlign.right,
                style: score(first),
              ),
            ),
            SizedBox(
              width: 62,
              child: Padding(
                padding: const EdgeInsets.only(left: 14),
                child: Text(points(b.score), style: score(second)),
              ),
            ),
            Expanded(
              child: Text(
                b.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: name(second),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String ordinal(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

/// Last week's result. It takes the first open after the week ends.
class ResultPage extends StatelessWidget {
  const ResultPage({super.key, required this.game, required this.padding});

  final GameController game;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final league = game.league!;
    final last = league.lastWeek;
    if (last == null) return const SizedBox.shrink();
    final won = last.result == 'Won';
    const rule = BorderSide(color: Ink.rule);
    return Padding(
      padding: padding + const EdgeInsets.fromLTRB(24, 0, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 56,
            child: game.tab == GameTab.league
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: Transform.translate(
                      offset: const Offset(-12, 0),
                      child: RoundButton(
                        GameIcon.back,
                        label: 'Back',
                        onTap: game.back,
                      ),
                    ),
                  )
                : null,
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              last.result == 'Tied' ? 'Tied.' : 'You ${won ? 'won' : 'lost'}.',
              style: nunito(
                72,
                76,
                weight: 900,
                tracking: -0.03,
                color: won ? Ink.mint : Ink.text,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(
              text: '${points(last.score)} ',
              children: [
                TextSpan(
                  text: 'to',
                  style: nunito(22, 40, color: Ink.dim),
                ),
                TextSpan(
                  text: ' ${points(last.against)}',
                  style: const TextStyle(color: Ink.soft),
                ),
              ],
            ),
            style: inter(34, 40, weight: 900, tracking: -0.03),
          ),
          const SizedBox(height: 36),
          Container(
            height: 64,
            decoration: const BoxDecoration(border: Border(top: rule)),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Best city',
                    style: nunito(16, 22, color: Ink.soft),
                  ),
                ),
                Text('${last.bestCity} ', style: nunito(18, 24, weight: 900)),
                Text(
                  points(last.bestPoints),
                  style: inter(18, 24, weight: 900, color: Ink.mint),
                ),
              ],
            ),
          ),
          Container(
            height: 64,
            alignment: Alignment.centerLeft,
            decoration: const BoxDecoration(
              border: Border(top: rule, bottom: rule),
            ),
            child: Text(
              'You are ${ordinal(last.place)} of ${league.table.length}',
              style: nunito(18, 24, weight: 900),
            ),
          ),
          const Spacer(),
          PillButton(
            'Choose next week’s cities',
            onTap: () => game.show(GameTab.cities),
          ),
        ],
      ),
    );
  }
}

class HowToPlayPage extends StatelessWidget {
  const HowToPlayPage({super.key, required this.game, required this.padding});

  final GameController game;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final league = game.league!;
    final cards = [
      ('You have 8 cities', 'Each week 7 count and 1 sits out.'),
      (
        'Weather makes points',
        [
          explain(league, Slot.rain),
          explain(league, Slot.snow),
          explain(league, Slot.temperature),
        ].join('\n'),
      ),
      (
        'Each city has a place',
        '2 rain, 2 snow, 2 temp and 1 any weather. '
            'A city scores only the weather of its place.',
      ),
      (
        'Beat one team a week',
        'The higher total wins. The season is ${league.weeks} weeks.',
      ),
    ];
    return SubPage(
      title: 'How to play',
      onBack: game.back,
      padding: padding,
      children: [
        for (final (title, body) in cards)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: Ink.panel,
              borderRadius: BorderRadius.all(Radius.circular(20)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: nunito(17, 24, weight: 900)),
                const SizedBox(height: 4),
                Text(body, style: nunito(14, 20, weight: 700, color: Ink.soft)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Nothing to set yet. Review builds list the sample league's moments and
/// the tools here.
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.game,
    required this.padding,
    this.tools = const [],
  });

  final GameController game;
  final EdgeInsets padding;

  /// The shell's review tools: look development and the measurements.
  final List<(String, VoidCallback)> tools;

  @override
  Widget build(BuildContext context) {
    Widget row(String text, VoidCallback action) => LinkRow(
      label: text,
      onTap: action,
      child: Text(text, style: nunito(15, 20)),
    );
    Widget title(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 8),
      child: ColumnLabel(text),
    );
    return SubPage(
      title: 'Settings',
      onBack: game.back,
      padding: padding,
      children: [
        if (game.repository is SampleLeagueRepository) ...[
          title('Sample league'),
          for (final entry in SampleLeagueRepository.states.entries)
            row(entry.value, () => game.preview(entry.key)),
          row('Pick your 8', () => game.open(GamePage.draft)),
        ],
        if (tools.isNotEmpty) ...[
          title('Review tools'),
          for (final (text, action) in tools) row(text, action),
        ],
      ],
    );
  }
}
