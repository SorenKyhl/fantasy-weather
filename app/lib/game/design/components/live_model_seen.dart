part of 'live_model.dart';

// Says where its child is on the screen, on each frame that paints it.
class _Seen extends SingleChildRenderObjectWidget {
  const _Seen({required this.onSeen, super.child});

  final void Function(Rect place, double scale) onSeen;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSeen(onSeen);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderSeen renderObject,
  ) => renderObject.onSeen = onSeen;
}

class _RenderSeen extends RenderProxyBox {
  _RenderSeen(this.onSeen);

  void Function(Rect place, double scale) onSeen;

  @override
  void paint(PaintingContext context, Offset offset) {
    // With the scale of a part that a small screen made smaller.
    final place = MatrixUtils.transformRect(
      getTransformTo(null),
      Offset.zero & size,
    );
    onSeen(place, size.height == 0 ? 1 : place.height / size.height);
    super.paint(context, offset);
  }
}
