import 'dart:async';
import 'dart:ui' show ImageByteFormat, PictureRecorder;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart';

import 'design/design.dart';
import 'format.dart';
import 'game_controller.dart';
import 'model.dart';
import 'repository.dart';

/// The table, the week's other games, the rules and the settings.
class LeaguePage extends StatelessWidget {
  const LeaguePage({super.key, required this.game, required this.padding});

  final GameController game;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final league = game.league!;
    final last = league.lastWeek;
    // The list starts under the top inset: a row that scrolls up goes out
    // of sight there, not behind the system's status bar.
    return Padding(
      padding: EdgeInsets.only(top: padding.top),
      child: ListView(
        padding:
            padding.copyWith(top: 0) +
            const EdgeInsets.symmetric(horizontal: Space.s16),
        children: [
          LeagueTitle(league),
          const Gap.h(Space.s6),
          if (last != null)
            SummaryCard(
              lead: 'Last week: ',
              text: 'You ${last.result.toLowerCase()} ',
              number: '${points(last.score)}–${points(last.against)}',
              label:
                  'Last week: You ${last.result.toLowerCase()} '
                  '${points(last.score)} to ${points(last.against)}',
              onTap: () => game.open(GamePage.result),
            ),
          const Gap.h(Space.s8),
          const TableHead(),
          for (final (i, row) in league.table.indexed)
            StandingRow(
              place: i + 1,
              row: row,
              you: row.id == league.you,
              picture: game.pictures[row.id]?.call(Sizes.tablePicture),
            ),
          const Gap.h(Space.s12),
          // A league of two has no other game.
          if (league.games.isNotEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(Space.s2, Space.s6, Space.s2, 0),
              child: GroupTitle('This week’s other games', null),
            ),
          for (final sides in league.games)
            GameRow(sides.first, sides.last, started: league.day > 0),
          const Gap.h(Space.s14),
          LinkRow(
            id: 'league.scoring',
            label: 'How scoring works',
            onTap: () => game.open(GamePage.scoring),
            child: const Text('How scoring works', style: Txt.body),
          ),
          LinkRow(
            id: 'league.settings',
            label: 'Settings',
            onTap: () => game.open(GamePage.settings),
            child: const Text('Settings', style: Txt.body),
          ),
        ],
      ),
    );
  }
}

/// Last week's result. It takes the first open after the week ends.
class ResultPage extends StatefulWidget {
  const ResultPage({super.key, required this.game, required this.padding});

  final GameController game;
  final EdgeInsets padding;

  @override
  State<ResultPage> createState() => _ResultPageState();
}

class _ResultPageState extends State<ResultPage> {
  final _card = GlobalKey(), _button = GlobalKey();

  /// The first view of a win: the headline gets its one wave.
  bool _first = false;

  @override
  void initState() {
    super.initState();
    // Seen from now on, also for a loss, a tie and with Reduce Motion.
    final last = widget.game.league?.lastWeek;
    unawaited(
      widget.game.seeResult().then((first) {
        if (first && mounted && last?.result == 'Won') {
          setState(() => _first = true);
        }
      }),
    );
  }

