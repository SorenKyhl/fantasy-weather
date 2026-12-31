import 'package:flutter/widgets.dart';

import '../../format.dart';
import '../../model.dart';
import '../design.dart';

/// A team in the table: place, name, record and points. The manager's own
/// team has a card behind it and a YOU tag.
class StandingRow extends StatelessWidget {
  const StandingRow({
    super.key,
    required this.place,
    required this.row,
    required this.you,
    this.picture,
  });

  final int place;
  final Standing row;
  final bool you;

  /// The manager's picture or character, small, before the name.
  final Widget? picture;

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
                if (picture case final picture?) ...[
                  picture,
                  const SizedBox(width: 8),
                ],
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
                  const TagPill('You', fill: Ink.accent, size: TagSize.tiny),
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
