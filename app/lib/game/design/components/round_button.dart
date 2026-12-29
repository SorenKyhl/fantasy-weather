import 'package:flutter/widgets.dart';

import '../design.dart';

/// A round button with one icon: back, expand, add.
class RoundButton extends StatelessWidget {
  const RoundButton(
    this.icon, {
    super.key,
    required this.label,
    required this.onTap,
    this.size = 36,
    this.color = Ink.card,
    this.ink = Ink.text,
  });

  final GameIcon icon;
  final String label;
  final VoidCallback onTap;
  final double size;
  final Color color, ink;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: label,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      // The drawn circle is [size]. The target is 44.
      child: SizedBox.square(
        dimension: 44,
        child: Center(
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: GameIconView(icon, color: ink),
          ),
        ),
      ),
    ),
  );
}