  /// Shares the result as a picture of the card and one line of text.
  Future<void> _share(LastWeek last) async {
    final card =
        _card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final button = _button.currentContext!.findRenderObject()! as RenderBox;
    final from = button.localToGlobal(Offset.zero) & button.size;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final drawn = await card.toImage(pixelRatio: ratio);
    // The card on the app's black, with room around it.
    final edge = Space.s24 * ratio;
    final recorder = PictureRecorder();
    Canvas(recorder)
      ..drawColor(Ink.space, BlendMode.src)
      ..drawImage(drawn, Offset(edge, edge), Paint());
    final image = await recorder.endRecording().toImage(
      drawn.width + (2 * edge).round(),
      drawn.height + (2 * edge).round(),
    );
    drawn.dispose();
    final png = await image.toByteData(format: ImageByteFormat.png);
    image.dispose();
    final verb = switch (last.result) {
      'Won' => 'I won',
      'Lost' => 'I lost',
      _ => 'I tied',
    };
    final time = Stopwatch()..start();
    Telemetry.event('client.result.share_opened', {
      'result_week': last.week,
      'result': last.result,
    });
    try {
      final outcome = await widget.game.globe.share(
        '$verb ${points(last.score)} to ${points(last.against)} '
        'against ${last.opponent} in Fantasy Snowfall.',
        png: png?.buffer.asUint8List(),
        from: from,
      );
      // Sent or closed, and by which kind of app: never to whom. An older
      // native side does not say.
      Telemetry.event('client.result.share_closed', {
        'ms': time.elapsedMilliseconds,
        'completed': ?outcome?.completed,
        'activity': ?outcome?.activity,
      });
    } on PlatformException catch (error) {
      // The sheet is already open, or the system could not show it.
      Telemetry.event('client.result.share_failed', {'code': error.code});
    }
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game, padding = widget.padding;
    final league = game.league!;
    final last = league.lastWeek;
    if (last == null) return const SizedBox.shrink();
    final won = last.result == 'Won';
    return Padding(
      padding:
          padding +
          const EdgeInsets.fromLTRB(Space.s24, 0, Space.s24, Space.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: Sizes.resultTop,
            child: game.tab == GameTab.league
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: Transform.translate(
                      offset: const Offset(-Space.s12, 0),
                      child: RoundButton(
                        GameIcon.back,
                        id: 'result.back',
                        label: 'Back',
                        onTap: game.back,
                      ),
                    ),
                  )
                : null,
          ),
          // The wave is behind the text and not in the shared picture.
          Stack(
            clipBehavior: Clip.none,
            children: [
              if (won)
                Positioned(
                  left: -Space.s24,
                  right: -Space.s24,
                  top: -Sizes.waveAbove,
                  height: Sizes.waveHeight,
                  child: WaveReveal(play: _first),
                ),
              _shared(league, last, won),
            ],
          ),
          const Spacer(),
          PillButton(
            'Share',
            id: 'result.share',
            key: _button,
            primary: false,
            onTap: () => _share(last),
          ),
          const Gap.h(Space.s10),
          PillButton(
            'Choose next week’s cities',
            id: 'result.choose_cities',
            onTap: () => game.show(GameTab.cities),
          ),
        ],
      ),
    );
  }

  /// The part that goes into the shared picture.
  Widget _shared(League league, LastWeek last, bool won) => RepaintBoundary(
    key: _card,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            last.result == 'Tied' ? 'Tied.' : 'You ${won ? 'won' : 'lost'}.',
            style: Txt.result.tint(won ? Ink.accentBright : Ink.text),
          ),
        ),
        const Gap.h(Space.s10),
        Text.rich(
          TextSpan(
            text: '${points(last.score)} ',
            children: [
              TextSpan(text: 'to', style: Txt.joiner.tint(Ink.dim)),
              TextSpan(
                text: ' ${points(last.against)}',
                style: Txt.numResult.tint(Ink.soft),
              ),
            ],
          ),
          style: Txt.numResult,
        ),
        const Gap.h(Space.s36),
        FactRow(
          label: 'Best city',
          text: '${last.bestCity} ',
          number: points(last.bestPoints),
        ),
        FactRow(
          text: 'You are ${ordinal(last.place)} of ${league.table.length}',
          last: true,
        ),
      ],
    ),
  );
}

/// Nothing to set yet. Review builds list the sample league's moments and
/// the tools here.
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.game,
    required this.padding,
    this.tools = const [],
    this.account = const [],
  });

  final GameController game;
  final EdgeInsets padding;

  /// What the person can do with their account: sign out, or leave a look
  /// around the sample league.
  final List<(String, VoidCallback)> account;

  /// The shell's review tools: look development and the measurements.
  final List<(String, VoidCallback)> tools;

  @override
  Widget build(BuildContext context) {
    Widget row(String text, VoidCallback action) => LinkRow(
      id: 'settings.${Telemetry.word(text)}',
      label: text,
      onTap: action,
      child: Text(text, style: Txt.body),
    );
    Widget title(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.s10,
        Space.s14,
        Space.s10,
        Space.s8,
      ),
      child: ColumnLabel(text),
    );
    return SubPage(
      title: 'Settings',
      onBack: game.back,
      padding: padding,
      children: [
        row('How scoring works', () => game.open(GamePage.scoring)),
        if (account.isNotEmpty) ...[
          title('Account'),
          for (final (text, action) in account) row(text, action),
        ],
        if (game.repository is SampleLeagueRepository) ...[
          title('Sample league'),
          for (final entry in SampleLeagueRepository.states.entries)
            row(entry.value, () => game.preview(entry.key)),
          row('Monday morning, result not seen', game.replayResult),
          row('Pick your 8', () => game.open(GamePage.draft)),
        ],
        if (reviewTools && tools.isNotEmpty) ...[
          title('Review tools'),
          for (final (text, action) in tools) row(text, action),
        ],
      ],
    );
  }
}
