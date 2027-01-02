import 'package:flutter/widgets.dart';

import '../../format.dart';
import '../../model.dart';
import '../design.dart';

/// My city and theirs in one place of the lineup. In the list the whole row
/// is one target ([onRow]) when the two can be compared. As the caption of
/// a duel, each name opens its city and the scores between them are one
/// target ([onScores]). Without either, each half opens its city.
class WeekRow extends StatelessWidget {
  const WeekRow({
    super.key,
    required this.mine,
    required this.theirs,
    required this.started,
    required this.onCity,
    this.onRow,
    this.onScores,
    this.first = false,
  });

  final RosterCity mine, theirs;

  /// False on Monday morning: every score is 0.0 until a report comes in.
  final bool started;
  final ValueChanged<String> onCity;
  final VoidCallback? onRow, onScores;
  final bool first;

  static const height = 60.0;

  /// The width of the tag's column, between the two scores.
  static const tagWidth = 66.0;

  @override
  Widget build(BuildContext context) {
    final a = mine.scored?.points, b = theirs.scored?.points;
    String show(double? value) => started ? points(value) : '0.0';
    // Before the first report nobody is ahead.
    final ahead = started && (a ?? 0) > (b ?? 0);
    final behind = started && (b ?? 0) > (a ?? 0);

    Widget target(
      String label,
      VoidCallback? onTap,
      Widget child, {
      required String id,
      RosterCity? about,
      Haptic haptic = Haptic.select,
    }) => onTap == null
        ? child
        : Semantics(
            button: true,
            label: label,
            excludeSemantics: true,
            child: Tap(
              id: id,
              data: {
                'city': (about ?? mine).name,
                if (about == null) 'other_city': theirs.name,
              },
              onTap: onTap,
              haptic: haptic,
              child: child,
            ),
          );

    Widget name(RosterCity city, {required bool left, required bool wins}) =>
        Expanded(
          child: target(
            id: 'duel.city',
            about: city,
            city.name,
            onScores == null ? null : () => onCity(city.name),
            SizedBox(
              height: height,
              child: Align(
                alignment: left ? Alignment.centerLeft : Alignment.centerRight,
                child: Text(
                  city.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Txt.body.tint(
                    wins || (left && !behind) ? Ink.text : Ink.soft,
                  ),
                ),
              ),
            ),
          ),
        );

    Widget score(double? value, {required bool left, required bool wins}) =>
        SizedBox(
          width: 48,
          child: Align(
            alignment: left ? Alignment.centerRight : Alignment.centerLeft,
            child: CountText(
              value,
              text: show(value),
              end: left,
              style: (wins ? Txt.numRowWin : Txt.numRow).tint(
                wins ? (left ? Ink.accentBright : Ink.text) : Ink.dim,
              ),
            ),
          ),
        );

    final tag = SizedBox(
      width: tagWidth,
      child: Center(child: SlotTag(mine.slot, short: true)),
    );

    final List<Widget> parts;
    if (onScores != null) {
      // The caption of a duel: name, the scores as one target, name.
      parts = [
        name(mine, left: true, wins: ahead),
        target(
          id: 'duel.scores',
          '${show(a)} to ${show(b)}, all cities',
          onScores,
          SizedBox(
            height: height,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                score(a, left: true, wins: ahead),
                tag,
                score(b, left: false, wins: behind),
              ],
            ),
          ),
        ),
        name(theirs, left: false, wins: behind),
      ];
    } else {
      // In the list each side has two lines (see [WeekSide]).
      Widget half(RosterCity city, {required bool left, required bool wins}) {
        final value = left ? a : b;
        return Expanded(
          child: target(
            id: 'week.city',
            about: city,
            '${city.name}, ${started ? spoken(value) : '0.0 points'}',
            onRow == null ? () => onCity(city.name) : null,
            WeekSide(
              city.name,
              left: left,
              bright: wins || (left && !behind),
              score: score(value, left: left, wins: wins),
            ),
          ),
        );
      }

      parts = [
        Expanded(
          child: Stack(
            children: [
              Row(
                children: [
                  half(mine, left: true, wins: ahead),
                  half(theirs, left: false, wins: behind),
                ],
              ),
              // On the line of the scores, between them.
              Positioned(
                left: 0,
                right: 0,
                bottom: (height - 2 * WeekSide.line) / 2,
                height: WeekSide.line,
                child: IgnorePointer(child: Center(child: tag)),
              ),
            ],
          ),
        ),
      ];
    }

    return target(
      id: 'week.row',
      '${mine.name} ${started ? spoken(a) : '0.0'}, '
      '${theirs.name} ${started ? spoken(b) : '0.0'}',
      onScores == null ? onRow : null,
      Container(
        height: height,
        decoration: first
            ? null
            : const BoxDecoration(
                border: Border(top: BorderSide(color: Ink.rule)),
              ),
        child: Row(children: parts),
      ),
      // The globe gives the one haptic of a pair.
      haptic: Haptic.none,
    );
  }
}
