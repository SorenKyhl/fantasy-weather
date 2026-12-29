import 'package:flutter/widgets.dart';

import '../design.dart';

/// The bar at the foot of a screen with no tab bar: one action.
class BottomBar extends StatelessWidget {
  const BottomBar({super.key, required this.inset, required this.child});

  /// The phone's own bottom inset.
  final double inset;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(Space.sheet, 14, Space.sheet, inset + 14),
    decoration: const BoxDecoration(
      color: Ink.ground,
      border: Border(top: BorderSide(color: Ink.rule)),
    ),
    child: child,
  );
}
