import 'dart:async';

import 'package:flutter/widgets.dart';

import 'design/design.dart';
import 'game_controller.dart';
import 'model.dart';

/// Before the season: the teams pick eight cities each, in turn. No tab bar.
/// The other teams take the best city left, by its usual points.
class PickPage extends StatefulWidget {
  const PickPage({super.key, required this.game, required this.padding});

  final GameController game;
  final EdgeInsets padding;

  @override
  State<PickPage> createState() => _PickPageState();
}

class _PickPageState extends State<PickPage> {
  static const _need = 8;
  final _mine = <String>[];
  final _taken = <String>{};
  String? _selected;

  /// The team that picks now. Null on my turn.
  String? _choosing;
  Timer? _turn;

  League get _league => widget.game.league!;

  List<CityInfo> get _left => [
    for (final city in _league.cities.values)
      if (!_taken.contains(city.name) && city.usual != null) city,
  ]..sort((a, b) => b.usual!.compareTo(a.usual!));

  @override
  void dispose() {
    _turn?.cancel();
    super.dispose();
  }

  void _pick() {
    final name = _selected;
    if (name == null) return;
    setState(() {
      _mine.add(name);
      _taken.add(name);
      _selected = null;
    });
    if (_mine.length < _need) _others(0);
  }

  /// Each other team takes a city, one after the other.
  void _others(int at) {
    final teams = [
      for (final row in _league.table)
        if (row.id != _league.you) row.name,
    ];
    if (at >= teams.length) {
      setState(() => _choosing = null);
      return;
    }
    setState(() => _choosing = teams[at]);
    _turn = Timer(Motion.draftTurn, () {
      if (!mounted) return;
      final left = _left;
      if (left.isNotEmpty) _taken.add(left.first.name);
      _others(at + 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final done = _mine.length == _need;
    // At the end the list is the manager's own eight, in pick order.
    final left = done
        ? [for (final name in _mine) _league.cities[name]!]
        : _left;
    final padding = widget.padding;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: padding.top),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.screen),
          child: TitleRow(
            done
                ? 'Your 8 cities'
                : _choosing == null
                ? 'Your turn'
                : '$_choosing is picking…',
            quiet: _choosing != null,
            trailing: done
                ? null
                : CapsPill('Pick ${_mine.length + 1} of $_need', accent: true),
          ),
        ),
        SizedBox(
          height: Sizes.strip,
          child: ListView(
            scrollDirection: Axis.horizontal,
            reverse: _mine.length > 2,
            padding: const EdgeInsets.symmetric(
              horizontal: Space.s16,
              vertical: Space.s10,
            ),
            children: () {
              final strip = <Widget>[
                for (final name in _mine)
                  Padding(
                    padding: const EdgeInsets.only(right: Space.s6),
                    child: PickChip(name),
                  ),
                for (var n = _mine.length + 1; n <= _need; n++)
                  Padding(
                    padding: const EdgeInsets.only(right: Space.s6),
                    child: Center(
                      child: PickSlot(n, next: n == _mine.length + 1),
                    ),
                  ),
              ];
              return _mine.length > 2 ? strip.reversed.toList() : strip;
            }(),
          ),
        ),
        if (!done)
          const Padding(
            padding: EdgeInsets.fromLTRB(
              Space.screen,
              Space.s4,
              Space.screen,
              0,
            ),
            child: GroupTitle('Cities left', 'Usually, a week'),
          ),
        Expanded(
          child: IgnorePointer(
            ignoring: _choosing != null || done,
            child: AnimatedOpacity(
              opacity: _choosing == null ? 1 : 0.45,
              duration: Motion.dim,
              child: ListView(
                key: const ValueKey('cities-left'),
                padding: const EdgeInsets.symmetric(horizontal: Space.s16),
                children: [
                  for (final city in left)
                    PickRow(
                      city: city,
                      selected: city.name == _selected,
                      onTap: () => setState(() => _selected = city.name),
                    ),
                ],
              ),
            ),
          ),
        ),
        BottomBar(
          inset: padding.bottom,
          child: done
              ? PillButton('Done', onTap: widget.game.back)
              : Opacity(
                  opacity: _selected == null ? 0.4 : 1,
                  child: PillButton(
                    _selected == null ? 'Pick a city' : 'Pick $_selected',
                    haptic: Haptic.confirm,
                    onTap: _selected == null ? null : _pick,
                  ),
                ),
        ),
      ],
    );
  }
}
