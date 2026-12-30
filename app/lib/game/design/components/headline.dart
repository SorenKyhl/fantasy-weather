import 'package:flutter/widgets.dart';

import '../design.dart';

/// The headline of a first-run screen: capitals, slanted, one line for
/// each entry. The last line is teal.
class Headline extends StatelessWidget {
  const Headline(this.lines, {super.key, this.center = false});

  final List<String> lines;
  final bool center;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    label: lines.join(' '),
    excludeSemantics: true,
    child: Column(
      crossAxisAlignment: center
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        for (final (i, line) in lines.indexed)
          Text(
            line.toUpperCase(),
            textAlign: center ? TextAlign.center : TextAlign.start,
            style: Txt.headline.tint(
              i == lines.length - 1 ? Ink.accentBright : Ink.text,
            ),
          ),
      ],
    ),
  );
}
