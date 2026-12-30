import 'package:flutter/widgets.dart';

import '../design.dart';

/// The invite code of a league, with the one action that copies it.
/// [copied] says so on the button for a moment.
class CodeCard extends StatelessWidget {
  const CodeCard({
    super.key,
    required this.code,
    required this.onCopy,
    this.copied = false,
  });

  final String code;
  final VoidCallback onCopy;
  final bool copied;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: const BoxDecoration(color: Ink.card, borderRadius: Corners.r20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ColumnLabel('Invite code'),
        const SizedBox(height: 8),
        Semantics(
          label: 'Invite code $code',
          excludeSemantics: true,
          child: Text(code, style: Txt.mono.tint(Ink.text)),
        ),
        const SizedBox(height: 14),
        PillButton(
          copied ? 'Copied' : 'Copy invite code',
          primary: false,
          height: Sizes.smallButton,
          onTap: onCopy,
        ),
      ],
    ),
  );
}
