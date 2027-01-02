import 'package:flutter/widgets.dart';

import '../../../globe/cast.dart';
import '../design.dart';

/// The seats of a league that waits, on a card, four to a row: for each team that is
/// in, its manager's picture or character over the team's name; for each
/// seat that is open, an empty ring.
class SeatDots extends StatelessWidget {
  const SeatDots({
    super.key,
    required this.names,
    required this.seats,
    this.photos = const {},
    this.characters = const {},
  });

  /// The teams that are in, in seat order.
  final List<String> names;
  final int seats;

  /// A team's own picture, by its place in [names].
  final Map<int, ImageProvider> photos;

  /// A team's character, by its place in [names]. The snowman stands for
  /// a team with none.
  final Map<int, CastModel> characters;

  static const _dot = 56.0, _each = 4;

  @override
  Widget build(BuildContext context) => Semantics(
    label:
        '${names.length} of $seats joined'
        '${names.isEmpty ? '' : ': ${names.join(', ')}'}',
    excludeSemantics: true,
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: Ink.card,
        borderRadius: Corners.r20,
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              children: [
                const Expanded(child: ColumnLabel('Players')),
                ColumnLabel('${names.length} of $seats joined'),
              ],
            ),
          ),
          for (var row = 0; row * _each < seats; row++)
            Padding(
              padding: EdgeInsets.only(top: row == 0 ? 0 : 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = row * _each; i < (row + 1) * _each; i++)
                    Expanded(
                      child: i >= seats
                          ? const SizedBox()
                          : Column(
                              children: [
                                if (i < names.length)
                                  AvatarDot(
                                    characters[i] ?? CastModel.snowmanAvatar,
                                    size: _dot,
                                    photo: photos[i],
                                  )
                                else
                                  Container(
                                    width: _dot,
                                    height: _dot,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Ink.line,
                                        width: 1.5,
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: 6),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  child: Text(
                                    i < names.length ? names[i] : 'Open',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: Txt.small.tint(
                                      i < names.length ? Ink.text : Ink.dim,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
