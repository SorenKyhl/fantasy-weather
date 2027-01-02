import 'package:flutter/widgets.dart';

import '../design.dart';

/// How far the person is on the way into a league: [done] of [of] ticks,
/// as a snow gauge fills. A change fills or empties the ticks one after
/// the other. [from] is what the page before showed: the ticks start
/// there.
class StepTicks extends StatelessWidget {
  const StepTicks({super.key, required this.done, this.of = 5, this.from});

  final int done, of;
  final int? from;

  // A tick that is full or empty is one box. A tick on its way has its
  // full part cut to the box's round corners.
  static Widget _tick(double part) => Container(
    width: 36,
    height: 8,
    margin: const EdgeInsets.only(right: 4),
    clipBehavior: part > 0 && part < 1 ? Clip.antiAlias : Clip.none,
    alignment: Alignment.centerLeft,
    decoration: BoxDecoration(
      color: part < 1 ? Ink.second : Ink.notice,
      borderRadius: Corners.r3,
    ),
    child: part > 0 && part < 1
        ? FractionallySizedBox(
            widthFactor: part,
            heightFactor: 1,
            child: const ColoredBox(color: Ink.notice),
          )
        : null,
  );

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Step $done of $of',
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: (from ?? done).toDouble(), end: done.toDouble()),
      duration: Motion.unless(
        MediaQuery.disableAnimationsOf(context),
        Motion.grow,
      ),
      curve: Motion.arrive,
      builder: (context, full, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < of; i++) _tick((full - i).clamp(0.0, 1.0)),
        ],
      ),
    ),
  );
}
