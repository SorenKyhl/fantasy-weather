part of 'step_flow.dart';

/// The top edge of a page's ground: put it where the ground starts. The
/// flow draws the ground from there down, and moves it when the next page
/// starts at another height. [full] is a ground over the whole screen.
class FlowGround extends LeafRenderObjectWidget {
  const FlowGround({super.key, this.full = false});

  final bool full;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFlowGround(FlowScope.of(context), full);

  @override
  void updateRenderObject(
    BuildContext context,
    // The render object is this file's own.
    // ignore: library_private_types_in_public_api
    covariant _RenderFlowGround renderObject,
  ) {
    renderObject
      ..scope = FlowScope.of(context)
      ..full = full
      ..markNeedsPaint();
  }
}

class _RenderFlowGround extends RenderBox {
  _RenderFlowGround(this.scope, this.full);

  FlowScope? scope;
  bool full;

  @override
  void performLayout() => size = constraints.constrain(Size.zero);

  @override
  void paint(PaintingContext context, Offset offset) {
    // Above the screen's top, so that its round corners do not show.
    scope?.groundAt(full ? -Corners.sheet.y : localToGlobal(Offset.zero).dy);
  }
}

// The one ground of a flow's pages: where its top edge is, and the round
// windows in it. A 3D model of the globe's cast shows through a window.
class _Ground {
  _Ground(TickerProvider vsync)
    : top = AnimationController.unbounded(vsync: vsync);

  final AnimationController top;

  /// The windows, by what opened each, in points of the screen.
  final windows = ValueNotifier<Map<Object, Rect>>(const {});

  /// False before the first page said where its ground is.
  bool placed = false;
  bool _gone = false;

  void window(Object owner, Rect? oval) {
    if (windows.value[owner] == oval) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_gone) return;
      windows.value = {
        for (final entry in windows.value.entries)
          if (entry.key != owner) entry.key: entry.value,
        owner: ?oval,
      };
    });
  }

  // Sends the top edge [to] its place: at once with [jump], or with the
  // flow's spring. No place is [below] the screen.
  void go(double? to, {required double below, required bool jump}) {
    final first = !placed;
    placed = true;
    final end = to ?? below;
    if (jump) {
      top.value = end;
      return;
    }
    if (first) top.value = below;
    if (top.value == end) return;
    top.animateWith(
      SpringSimulation(
        Motion.flow,
        top.value,
        end,
        top.velocity,
        tolerance: const Tolerance(distance: 0.5, velocity: 1),
      ),
    );
  }

  void dispose() {
    _gone = true;
    windows.dispose();
    top.dispose();
  }

  // It takes the touches that fall on it, so that none goes to the globe
  // under it.
  Widget build() => AnimatedBuilder(
    animation: top,
    builder: (context, ground) => Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      top: placed ? top.value : null,
      height: placed ? null : 0,
      child: ground!,
    ),
    child: AbsorbPointer(
      child: CustomPaint(painter: _GroundPainter(top, windows)),
    ),
  );
}

// Draws the ground, with round upper corners and its windows cut out.
class _GroundPainter extends CustomPainter {
  _GroundPainter(this.top, this.windows)
    : super(repaint: Listenable.merge([top, windows]));

  final Animation<double> top;
  final ValueListenable<Map<Object, Rect>> windows;

  @override
  void paint(Canvas canvas, Size size) {
    var ground = Path()..addRRect(Corners.sheetTop.toRRect(Offset.zero & size));
    for (final oval in windows.value.values) {
      // The painter's box starts at the top of the ground. A window
      // that is above the ground cuts nothing.
      ground = Path.combine(
        PathOperation.difference,
        ground,
        Path()..addOval(oval.shift(Offset(0, -top.value))),
      );
    }
    canvas.drawPath(ground, Paint()..color = Ink.ground);
  }

  @override
  bool shouldRepaint(_GroundPainter old) => false;
}
