import 'package:flutter/widgets.dart';

import '../design.dart';

/// One fact between two hairlines: a label and its value, or one sentence.
class FactRow extends StatelessWidget {
  const FactRow({
    super.key,
    this.label,
    required this.text,
    this.number,
    this.last = false,
  });

  /// Soft, at the start. Without it [text] starts the row.
  final String? label;
  final String text;

  /// After the text, in the accent colour.
  final String? number;

  /// The last row closes with a hairline too.
  final bool last;

  @override
  Widget build(BuildContext context) {
    const rule = BorderSide(color: Ink.rule);
    return Container(
      height: 64,
      decoration: BoxDecoration(
        border: Border(top: rule, bottom: last ? rule : BorderSide.none),
      ),
      child: Row(
        children: [
          if (label != null)
            Expanded(child: Text(label!, style: Txt.row.tint(Ink.soft))),
          Text(text, style: Txt.heading),
          if (number != null)
            Text(number!, style: Txt.numBest.tint(Ink.accentBright)),
        ],
      ),
    );
  }
}
