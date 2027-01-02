import 'package:flutter/widgets.dart';

import '../design.dart';

/// One step on the way into a league: Back and the progress at the top,
/// the step's own parts in a list that scrolls, and its one action at the
/// foot, above the keyboard. [below] is a quiet second way, under it.
///
/// In a [StepFlow] the ground, Back, the progress and the action are the
/// flow's shared parts: they stay while the list gives its place to the
/// next page's list.
class StepPage extends StatelessWidget {
  const StepPage({
    super.key,
    required this.padding,
    required this.children,
    required this.action,
    this.onBack,
    this.step,
    this.below,
    this.center = false,
  });

  final EdgeInsets padding;
  final VoidCallback? onBack;

  /// How many of the five ticks are full. Null shows none.
  final int? step;
  final List<Widget> children;
  final Widget action;
  final Widget? below;

  /// True puts parts that are shorter than their room in the middle of
  /// it. Parts that are longer scroll, as always.
  final bool center;

  static const _list = EdgeInsets.fromLTRB(
    Space.screen,
    Space.s12,
    Space.screen,
    Space.s16,
  );

  @override
  Widget build(BuildContext context) {
    final flow = FlowScope.of(context);
    final parts = [
      for (final (i, child) in children.indexed)
        FlowPart(index: i, child: child),
    ];
    final page = Padding(
      padding: EdgeInsets.only(
        top: padding.top,
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (flow != null) const FlowGround(full: true),
          StepHeader(onBack: onBack, step: step),
          Expanded(
            child: center
                ? LayoutBuilder(
                    builder: (context, box) => SingleChildScrollView(
                      padding: _list,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: box.maxHeight - _list.vertical,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: parts,
                        ),
                      ),
                    ),
                  )
                : ListView(padding: _list, children: parts),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              Space.screen,
              0,
              Space.screen,
              // Clear of the keyboard, and of the home indicator.
              below == null ? padding.bottom + 14 : 10,
            ),
            child: FlowAction(child: action),
          ),
          if (below != null)
            Padding(
              padding: EdgeInsets.only(bottom: padding.bottom),
              child: Center(child: FlowPart(index: 2, child: below!)),
            ),
        ],
      ),
    );
    // Alone, the page has its own ground. In a flow the ground is the
    // flow's, under every page.
    return flow == null ? ColoredBox(color: Ink.ground, child: page) : page;
  }
}

/// Back and the progress of a step, 52 points high. In a [StepFlow] it is
/// a shared part: it stays from page to page, the ticks fill from what
/// the page before showed, and a page on its way out does not show it.
class StepHeader extends StatelessWidget {
  const StepHeader({super.key, this.onBack, this.step});

  final VoidCallback? onBack;

  /// How many of the five ticks are full. Null shows none.
  final int? step;

  @override
  Widget build(BuildContext context) {
    final flow = FlowScope.of(context);
    final from = flow?.from;
    flow?.shared
      ?..step = step
      ..back = onBack != null;
    return Visibility.maintain(
      visible: flow?.live ?? true,
      child: SizedBox(
        height: 52,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.s12),
          child: Row(
            children: [
              if (onBack != null)
                _Shown(
                  // Back was there on the page before: it stays.
                  flow: from == null || from.back ? null : flow,
                  child: RoundButton(
                    GameIcon.back,
                    id: 'step.back',
                    label: 'Back',
                    color: Ink.second,
                    onTap: onBack!,
                  ),
                ),
              const SizedBox(width: 12),
              if (step != null)
                _Shown(
                  flow: from == null || from.step != null ? null : flow,
                  child: StepTicks(
                    done: step!,
                    from: from == null ? null : from.step ?? 0,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// A shared part that the page before did not have: it comes in with the
// page, in its place.
class _Shown extends StatelessWidget {
  const _Shown({required this.flow, required this.child});

  /// Null: the part was there before, and stays as it is.
  final FlowScope? flow;
  final Widget child;

  @override
  Widget build(BuildContext context) => flow == null
      ? child
      : FadeTransition(opacity: flow!.presence, child: child);
}
