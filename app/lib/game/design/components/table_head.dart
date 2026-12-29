import 'package:flutter/widgets.dart';

import '../design.dart';

/// The column labels over the table. Widths match [StandingRow].
class TableHead extends StatelessWidget {
  const TableHead({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        SizedBox(
          width: 80,
          child: Align(
            alignment: Alignment.centerRight,
            child: ColumnLabel('Won–Lost'),
          ),
        ),
        SizedBox(
          width: 64,
          child: Align(
            alignment: Alignment.centerRight,
            child: ColumnLabel('Points'),
          ),
        ),
      ],
    ),
  );
}
