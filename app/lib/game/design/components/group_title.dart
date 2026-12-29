import 'package:flutter/widgets.dart';

import '../design.dart';

/// The title of a group of rows, and the label of its number column.
class GroupTitle extends StatelessWidget {
  const GroupTitle(this.title, this.column, {super.key});

  final String title;
  final String? column;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: Text(title, style: Txt.bodyBlack)),
        if (column != null) ColumnLabel(column!),
      ],
    ),
  );
}
