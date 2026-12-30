import 'package:flutter/widgets.dart';

import '../design.dart';

/// A small crown balanced on a top corner of [child]: the winner's score of
/// a week that ended. [end] puts it on the right corner, tilted out. It
/// fades in and out with [on], and takes no room.
class Crowned extends StatelessWidget {
  const Crowned({
    super.key,
    required this.on,
    required this.end,
    required this.child,
  });

  final bool on, end;
  final Widget child;

  static const _tilt = 0.42;

  @override
  Widget build(BuildContext context) {
    final time = Motion.unless(
      MediaQuery.disableAnimationsOf(context),
      Motion.week,
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: -5,
          left: end ? null : -9,
          right: end ? -9 : null,
          child: ExcludeSemantics(
            child: AnimatedOpacity(
              opacity: on ? 1 : 0,
              duration: time,
              curve: Motion.ease,
              child: AnimatedScale(
                scale: on ? 1 : Motion.small,
                duration: time,
                curve: Motion.arrive,
                child: Transform.rotate(
                  angle: end ? _tilt : -_tilt,
                  child: const GameIconView(GameIcon.crown, color: Ink.crown),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
