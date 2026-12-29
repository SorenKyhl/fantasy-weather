import 'package:flutter/widgets.dart';

import '../design.dart';

/// A small heading over a column of numbers.
class ColumnLabel extends StatelessWidget {
  const ColumnLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text.toUpperCase(), maxLines: 1, style: Txt.tag.tint(Ink.dim));
}
