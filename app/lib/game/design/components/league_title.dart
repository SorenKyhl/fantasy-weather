import 'package:flutter/widgets.dart';

import '../../model.dart';
import '../design.dart';

/// The league mark and name. Hold the mark for the review menu.
class LeagueTitle extends StatelessWidget {
  const LeagueTitle(this.league, {super.key, this.onLongPressMark, this.week});

  final League league;
  final VoidCallback? onLongPressMark;

  /// "Week 4", on This week only.
  final String? week;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: Row(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: onLongPressMark,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Ink.accent,
                borderRadius: Corners.r9,
              ),
              child: Text(league.mark, style: Txt.mark.tint(Ink.bar)),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: IgnorePointer(
            child: Text(
              league.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Txt.heading,
            ),
          ),
        ),
        if (week != null)
          IgnorePointer(
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Ink.card,
                borderRadius: Corners.pill,
              ),
              child: Text(
                week!.toUpperCase(),
                style: Txt.tagLarge.tint(Ink.soft),
              ),
            ),
          ),
      ],
    ),
  );
}
