import 'package:flutter/widgets.dart';

import '../design.dart';

/// One step on the way into a league: Back and the progress at the top,
/// the step's own parts in a list that scrolls, and its one action at the
/// foot, above the keyboard. [below] is a quiet second way, under it.
class StepPage extends StatelessWidget {
  const StepPage({
    super.key,
    required this.padding,
    required this.children,
    required this.action,
    this.onBack,
    this.step,
    this.below,
  });

  final EdgeInsets padding;
  final VoidCallback? onBack;

  /// How many of the five ticks are full. Null shows none.
  final int? step;
  final List<Widget> children;
  final Widget action;
  final Widget? below;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Ink.ground,
    child: Padding(
      padding: EdgeInsets.only(
        top: padding.top,
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 52,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.s12),
              child: Row(
                children: [
                  if (onBack != null)
                    RoundButton(
                      GameIcon.back,
                      id: 'step.back',
                      label: 'Back',
                      color: Ink.second,
                      onTap: onBack!,
                    ),
                  const SizedBox(width: 12),
                  if (step != null) StepTicks(done: step!),
                ],
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                Space.screen,
                Space.s12,
                Space.screen,
                Space.s16,
              ),
              children: children,
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              Space.screen,
              0,
              Space.screen,
              // Clear of the keyboard, and of the home indicator.
              below == null ? padding.bottom + 14 : 10,
            ),
            child: action,
          ),
          if (below != null)
            Padding(
              padding: EdgeInsets.only(bottom: padding.bottom),
              child: Center(child: below),
            ),
        ],
      ),
    ),
  );
}
