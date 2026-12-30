import 'package:flutter/widgets.dart';

import '../design.dart';

/// The teams of a league that waits: one mark with two letters for each
/// team that is in, an empty ring for each seat that is open.
class SeatDots extends StatelessWidget {
  const SeatDots({super.key, required this.names, required this.seats});

  /// The teams that are in, in seat order.
  final List<String> names;
  final int seats;

  static String _mark(String name) => name
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .take(2)
      .map((word) => word[0].toUpperCase())
      .join();

  @override
  Widget build(BuildContext context) => Semantics(
    label:
        '${names.length} of $seats teams'
        '${names.isEmpty ? '' : ': ${names.join(', ')}'}',
    excludeSemantics: true,
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < seats; i++)
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < names.length ? Ink.accent : null,
              border: i < names.length
                  ? null
                  : Border.all(color: Ink.line, width: 1.5),
            ),
            child: i < names.length
                ? Text(_mark(names[i]), style: Txt.tag.tint(Ink.bar))
                : null,
          ),
      ],
    ),
  );
}
