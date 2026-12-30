import 'package:flutter/widgets.dart';

import 'design/design.dart';
import 'gallery.dart';
import 'model.dart';

/// The gallery: review only, from League, Settings.
class GalleryPage extends StatelessWidget {
  const GalleryPage({
    super.key,
    required this.league,
    required this.onBack,
    required this.padding,
  });

  final League league;
  final VoidCallback onBack;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => SubPage(
    title: 'Components (${galleryEntries.length})',
    onBack: onBack,
    padding: padding,
    children: [
      for (final entry in galleryEntries) ...[
        ColumnLabel('${entry.component} · ${entry.state}'),
        const Gap.h(Space.s8),
        entry.build(league),
        const Gap.h(Space.s24),
      ],
    ],
  );
}
