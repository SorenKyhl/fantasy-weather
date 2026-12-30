import 'package:flutter/widgets.dart';

import '../design.dart';

/// How far the person is on the way into a league: [done] of [of] ticks,
/// as a snow gauge fills.
class StepTicks extends StatelessWidget {
  const StepTicks({super.key, required this.done, this.of = 5});

  final int done, of;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Step $done of $of',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < of; i++)
          Container(
            width: 36,
            height: 8,
            margin: const EdgeInsets.only(right: 4),
            decoration: BoxDecoration(
              color: i < done ? Ink.notice : Ink.second,
              borderRadius: Corners.r3,
            ),
          ),
      ],
    ),
  );
}
