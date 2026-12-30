import 'package:flutter/widgets.dart';

import '../design.dart';

/// A part that comes and goes: a banner, a line of notice, a "Saved" mark.
/// It grows from [origin] and makes its room as it grows, so the parts
/// after it move and never jump. It leaves the way it came. Give each
/// [child] a key: another key is another part. With Reduce Motion it fades.
class Appear extends StatelessWidget {
  const Appear({
    super.key,
    required this.child,
    this.origin = Alignment.topCenter,
    this.room = true,
  });

  /// Null is nothing: the part that was here leaves.
  final Widget? child;

  /// Where it grows from.
  final Alignment origin;

  /// It makes its own room in a column. False where its room is kept.
  final bool room;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: reduced ? Motion.quick : Motion.grow,
      switchInCurve: Motion.arrive,
      switchOutCurve: Motion.ease,
      layoutBuilder: (current, previous) =>
          Stack(alignment: origin, children: [...previous, ?current]),
      transitionBuilder: (child, shown) {
        final faded = FadeTransition(opacity: shown, child: child);
        if (reduced) return faded;
        final grown = ScaleTransition(
          scale: Tween(begin: Motion.small, end: 1.0).animate(shown),
          alignment: origin,
          child: faded,
        );
        return room
            ? SizeTransition(sizeFactor: shown, alignment: origin, child: grown)
            : grown;
      },
      child: child ?? const SizedBox.shrink(),
    );
  }
}
