import 'package:flutter/widgets.dart';

import '../../format.dart';
import '../../model.dart';
import '../design.dart';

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
    // Before the first report nobody is ahead.
    final ahead = started && (a ?? 0) > (b ?? 0);
    final behind = started && (b ?? 0) > (a ?? 0);
    Widget side(RosterCity city, {required bool left, required bool wins}) {
      final value = left ? a : b;
      final name = Expanded(
        child: Text(
          city.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: left ? TextAlign.left : TextAlign.right,
          style: Txt.body.tint(wins || (left && !behind) ? Ink.text : Ink.soft),
        ),
      );
      final score = SizedBox(
        width: 48,
        child: Text(
          show(value),
          maxLines: 1,
          textAlign: left ? TextAlign.right : TextAlign.left,
          style: (wins ? Txt.numRowWin : Txt.numRow).tint(
            wins ? (left ? Ink.accentBright : Ink.text) : Ink.dim,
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
