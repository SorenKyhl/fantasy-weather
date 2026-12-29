import 'package:flutter/widgets.dart';

import '../../format.dart';
import '../../model.dart';
import '../design.dart';

/// Another game of the week: two teams and their scores, the higher one
/// brighter.
class GameRow extends StatelessWidget {
  const GameRow(this.a, this.b, {super.key, required this.started});

  final Side a, b;
  final bool started;

  @override
  Widget build(BuildContext context) {
    final first = a.score > b.score, second = b.score > a.score;
    TextStyle name(bool wins) =>
        Txt.link.tint(wins || !started ? Ink.text : Ink.soft);
    TextStyle score(bool wins) =>
        (wins ? Txt.numGameWin : Txt.numGame).tint(wins ? Ink.text : Ink.soft);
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
