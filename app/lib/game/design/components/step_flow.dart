import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../design.dart';

part 'flow_action.dart';
part 'flow_ground.dart';
part 'flow_part.dart';
part 'flow_scope.dart';

/// The move from one page of a flow to the next. The pages share one
/// ground, one header and one action: those stay, and go to their new
/// place. Only what a page says moves: out to the side the person comes
/// from, in from the side they go to.
///
/// Each page has a spring of its own. A second change in the middle of a
/// move turns the springs round from where they are, with their speed: a
/// page that comes back is the same page, with its state.
///
/// With Reduce Motion nothing slides: the content fades, and the shared
/// parts are at their new place at once.
class StepFlow extends StatefulWidget {
  const StepFlow({
    super.key,
    required this.page,
    required this.order,
    required this.child,
  });

  /// What names the page: another value is another page.
  final Object page;

  /// The page's place in the flow. A page with a higher number comes in
  /// from the right.
  final int order;
  final Widget child;

  @override
  State<StepFlow> createState() => _StepFlowState();
}

class _StepFlowState extends State<StepFlow> with TickerProviderStateMixin {
  final _pages = <_Page>[];
  late final _ground = _Ground(this);
  bool _reduced = false;

  _Page get _live => _pages.last;
  late final _Page _first;

  @override
  void initState() {
    super.initState();
    _pages.add(_page(widget.page, widget.order, widget.child, 1));
    _first = _pages.first;
    _settle();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(StepFlow old) {
    super.didUpdateWidget(old);
    if (widget.page == _live.key) {
      _live.child = widget.child;
      return;
    }
    final before = _live;
    // A page that is on its way out comes back as itself.
    final back = _pages.where((p) => p.key == widget.page).firstOrNull;
    final next = back ?? _page(widget.page, widget.order, widget.child, 0);
    next
      ..child = widget.child
      ..live = true
      ..side = (next.order - before.order).sign.toDouble()
      ..from = before.shared;
    before
      ..live = false
      ..side = (before.order - next.order).sign.toDouble();
    _pages
      ..remove(next)
      ..add(next);
    _send(next, 1);
    _send(before, 0);
    // A page that comes back says nothing new about its ground.
    _settle();
  }

  void _send(_Page page, double to) {
    final presence = page.presence;
    if (_reduced) {
      // A short fade, no spring.
      presence.animateTo(to, duration: Motion.quick);
      return;
    }
    presence.animateWith(
      SpringSimulation(
        Motion.flow,
        presence.value,
        to,
        presence.velocity,
        tolerance: _near,
      ),
    );
  }

  static const _near = Tolerance(distance: 0.002, velocity: 0.02);

  // A page that stops away from the screen leaves the flow, on the frame
  // that it stops.
  _Page _page(Object key, int order, Widget child, double presence) {
    late final _Page page;
    final moves = AnimationController.unbounded(vsync: this, value: presence);
    moves.addStatusListener((status) {
      if (!mounted || status.isAnimating || page.live) return;
      setState(() => _pages.remove(page));
      // After the frame: the page's parts still listen to it.
      WidgetsBinding.instance.addPostFrameCallback((_) => moves.dispose());
    });
    return page = _Page(key, order, child, moves);
  }

  // A page said where the top of its ground is.
  void _groundAt(_Page page, double top) {
    if (page.ground == top) return;
    page.ground = top;
    if (page.live) _settle();
  }

  // After this frame the ground goes to the place that the live page
  // gave it. A page with no ground sends it below the screen.
  void _settle() {
    final page = _live;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(page, _live)) return;
      final first = !_ground.placed;
      _ground.go(
        page.ground,
        below: MediaQuery.sizeOf(context).height,
        // The page that the flow starts with has its ground in place.
        // For a later one the ground comes up from below the screen.
        jump: _reduced || first && identical(page, _first),
      );
      if (first) setState(() {});
    });
  }

  @override
  void dispose() {
    for (final page in _pages) {
      page.presence.dispose();
    }
    _ground.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      // The one ground of every page: it takes the touches that fall on
      // it, so that none goes to the globe under it.
      _ground.build(),
      for (final page in _pages)
        KeyedSubtree(
          key: ValueKey(page.key),
          child: IgnorePointer(
            ignoring: !page.live,
            child: ExcludeSemantics(
              excluding: !page.live,
              child: FlowScope._(
                page,
                this,
                live: page.live,
                side: page.side,
                reduced: _reduced,
                child: page.child,
              ),
            ),
          ),
        ),
    ],
  );
}
