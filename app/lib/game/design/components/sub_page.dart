import 'package:flutter/widgets.dart';

import '../design.dart';

/// A page above a tab: back, a title, then its list.
class SubPage extends StatelessWidget {
  const SubPage({
    super.key,
    required this.title,
    required this.onBack,
    required this.padding,
    required this.children,
    this.link,
  });

  final String title;
  final VoidCallback onBack;
  final EdgeInsets padding;
  final List<Widget> children;
  final (String, VoidCallback)? link;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(height: padding.top),
      _PageHeader(title: title, onBack: onBack, link: link),
      Expanded(
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 8, 16, padding.bottom + 16),
          children: children,
        ),
      ),
    ],
  );
}

class _PageHeader extends StatelessWidget {
  const _PageHeader({required this.title, required this.onBack, this.link});

  final String title;
  final VoidCallback onBack;
  final (String, VoidCallback)? link;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 12, right: 16),
    child: SizedBox(
      height: 48,
      child: Row(
        children: [
          RoundButton(
            GameIcon.back,
            id: 'page.back',
            label: 'Back',
            onTap: onBack,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Txt.pageTitle,
            ),
          ),
          if (link case (final text, final action)?)
            Semantics(
              button: true,
              label: text,
              excludeSemantics: true,
              child: Tap(
                id: 'page.link',
                onTap: action,
                child: SizedBox(
                  height: 44,
                  child: Center(
                    child: Text(text, style: Txt.link.tint(Ink.accentBright)),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
