import 'package:flutter/widgets.dart';

import '../design.dart';

/// A word in capitals on a small fill: a place, "YOU", "FREE".
class TagPill extends StatelessWidget {
  const TagPill(
    this.text, {
    super.key,
    required this.fill,
    this.ink = Ink.bar,
    this.size = TagSize.small,
  });

  final String text;
  final Color fill, ink;
  final TagSize size;

  @override
  Widget build(BuildContext context) => Container(
    height: size.height,
    padding: EdgeInsets.symmetric(horizontal: size.inset),
    decoration: BoxDecoration(color: fill, borderRadius: Corners.r6),
    child: Center(
      widthFactor: 1,
      child: Text(text.toUpperCase(), maxLines: 1, style: size.style.tint(ink)),
    ),
  );
}

enum TagSize {
  /// Beside a name in a table.
  tiny(18, 6, Txt.tagTiny),

  /// In a list row.
  small(20, 7, Txt.tag),

  /// At the head of a card or a sheet.
  large(22, 8, Txt.tagLarge);

  const TagSize(this.height, this.inset, this.style);
  final double height, inset;
  final TextStyle style;
}
