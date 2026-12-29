import 'package:flutter/widgets.dart';

import 'design/design.dart';
import 'format.dart';
import 'game_controller.dart';
import 'model.dart';
import 'repository.dart';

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
                  borderRadius: Corners.r16,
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
                              style: Txt.numInline,
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Txt.body,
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
          StandingRow(place: i + 1, row: row, you: row.id == league.you),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 5, 10, 5),
          child: Text('This week’s other games', style: Txt.bodyBlack),
        ),
        for (final sides in league.games)
          GameRow(sides.first, sides.last, started: league.day > 0),
        const SizedBox(height: 14),
        LinkRow(
          label: 'How to play',
          onTap: () => game.open(GamePage.howTo),
          child: Text('How to play', style: Txt.body),
        ),
        LinkRow(
          label: 'Settings',
          onTap: () => game.open(GamePage.settings),
          child: Text('Settings', style: Txt.body),
        ),
      ],
    );
  }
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
              style: Txt.result.tint(won ? Ink.accentBright : Ink.text),
            ),
          ),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(
              text: '${points(last.score)} ',
              children: [
                TextSpan(text: 'to', style: Txt.joiner.tint(Ink.dim)),
                TextSpan(
                  text: ' ${points(last.against)}',
                  style: const TextStyle(color: Ink.soft),
                ),
              ],
            ),
            style: Txt.numResult,
          ),
          const SizedBox(height: 36),
          Container(
            height: 64,
            decoration: const BoxDecoration(border: Border(top: rule)),
            child: Row(
              children: [
                Expanded(
                  child: Text('Best city', style: Txt.row.tint(Ink.soft)),
                ),
                Text('${last.bestCity} ', style: Txt.heading),
                Text(
                  points(last.bestPoints),
                  style: Txt.numBest.tint(Ink.accentBright),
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
              style: Txt.heading,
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
              borderRadius: Corners.r20,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Txt.leadBlack),
                const SizedBox(height: 4),
                Text(body, style: Txt.bodySoft.tint(Ink.soft)),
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
      child: Text(text, style: Txt.body),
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
