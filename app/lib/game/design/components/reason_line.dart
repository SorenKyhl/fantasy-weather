import 'package:flutter/widgets.dart';

import '../design.dart';

/// One sentence that explains, with room for a second line. [quiet] is an
/// explanation the person asked for, in place of the reason.
class ReasonLine extends StatelessWidget {
  const ReasonLine(this.text, {super.key, this.quiet = false});

  final String text;
  final bool quiet;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: Align(
      alignment: Alignment.topLeft,
      child: Semantics(
        liveRegion: true,
        child: Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Txt.lead.tint(quiet ? Ink.soft : Ink.text),
        ),
      ),
    ),
  );
}
