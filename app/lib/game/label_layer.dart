import 'package:flutter/widgets.dart';

import 'design/design.dart';
import 'format.dart';
import 'game_controller.dart';
import 'model.dart';

/// The labels on the globe: the selected city and each team's best city,
/// each beside its bar, in the part of the screen that is clear.
class LabelLayer extends StatefulWidget {
  const LabelLayer({
    super.key,
    required this.game,
    required this.league,
    required this.clearTop,
    required this.clearBottom,
    required this.reduced,
  });

  final GameController game;
  final League league;

  /// The room that other things take at the top and at the bottom.
  final double clearTop, clearBottom;
  final bool reduced;

  @override
  State<LabelLayer> createState() => _LabelLayerState();
}

class _LabelLayerState extends State<LabelLayer> {
  // The last positions the globe reported, kept for the fade out.
  Map<String, Offset> _anchors = const {};
  final _leaders = Leaders();

  @override
  void dispose() {
    _leaders.dispose();
    super.dispose();
  }

  /// Labels only for the selected city and each team's best, and only where
  /// the globe says the bar is. They fade while the camera moves, because
  /// positions arrive when it rests.
  @override
  Widget build(BuildContext context) {
    final game = widget.game, league = widget.league;
    final clearTop = widget.clearTop, clearBottom = widget.clearBottom;
    final anchors = game.globe.anchors;
    if (anchors != null) _anchors = anchors;
    // In rank order: the selection, then my best city, then theirs. A
    // label that finds no free place gives way to the ones before it.
    final shown = <RosterCity>{
      ?game.find(game.globe.selected),
      ?topScorer(league.home, game.filter),
      ?topScorer(league.away, game.filter),
    }.where((city) => _anchors.containsKey(city.name)).toList();
    final names = {for (final city in shown) city.name};
    return IgnorePointer(
      ignoring: anchors == null,
      child: AnimatedOpacity(
        opacity: anchors == null ? 0 : 1,
        duration: Motion.unless(
          widget.reduced,
          anchors == null ? Motion.labelsOut : Motion.labelsIn,
        ),
        curve: Curves.easeOut,
        child: CustomPaint(
          painter: LeaderPainter(_leaders),
          child: CustomMultiChildLayout(
            delegate: LabelLayout(
              _leaders,
              [for (final city in shown) _anchors[city.name]!],
              [
                for (final entry in _anchors.entries)
                  if (!names.contains(entry.key)) entry.value,
              ],
              EdgeInsets.fromLTRB(Space.s8, clearTop, Space.s8, clearBottom),
            ),
            children: [
              for (final (i, city) in shown.indexed)
                LayoutId(
                  id: i,
                  child: CityLabel(
                    name: city.name,
                    value: switch (city.shown?.points) {
                      final value? => points(value),
                      null => null,
                    },
                    mine: game.isMine(city.name),
                    onTap: () => game.openCity(city.name, from: 'label'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
