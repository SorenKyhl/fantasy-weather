import 'package:flutter/widgets.dart';

import '../design.dart';

/// The title of a tab, one line under it, and a "Saved" mark at its end.
class ScreenTitle extends StatelessWidget {
  const ScreenTitle(this.title, {super.key, this.note, this.saved = false});

  final String title;

  /// A deadline, in the notice colour.
  final String? note;
  final bool saved;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 60,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Txt.screenTitle),
              const SizedBox(height: 2),
              if (note != null) Text(note!, style: Txt.small.tint(Ink.notice)),
            ],
          ),
        ),
        // "Saved" grows from the end of the title's line.
        Appear(
          origin: Alignment.centerRight,
          room: false,
          child: !saved
              ? null
              : Semantics(
                  key: const ValueKey('saved'),
                  liveRegion: true,
                  child: SizedBox(
                    height: 32,
                    child: Row(
                      children: [
                        const GameIconView(
                          GameIcon.check,
                          color: Ink.accentBright,
                        ),
                        const SizedBox(width: 4),
                        Text('Saved', style: Txt.note.tint(Ink.accentBright)),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    ),
  );
}
