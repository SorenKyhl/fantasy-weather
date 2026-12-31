import 'package:flutter/widgets.dart';

import '../design.dart';

/// Gives the screen to a moment of the cast, and takes it back. While
/// [lines] is set the page under it fades to the live globe, where the
/// actors play, and [lines] stand over them as one headline. The page
/// stays built, with its scroll and its state, and it still takes a tap:
/// a tap ends the moment at once ([onSkip]) and counts for what it hit.
class MomentStage extends StatelessWidget {
  const MomentStage({
    super.key,
    required this.lines,
    required this.top,
    required this.onSkip,
    required this.child,
  });

  /// The headline of the moment that plays. Null: no moment, the page.
  final List<String>? lines;

  /// The highest point that the actors reach, in points from the top of a
  /// screen of that size. The headline ends over it, whatever its length:
  /// a long one gets smaller, and none goes under the status bar.
  final double Function(Size screen) top;
  final VoidCallback onSkip;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final lines = this.lines;
    final page = AnimatedOpacity(
      opacity: lines == null ? 1 : 0,
      duration: Motion.stage,
      curve: Motion.ease,
      child: child,
    );
    // The page is always the first part, in a moment and out of one: it
    // is never built again at a moment's edge, and it keeps its state.
    return Stack(
      fit: StackFit.expand,
      children: [
        page,
        if (lines != null)
          // Over the page, and clear: it hears the finger and lets the
          // touch go on to the page under it.
          TouchWatch(
            id: 'moment.skip',
            onTouch: onSkip,
            child: LayoutBuilder(
              builder: (context, box) {
                final safe = MediaQuery.paddingOf(context).top + Space.s8;
                final foot = top(box.biggest) - Cues.headGap;
                return Padding(
                  padding: EdgeInsets.fromLTRB(
                    Space.s24,
                    safe,
                    Space.s24,
                    // Never less room than one small line.
                    box.maxHeight -
                        (foot < safe + Space.s36 ? safe + Space.s36 : foot),
                  ),
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: IgnorePointer(
                        child: Headline(lines, center: true),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
