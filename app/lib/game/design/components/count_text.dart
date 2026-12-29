import 'package:flutter/widgets.dart';

import '../design.dart';

/// A number with one decimal that counts to a new value when it changes.
/// With Reduce Motion it changes at once.
class CountText extends StatelessWidget {
  const CountText(this.value, {super.key, required this.style});

  final double value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: value),
    duration: Motion.unless(
      MediaQuery.disableAnimationsOf(context),
      Motion.week,
    ),
    curve: Motion.ease,
    builder: (context, shown, _) =>
        Text(shown.toStringAsFixed(1), maxLines: 1, style: style),
  );
}
