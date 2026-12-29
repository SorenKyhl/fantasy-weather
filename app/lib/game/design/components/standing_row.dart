import 'package:flutter/widgets.dart';

import '../../format.dart';
import '../../model.dart';
import '../design.dart';

class StandingRow extends StatelessWidget {
  const StandingRow({
    super.key,
    required this.place,
    required this.row,
    required this.you,
  });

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
          ? const BoxDecoration(color: Ink.panel, borderRadius: Corners.r12)
          : null,
      child: Row(
        children: [
          SizedBox(
            width: 22,
            child: Text('$place', style: Txt.numPlace.tint(Ink.soft)),
          ),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    row.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Txt.body,
                  ),
                ),
                if (you) ...[
                  const SizedBox(width: 8),
                  Container(
                    height: 18,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: Ink.accent,
                      borderRadius: Corners.r6,
                    ),
                    child: Text('YOU', style: Txt.tagTiny.tint(Ink.bar)),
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
              style: Txt.numTable.tint(Ink.soft),
            ),
          ),
          SizedBox(
            width: 64,
            child: Text(
              points(row.points),
              textAlign: TextAlign.right,
              style: Txt.numTableBold,
            ),
          ),
        ],
      ),
    ),
  );
}
