part of 'step_flow.dart';

/// The one action of a page: the next page's action starts where this one
/// is and goes to its own place, and the words change on the way. A page
/// that is on its way out does not show it. Outside a flow it is its
/// child.
class FlowAction extends StatelessWidget {
  const FlowAction({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = FlowScope.of(context);
    if (scope == null) return child;
    scope.shared.actionLook = child;
    final before = scope.from?.actionLook;
    return Visibility.maintain(
      visible: scope.live,
      child: _ActionMove(
        scope: scope,
        child: before == null
            ? child
            : Stack(
                fit: StackFit.passthrough,
                children: [
                  child,
                  // The words of the page before, on their way out.
                  Positioned.fill(
                    child: AnimatedBuilder(
                      animation: scope.presence,
                      // Gone: not in the page any more.
                      builder: (context, old) => scope.presence.value < _Gone.at
                          ? old!
                          : const SizedBox.shrink(),
                      child: IgnorePointer(
                        child: ExcludeSemantics(
                          child: FadeTransition(
                            opacity: _Gone(scope.presence),
                            child: before,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

// Seen at the start, gone at a third of the way.
class _Gone extends Animation<double> with AnimationWithParentMixin<double> {
  _Gone(this.parent);

  @override
  final Animation<double> parent;

  @override
  double get value => (1 - parent.value / at).clamp(0.0, 1.0);

  /// How far the page has come when the old words are gone.
  static const at = 1 / 3;
}

class _ActionMove extends SingleChildRenderObjectWidget {
  const _ActionMove({required this.scope, super.child});

  final FlowScope scope;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderActionMove(scope);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderActionMove renderObject,
  ) => renderObject.scope = scope;
}

class _RenderActionMove extends RenderProxyBox {
  _RenderActionMove(this._scope);

  FlowScope _scope;
  set scope(FlowScope value) {
    if (attached) _scope.presence.removeListener(markNeedsPaint);
    _scope = value;
    if (attached) _scope.presence.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  // How far from its own place the action is drawn now.
  Offset _shift = Offset.zero;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _scope.presence.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _scope.presence.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final own = localToGlobal(Offset.zero) & size;
    final from = _scope.from?.action;
    final left = 1 - _scope.presence.value.clamp(0.0, 1.0);
    _shift = from == null || _scope.reduced || !_scope.live
        ? Offset.zero
        : Offset(0, (from.top - own.top) * left);
    // Where the person sees it: the next page starts from here.
    if (_scope.live) _scope.shared.action = own.shift(_shift);
    super.paint(context, offset + _shift);
  }

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    transform.translateByDouble(_shift.dx, _shift.dy, 0, 1);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintOffset(
        offset: _shift,
        position: position,
        hitTest: (result, position) =>
            super.hitTestChildren(result, position: position),
      );
}
