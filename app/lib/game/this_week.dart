import 'package:flutter/widgets.dart';

import 'model.dart';
import 'parts.dart';
import 'theme.dart';

/// Who leads, in words, then the two scores and their shares. A tap on the
/// scores opens the app's guess.
class ScoreBlock extends StatelessWidget {
  const ScoreBlock(this.league, {super.key, this.onTapScores});

  final League league;
  final VoidCallback? onTapScores;

  static const height = 126.0;

  @override
  Widget build(BuildContext context) {
    final (words, number) = league.verdict;
    final mine = league.home.score, theirs = league.away.score;
    final ahead = league.margin > 0.05, behind = league.margin < -0.05;
    return SizedBox(
      height: height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 4),
          IgnorePointer(
            child: Text.rich(
              TextSpan(
                text: '$words ',
                children: [
                  TextSpan(
                    text: number,
                    style: TextStyle(
                      color: ahead ? Ink.mint : (behind ? Ink.soft : Ink.text),
                    ),
                  ),
                ],
              ),
              maxLines: 1,
              style: nunito(30, 36, weight: 900, tracking: -0.01),
            ),
          ),
          Semantics(
            button: onTapScores != null,
            label: 'You ${points(mine)}, ${league.away.name} ${points(theirs)}',
            hint: onTapScores == null ? null : 'The app’s guess',
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTapScores,
              child: Padding(
                padding: const EdgeInsets.only(top: 11, bottom: 8),
                child: Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          points(mine),
                          style: inter(
                            26,
                            30,
                            weight: 900,
                            tracking: -0.02,
                            color: league.day == 0 ? Ink.soft : Ink.text,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'You',
                          style: nunito(14, 18, weight: 900, color: Ink.mint),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            league.away.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: nunito(14, 18, color: Ink.soft),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          points(theirs),
                          style: inter(
                            26,
                            30,
                            weight: 900,
                            tracking: -0.02,
                            color: Ink.soft,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 11),
                    _ScoreBar(mine: mine, theirs: theirs),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScoreBar extends StatelessWidget {
  const _ScoreBar({required this.mine, required this.theirs});

  final double mine, theirs;

  @override
  Widget build(BuildContext context) {
    final none = mine + theirs <= 0;
    // Neither side shrinks to nothing.
    final share = none ? 0.5 : (mine / (mine + theirs)).clamp(0.06, 0.94);
    Widget part(int flex, Color color) => Expanded(
      flex: flex,
      child: SizedBox(
        height: 6,
        child: DecoratedBox(
          decoration: BoxDecoration(color: color, borderRadius: pill),
        ),
      ),
    );
    return Row(
      children: [
        part((share * 1000).round(), none ? Ink.away : Ink.teal),
        const SizedBox(width: 3),
        part(1000 - (share * 1000).round(), Ink.away),
      ],
    );
  }
}

/// The finals the app expects, behind a tap on the scores.
class GuessCard extends StatelessWidget {
  const GuessCard(this.league, {super.key});

  final League league;

  @override
  Widget build(BuildContext context) {
    final number = inter(18, 26, weight: 900);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 28),
            child: CustomPaint(size: Size(20, 10), painter: _Arrow()),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            decoration: const BoxDecoration(
              color: Ink.pop,
              borderRadius: BorderRadius.all(Radius.circular(20)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ColumnLabel('The app’s guess'),
                const SizedBox(height: 12),
                Text.rich(
                  TextSpan(
                    text: 'You finish ',
                    children: [
                      TextSpan(
                        text: points(league.home.expected),
                        style: number,
                      ),
                      const TextSpan(text: ', they finish '),
                      TextSpan(
                        text: points(league.away.expected),
                        style: number,
                      ),
                      const TextSpan(text: '.'),
                    ],
                  ),
                  style: nunito(18, 26),
                ),
                const SizedBox(height: 12),
                Text(
                  '${league.winChance}% chance you win.',
                  style: nunito(18, 26, weight: 900, color: Ink.mint),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Arrow extends CustomPainter {
  const _Arrow();

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    Path()
      ..moveTo(0, size.height)
      ..lineTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..close(),
    Paint()..color = Ink.pop,
  );

  @override
  bool shouldRepaint(_Arrow old) => false;
}

/// One line over the globe: what matters there now.
class MomentLine extends StatelessWidget {
  const MomentLine(this.league, {super.key});

  final League league;

  @override
  Widget build(BuildContext context) {
    final moment = league.moment;
    final city = moment.city;
    final style = nunito(17, 24, weight: 900);
    final Widget line = switch (moment.kind) {
      MomentKind.start => Text.rich(
        const TextSpan(
          text: 'Your cities',
          style: TextStyle(color: Ink.mint),
          children: [
            TextSpan(
              text: ' and theirs',
              style: TextStyle(color: Ink.text),
            ),
          ],
        ),
        style: style,
      ),
      MomentKind.close => Text(
        '${city!.name} can still change it',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
      MomentKind.lead => Text(
        city == null ? '' : '${city.name} leads your cities',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    };
    return Row(
      children: [
        Expanded(child: line),
        if (city?.scored?.points case final value?)
          Text(
            '${points(value)} pts',
            style: inter(
              17,
              24,
              weight: 900,
              tracking: -0.02,
              color: Ink.metric(city!.metricFor(Metric.rain)),
            ),
          ),
      ],
    );
  }
}

/// My city and theirs in one place of the lineup.
class WeekRow extends StatelessWidget {
  const WeekRow({
    super.key,
    required this.mine,
    required this.theirs,
    required this.started,
    required this.onCity,
    this.first = false,
  });

  final RosterCity mine, theirs;

  /// False on Monday morning: every score is 0.0 until a report comes in.
  final bool started;
  final ValueChanged<String> onCity;
  final bool first;

  static const height = 60.0;

  @override
  Widget build(BuildContext context) {
    final a = mine.scored?.points, b = theirs.scored?.points;
    String show(double? value) => started ? points(value) : '0.0';
    final ahead = (a ?? 0) > (b ?? 0), behind = (b ?? 0) > (a ?? 0);
    Widget side(RosterCity city, {required bool left, required bool wins}) {
      final value = left ? a : b;
      final name = Expanded(
        child: Text(
          city.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: left ? TextAlign.left : TextAlign.right,
          style: nunito(
            15,
            20,
            color: wins || (left && !behind) ? Ink.text : Ink.soft,
          ),
        ),
      );
      final score = SizedBox(
        width: 48,
        child: Text(
          show(value),
          maxLines: 1,
          textAlign: left ? TextAlign.right : TextAlign.left,
          style: inter(
            17,
            22,
            weight: wins ? 900 : 700,
            tracking: -0.02,
            color: wins ? (left ? Ink.mint : Ink.text) : Ink.dim,
          ),
        ),
      );
      return Expanded(
        child: Semantics(
          button: true,
          label: '${city.name}, ${show(value)} points',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onCity(city.name),
            child: SizedBox(
              height: height,
              child: Row(children: left ? [name, score] : [score, name]),
            ),
          ),
        ),
      );
    }

    return Container(
      height: height,
      decoration: first
          ? null
          : const BoxDecoration(
              border: Border(top: BorderSide(color: Ink.rule)),
            ),
      child: Row(
        children: [
          side(mine, left: true, wins: ahead),
          SizedBox(
            width: 66,
            child: Center(child: SlotTag(mine.slot, short: true)),
          ),
          side(theirs, left: false, wins: behind),
        ],
      ),
    );
  }
}

/// The handle of a sheet.
class Grabber extends StatelessWidget {
  const Grabber({super.key});

  static const height = 20.0;

  @override
  Widget build(BuildContext context) => const SizedBox(
    height: height,
    child: Center(
      child: SizedBox(
        width: 36,
        height: 5,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Color(0x66ffffff),
            borderRadius: pill,
          ),
        ),
      ),
    ),
  );
}
