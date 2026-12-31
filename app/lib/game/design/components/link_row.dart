import 'package:flutter/widgets.dart';

import '../design.dart';

/// A full-width row that opens something: text, then a chevron.
class LinkRow extends StatelessWidget {
  const LinkRow({
    super.key,
    required this.child,
    required this.id,
    required this.label,
    required this.onTap,
  });

  final Widget child;
  final String label;

  /// The control's name in the record.
  final String id;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: Tap(
      id: id,
      onTap: onTap,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 10),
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
