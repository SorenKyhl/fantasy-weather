import 'package:flutter/widgets.dart';

import '../design.dart';

/// The teams of a league that waits: for each team that is in, its
/// manager's picture or a mark with two letters; an empty ring for each
/// seat that is open.
class SeatDots extends StatelessWidget {
  const SeatDots({
    super.key,
    required this.names,
    required this.seats,
    this.photos = const {},
  });

  /// The teams that are in, in seat order.
  final List<String> names;
  final int seats;

  /// A team's own picture, by its place in [names]. It takes the place
  /// of the two letters.
  final Map<int, ImageProvider> photos;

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
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < names.length ? Ink.accent : null,
              border: i < names.length
                  ? null
                  : Border.all(color: Ink.line, width: 1.5),
            ),
            child: switch (photos[i]) {
              final photo? => Image(
                image: photo,
                width: 34,
                height: 34,
                fit: BoxFit.cover,
              ),
              null when i < names.length => Text(
                _mark(names[i]),
                style: Txt.tag.tint(Ink.bar),
              ),
              null => null,
            },
          ),
      ],
    ),
  );
}
