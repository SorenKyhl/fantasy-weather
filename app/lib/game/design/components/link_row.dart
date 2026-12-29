import 'package:flutter/widgets.dart';

import '../design.dart';

/// A full-width row that opens something: text, then a chevron.
class LinkRow extends StatelessWidget {
  const LinkRow({
    super.key,
    required this.child,
    required this.label,
    required this.onTap,
    this.height = 44,
    this.padding = 10,
  });

  final Widget child;
  final String label;
  final VoidCallback onTap;
  final double height, padding;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: height,
        padding: EdgeInsets.symmetric(horizontal: padding),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Ink.rule)),
        ),
        child: Row(
          children: [
            Expanded(child: child),
            const GameIconView(GameIcon.forward, color: Ink.dim),
          ],
        ),
      ),
    ),
  );
}
