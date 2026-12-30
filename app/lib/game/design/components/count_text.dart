import 'package:flutter/widgets.dart';

import '../design.dart';

/// A number that rolls to a new value, digit by digit: up when it grows,
/// down when it falls. Only the digits that change move, each in its own
/// column, and every digit has one width. Its colour and its width move
/// with it. With Reduce Motion the digits cross-fade in place.
class CountText extends StatefulWidget {
  const CountText(
    this.value, {
    super.key,
    required this.style,
    this.text,
    this.end = false,
  });

  /// What says which way the digits roll. Null is nothing to compare.
  final double? value;

  /// What shows. Without it, [value] with one decimal.
  final String? text;
  final TextStyle style;

  /// The number keeps its right edge when it gets longer, not its left.
  final bool end;

  @override
  State<CountText> createState() => _CountTextState();
}

class _CountTextState extends State<CountText>
    with SingleTickerProviderStateMixin {
  late final _roll = AnimationController(
    vsync: this,
    duration: Motion.week,
    value: 1,
  );
  bool _up = true;
  String _from = '';

  static String _shown(CountText widget) =>
      widget.text ?? (widget.value ?? 0).toStringAsFixed(1);

  @override
  void didUpdateWidget(CountText old) {
    super.didUpdateWidget(old);
    final before = _shown(old), after = _shown(widget);
    if (before == after) return;
    final was = old.value, now = widget.value;
    if (was != null && now != null && was != now) _up = now > was;
    // A new value in the middle of a roll starts from the number that the
    // roll was going to.
    _from = before;
    _roll.forward(from: 0);
  }

  @override
  void dispose() {
    _roll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = _shown(widget);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final time = Motion.unless(reduced, Motion.week);
    return Semantics(
      label: text,
      excludeSemantics: true,
      // The colour moves with the digits: the leader gets bright.
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: widget.style.color),
        duration: time,
        builder: (context, color, _) {
          final style = widget.style.tabular.tint(color!);
          final digits = AnimatedBuilder(
            animation: _roll,
            builder: (context, _) => _roll.value == 1
                // At rest: one line of text.
                ? Text(text, maxLines: 1, softWrap: false, style: style)
                : _columns(text, style, reduced),
          );
          // A digit more or a digit less: the width moves too.
          return reduced
              ? digits
              : AnimatedSize(
                  duration: time,
                  curve: Motion.arrive,
                  alignment: widget.end
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: digits,
                );
        },
      ),
    );
  }

  // The number in columns, each in its place from the right: tenths stay
  // tenths when the number gets longer.
  Widget _columns(String text, TextStyle style, bool reduced) {
    final t = Motion.arrive.transform(_roll.value);
    // Up: the new digit comes from below and the old one leaves above.
    final way = reduced ? 0.0 : (_up ? 1.0 : -1.0);
    Widget digit(String char) =>
        Text(char, maxLines: 1, softWrap: false, style: style);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < text.length; i++)
          () {
            final back = text.length - i;
            final old = back <= _from.length ? _from[_from.length - back] : '';
            if (old == text[i]) return digit(text[i]);
            return ClipRect(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  FractionalTranslation(
                    translation: Offset(0, way * (1 - t)),
                    child: Opacity(opacity: t, child: digit(text[i])),
                  ),
                  Positioned.fill(
                    child: FractionalTranslation(
                      translation: Offset(0, -way * t),
                      child: Opacity(
                        opacity: 1 - t,
                        child: Center(child: digit(old)),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }(),
      ],
    );
  }
}
