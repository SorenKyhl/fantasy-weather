import 'dart:async';

import 'package:flutter/widgets.dart';

import 'game_controller.dart';
import 'model.dart';
import 'parts.dart';
import 'theme.dart';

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
    _turn = Timer(const Duration(milliseconds: 280), () {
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
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SizedBox(
            height: 52,
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      done
                          ? 'Your 8 cities'
                          : _choosing == null
                          ? 'Your turn'
                          : '$_choosing is choosing…',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: nunito(
                        _choosing == null ? 28 : 20,
                        34,
                        weight: 900,
                        tracking: -0.01,
                        color: _choosing == null ? Ink.text : Ink.soft,
                      ),
                    ),
                  ),
                ),
                if (!done)
                  Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: Ink.tealWash,
                      borderRadius: pill,
                    ),
                    child: Text(
                      'PICK ${_mine.length + 1} OF $_need',
                      style: nunito(
                        11,
                        14,
                        weight: 900,
                        tracking: 0.08,
                        color: Ink.mint,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            reverse: _mine.length > 2,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            children: () {
              final strip = <Widget>[
                for (final name in _mine)
                  Container(
                    height: 32,
                    margin: const EdgeInsets.only(right: 5),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: Ink.teal,
                      borderRadius: pill,
                    ),
                    child: Text(
                      name,
                      style: nunito(13, 16, weight: 900, color: Ink.bar),
                    ),
                  ),
                for (var n = _mine.length + 1; n <= _need; n++)
                  Padding(
                    padding: const EdgeInsets.only(right: 5),
                    child: Center(child: _Open(n, next: n == _mine.length + 1)),
                  ),
              ];
              return _mine.length > 2 ? strip.reversed.toList() : strip;
            }(),
          ),
        ),
        if (!done)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Cities left',
                    style: nunito(15, 20, weight: 900),
                  ),
                ),
                const ColumnLabel('Usually, a week'),
              ],
            ),
          ),
        Expanded(
          child: IgnorePointer(
            ignoring: _choosing != null || done,
            child: AnimatedOpacity(
              opacity: _choosing == null ? 1 : 0.45,
              duration: const Duration(milliseconds: 120),
              child: ListView(
                key: const ValueKey('cities-left'),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final city in left)
                    _PickRow(
                      city: city,
                      selected: city.name == _selected,
                      onTap: () => setState(() => _selected = city.name),
                    ),
                ],
              ),
            ),
          ),
        ),
        Container(
          padding: EdgeInsets.fromLTRB(20, 14, 20, padding.bottom + 14),
          decoration: const BoxDecoration(
            color: Ink.ground,
            border: Border(top: BorderSide(color: Ink.rule)),
          ),
          child: done
              ? PillButton('Start', onTap: widget.game.back)
              : Opacity(
                  opacity: _selected == null ? 0.4 : 1,
                  child: PillButton(
                    _selected == null ? 'Pick a city' : 'Pick $_selected',
                    onTap: _selected == null ? null : _pick,
                  ),
                ),
        ),
      ],
    );
  }
}

class _PickRow extends StatelessWidget {
  const _PickRow({
    required this.city,
    required this.selected,
    required this.onTap,
  });

  final CityInfo city;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final usual = city.usual!.round();
    return Semantics(
      button: true,
      selected: selected,
      label: '${city.name}, ${city.usualKind.label}, usually $usual a week',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? const Color(0x1f00ceb8) : null,
            border: Border.all(
              color: selected ? Ink.teal : const Color(0x00000000),
              width: 1.5,
            ),
            borderRadius: const BorderRadius.all(Radius.circular(14)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  city.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: nunito(16, 22),
                ),
              ),
              SizedBox(
                width: 70,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SlotTag(Slot.values.byName(city.usualKind.name)),
                ),
              ),
              SizedBox(
                width: 40,
                child: Text(
                  '$usual',
                  textAlign: TextAlign.right,
                  style: inter(17, 22, weight: 900, tracking: -0.02),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A pick still to make: its number in a ring.
class _Open extends StatelessWidget {
  const _Open(this.number, {required this.next});

  final int number;
  final bool next;

  @override
  Widget build(BuildContext context) => Container(
    width: 22,
    height: 22,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      border: Border.all(color: next ? Ink.mint : Ink.line, width: 1.5),
      shape: BoxShape.circle,
    ),
    child: Text(
      '$number',
      style: inter(11, 14, color: next ? Ink.mint : Ink.dim),
    ),
  );
}
