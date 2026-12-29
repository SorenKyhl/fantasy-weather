import 'package:flutter/widgets.dart';

import '../design.dart';

/// A 54-point Corners.pill: teal for the one action, slate for the other.
class PillButton extends StatelessWidget {
  const PillButton(
    this.text, {
    super.key,
    required this.onTap,
    this.primary = true,
    this.height = 54,
  });

  final String text;
  final VoidCallback? onTap;
  final bool primary;
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    label: text,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: height,
        padding: EdgeInsets.symmetric(horizontal: height < 54 ? 14 : 20),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: primary ? Ink.accent : Ink.card,
          borderRadius: Corners.pill,
        ),
        child: Text(
          text,
          maxLines: 1,
          style: (height < 54 ? Txt.smallBlack : Txt.button).tint(
            primary ? Ink.bar : Ink.text,
          ),
        ),
      ),
    ),
  );
}
