import 'package:flutter/widgets.dart';

/// Draws [children] almost clear, with no touch and no words for a screen
/// reader. One such draw at an idle moment puts their pictures, glyphs and
/// shaders on the GPU, so the first real frame that shows them does not pay
/// for that. The host removes it again after a few frames.
class WarmUp extends StatelessWidget {
  const WarmUp({super.key, required this.children});

  final List<Widget> children;

  /// The least that is still drawn: one step of 255.
  static const _faint = 1 / 255;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: Opacity(
        opacity: _faint,
        child: Stack(fit: StackFit.expand, children: children),
      ),
    ),
  );
}
