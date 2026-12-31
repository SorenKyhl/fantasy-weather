import 'package:flutter/widgets.dart';

import '../design.dart';

/// One line that offers one action: the best lineup, or Undo after a swap.
class ActionBanner extends StatelessWidget {
  const ActionBanner({
    super.key,
    required this.text,
    required this.action,
    required this.id,
    required this.onTap,
    this.lead,
    this.primary = true,
  });

  final String? lead;
  final String text, action;

  /// The name of the banner's button in the record.
  final String id;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) => Container(
    height: 52,
    padding: const EdgeInsets.only(left: 16, right: 8),
    decoration: const BoxDecoration(
      color: Ink.panel,
      borderRadius: Corners.r16,
    ),
    child: Row(
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                if (lead != null)
                  TextSpan(
                    text: lead,
                    style: const TextStyle(color: Ink.soft),
                  ),
                TextSpan(text: text),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Txt.small,
          ),
        ),
        const SizedBox(width: 8),
        PillButton(
          action,
          id: id,
          onTap: onTap,
          // Its action makes a change: the best lineup, or Undo.
          haptic: Haptic.confirm,
          primary: primary,
          height: Sizes.bannerButton,
        ),
      ],
    ),
  );
}
