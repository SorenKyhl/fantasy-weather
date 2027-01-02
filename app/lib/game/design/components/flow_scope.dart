part of 'step_flow.dart';

// One page of the flow: the live one, or one on its way out.
class _Page {
  _Page(this.key, this.order, this.child, this.presence);

  final Object key;
  final int order;
  Widget child;

  /// 0 is away, 1 is here.
  final AnimationController presence;

  /// The side where away is: -1 left, 1 right.
  double side = 0;
  bool live = true;

  /// The shared parts as this page shows them, for the page after it.
  final shared = FlowShared();

  /// The shared parts of the page before it: where this page's start.
  FlowShared? from;

  /// The top of this page's ground, in points from the top of the flow.
  double? ground;
}

/// The parts of a page that the next page takes over.
class FlowShared {
  /// The action, where it is on the screen, and how it looks.
  Rect? action;
  Widget? actionLook;

  /// The ticks that are full, and whether Back shows.
  int? step;
  bool back = false;
}

/// What a page of a [StepFlow] knows about the move that plays.
class FlowScope extends InheritedWidget {
  const FlowScope._(
    this._page,
    this._flow, {
    required this.live,
    required this.side,
    required this.reduced,
    required super.child,
  });

  final _Page _page;
  final _StepFlowState _flow;

  /// The page that stays. The other one is on its way out.
  final bool live;

  /// Where away is for this page: -1 left, 1 right, 0 for the first.
  final double side;
  final bool reduced;

  /// 0 is away, 1 is here. It can pass 1 by a hair.
  Animation<double> get presence => _page.presence;

  /// The shared parts of this page, and of the page before it.
  FlowShared get shared => _page.shared;
  FlowShared? get from => _page.from;

  /// The page says where the top of its ground is, in points from the
  /// top of the screen.
  void groundAt(double top) => _flow._groundAt(_page, top);

  /// Opens a round window in the ground at [oval], in points of the
  /// screen, for [owner]: the live globe shows through it. Null closes it.
  void window(Object owner, Rect? oval) => _flow._ground.window(owner, oval);

  /// Changes while this page or the ground moves.
  Listenable get motion => Listenable.merge([presence, _flow._ground.top]);

  /// True when this page is the live one, in its place, on a ground
  /// that is still.
  bool get settled =>
      live && presence.value > 0.995 && !_flow._ground.top.isAnimating;

  static FlowScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FlowScope>();

  @override
  bool updateShouldNotify(FlowScope old) =>
      live != old.live || side != old.side || reduced != old.reduced;
}
