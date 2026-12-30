import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../motion.dart';

/// A row that keeps its key when a list changes its order: it slides from
/// where it was to where it is now. Its place is read in the column it is
/// in, so a scroll of the list is no move. A new order in the middle of a
/// slide starts from where the row is. With Reduce Motion the row fades in
/// at its new place.
class Moves extends StatefulWidget {
  const Moves({required Key super.key, required this.child});

  final Widget child;

  @override
  State<Moves> createState() => _MovesState();
}

class _MovesState extends State<Moves> with SingleTickerProviderStateMixin {
  late final _slide = AnimationController(
    vsync: this,
    duration: Motion.week,
    value: 1,
  );
  Offset? _place;
  Offset _from = Offset.zero;
  bool _reduced = false;

  // How far the row still is from its place.
  Offset get _left => _from * (1 - Motion.arrive.transform(_slide.value));

  void _read() {
    if (!mounted) return;
    final box = context.findRenderObject();
    final column = context.findAncestorRenderObjectOfType<RenderFlex>();
    if (box is! RenderBox || !box.hasSize || column == null) return;
    final now = box.localToGlobal(Offset.zero, ancestor: column);
    final before = _place;
    _place = now;
    if (before == null || before == now) return;
    _from = before - now + _left;
    _slide.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    _reduced = MediaQuery.disableAnimationsOf(context);
    // After each layout: is the row where it was?
    WidgetsBinding.instance.addPostFrameCallback((_) => _read());
    return AnimatedBuilder(
      animation: _slide,
      builder: (context, child) => _reduced
          ? Opacity(opacity: _slide.value, child: child)
          : Transform.translate(offset: _left, child: child),
      child: widget.child,
    );
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }
}
