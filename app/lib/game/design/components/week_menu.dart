import 'package:flutter/widgets.dart';

import '../design.dart';

/// One line of a menu.
class MenuEntry {
  const MenuEntry({
    required this.id,
    required this.title,
    this.detail,
    this.checked = false,
    this.accent = false,
  });

  final int id;
  final String title;

  /// At the end of the line: a result, or "Now".
  final String? detail;
  final bool checked;

  /// The detail is in the accent colour.
  final bool accent;
}

/// A pull-down menu drawn in Flutter, with the lines of the system menu.
/// It stands in where the system menu cannot run: in a widget test, and
/// until the native menu view exists.
class WeekMenu extends StatelessWidget {
  const WeekMenu({super.key, required this.entries, required this.onSelected});

  final List<MenuEntry> entries;
  final ValueChanged<int> onSelected;

  static const width = 250.0;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    decoration: const BoxDecoration(color: Ink.pop, borderRadius: Corners.r14),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, entry) in entries.indexed)
          Semantics(
            button: true,
            selected: entry.checked,
            label: [entry.title, ?entry.detail].join(', '),
            excludeSemantics: true,
            child: Tap(
              id: 'week_menu.week',
              data: {'chosen_week': entry.id},
              onTap: () => onSelected(entry.id),
              child: Container(
                height: 44,
                padding: const EdgeInsets.only(right: 16),
                decoration: i == 0
                    ? null
                    : const BoxDecoration(
                        border: Border(top: BorderSide(color: Ink.line)),
                      ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 40,
                      child: entry.checked
                          ? const Center(
                              child: GameIconView(
                                GameIcon.check,
                                color: Ink.text,
                              ),
                            )
                          : null,
                    ),
                    Expanded(child: Text(entry.title, style: Txt.row)),
                    if (entry.detail case final detail?)
                      Text(
                        detail,
                        style: Txt.body.tint(
                          entry.accent ? Ink.accentBright : Ink.soft,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
