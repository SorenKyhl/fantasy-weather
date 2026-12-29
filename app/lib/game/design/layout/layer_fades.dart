import 'package:flutter/widgets.dart';

import '../../sheet_motion.dart';

/// Fades a layer in or out and stops its touches while it is hidden.
class Shown extends StatelessWidget {
  const Shown({
    super.key,
    required this.shown,
    required this.time,
    required this.child,
  });

  final bool shown;
  final Duration time;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !shown,
    child: AnimatedOpacity(
      opacity: shown ? 1 : 0,
      duration: time,
      curve: Curves.easeOut,
      child: child,
    ),
  );
}

/// Fades with the sheet and stops taking touches while it is hidden.
class SheetFade extends StatelessWidget {
  const SheetFade({
    super.key,
    required this.sheet,
    required this.shownWhenOpen,
    required this.child,
  });

  final SheetMotion sheet;
  final bool shownWhenOpen;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: sheet.position,
    builder: (context, child) {
      final t = shownWhenOpen ? sheet.progress : 1 - sheet.progress;
      // The outgoing layer is gone by the halfway point.
      final opacity = ((t - 0.5) * 2).clamp(0.0, 1.0);
      return IgnorePointer(
        ignoring: opacity < 0.5,
        child: Opacity(opacity: opacity, child: child),
      );
    },
    child: child,
  );
}
