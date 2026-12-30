import 'package:flutter/widgets.dart';

import '../design.dart';

/// A quiet second way, as words alone: "Look around first".
class TextLink extends StatelessWidget {
  const TextLink(this.text, {super.key, required this.onTap});

  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: text,
    excludeSemantics: true,
    child: Tap(
      onTap: onTap,
      child: SizedBox(
        height: 44,
        child: Center(
          widthFactor: 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(text, style: Txt.small.tint(Ink.accentBright)),
          ),
        ),
      ),
    ),
  );
}
