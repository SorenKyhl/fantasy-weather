import 'package:flutter/widgets.dart';

import '../design.dart';

/// Why the last tap changed nothing, in the notice colour.
class NoticeLine extends StatelessWidget {
  const NoticeLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
    child: Semantics(
      liveRegion: true,
      child: Text(text, style: Txt.small.tint(Ink.notice)),
    ),
  );
}
