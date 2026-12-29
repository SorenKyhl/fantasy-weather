import 'dart:ui';

import 'package:flutter/widgets.dart';

import '../../game_controller.dart';
import '../design.dart';

class GameTabBar extends StatelessWidget {
  const GameTabBar({
    super.key,
    required this.height,
    required this.current,
    required this.glass,
    required this.onChanged,
  });

  final double height;
  final GameTab current;

  /// Over the live globe the bar is glass. Over the lists it is solid.
  final bool glass;
  final ValueChanged<GameTab> onChanged;

  static const _icons = {
    GameTab.week: GameIcon.week,
    GameTab.cities: GameIcon.cities,
    GameTab.league: GameIcon.league,
  };

  @override
  Widget build(BuildContext context) {
    final bar = Container(
      height: height,
      color: glass ? Ink.glassBar : Ink.bar,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      alignment: Alignment.topCenter,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          for (final tab in GameTab.values)
            Semantics(
              button: true,
              selected: tab == current,
              label: tab.label,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(tab),
                child: SizedBox(
                  width: 96,
                  height: 48,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      GameIconView(
                        _icons[tab]!,
                        color: tab == current ? Ink.accent : Ink.dim,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tab.label,
                        style: Txt.tab.tint(
                          tab == current ? Ink.accent : Ink.dim,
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
    if (!glass) return bar;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: bar,
      ),
    );
  }
}
