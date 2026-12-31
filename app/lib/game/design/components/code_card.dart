import 'package:flutter/widgets.dart';

import '../design.dart';

/// The invite code of a league, large enough to read aloud, in two groups
/// of three. One button copies it ([copied] says so) and one shares it.
class CodeCard extends StatelessWidget {
  const CodeCard({
    super.key,
    required this.code,
    required this.onCopy,
    this.onShare,
    this.copied = false,
  });

  final String code;
  final VoidCallback onCopy;
  final VoidCallback? onShare;

  /// "K7M 2QX" for "K7M2QX". A code of another length shows as it is.
  static String spaced(String code) =>
      code.length == 6 ? '${code.substring(0, 3)} ${code.substring(3)}' : code;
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
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(spaced(code), style: Txt.amount),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: PillButton(
                copied ? 'Copied' : 'Copy',
                primary: false,
                height: Sizes.smallButton,
                id: 'invite.copy',
                onTap: onCopy,
              ),
            ),
            if (onShare != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: PillButton(
                  'Share',
                  height: Sizes.smallButton,
                  id: 'invite.share',
                  onTap: onShare,
                ),
              ),
            ],
          ],
        ),
      ],
    ),
  );
}
