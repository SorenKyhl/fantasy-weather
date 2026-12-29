import 'package:flutter/widgets.dart';

import '../design.dart';

/// The title of a screen that has no tab, with one thing at its end.
class TitleRow extends StatelessWidget {
  const TitleRow(this.title, {super.key, this.quiet = false, this.trailing});

  final String title;

  /// Smaller and softer: the screen waits for someone else.
  final bool quiet;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 52,
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: quiet ? Txt.turnQuiet.tint(Ink.soft) : Txt.turn,
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}
