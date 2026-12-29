import 'package:flutter/widgets.dart';

import '../../model.dart';
import '../design.dart';

/// The league mark and name. Hold the mark for the review menu.
class LeagueTitle extends StatelessWidget {
  const LeagueTitle(
    this.league, {
    super.key,
    this.onLongPressMark,
    this.trailing,
  });

  final League league;
  final VoidCallback? onLongPressMark;

  /// At the end of the row: the week chip, on This week only.
  final Widget? trailing;

  static const height = 44.0;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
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
        ?trailing,
      ],
    ),
  );
}
