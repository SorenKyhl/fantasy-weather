part of 'step_flow.dart';

/// A part of a page that moves with the page: in from the side, out to
/// the side. A higher [index] starts a little later, so that the parts of
/// a page come one after the other. Outside a flow it is its child.
class FlowPart extends StatelessWidget {
  const FlowPart({super.key, this.index = 0, required this.child});

  final int index;
  final Widget child;

  /// How far a part travels, and how much later each next part starts,
  /// as a share of the whole move.
  static const travel = 72.0;
  static const _late = 0.07, _most = 4;

  /// How much of the part is here, for the page's [presence].
  static double here(double presence, int index) {
    final late = (index < _most ? index : _most) * _late;
    return ((presence - late) / (1 - _most * _late)).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final scope = FlowScope.of(context);
    if (scope == null) return child;
    return AnimatedBuilder(
      animation: scope.presence,
      builder: (context, child) {
        final here = FlowPart.here(scope.presence.value, index);
        // Gone before it is half way out, so that two pages never read
        // as one. The same boxes at rest as on the way: the part keeps
        // its state.
        return Opacity(
          opacity: ((here - 0.3) / 0.7).clamp(0.0, 1.0),
          child: Transform.translate(
            offset: scope.reduced
                ? Offset.zero
                : Offset(scope.side * travel * (1 - here), 0),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}
