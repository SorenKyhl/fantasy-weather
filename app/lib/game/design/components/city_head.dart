import 'package:flutter/widgets.dart';

import '../../format.dart';
import '../../model.dart';
import '../design.dart';

/// The head of the city card: the name, the place (a tap explains it), whose
/// city it is, and its points.
class CityHead extends StatelessWidget {
  const CityHead({
    super.key,
    required this.city,
    required this.owner,
    required this.score,
    required this.onTag,
  });

  final RosterCity city;

  /// The other team's name, on their cities.
  final String? owner;
  final double? score;
  final VoidCallback onTag;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              city.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Txt.cityTitle,
            ),
            // The tag is 22 high. The padding makes the target 44.
            Semantics(
              button: true,
              label: city.slot.label,
              excludeSemantics: true,
              child: Tap(
                id: 'city.slot_tag',
                data: {'city': city.name},
                onTap: onTag,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 14, right: 24),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SlotTag(city.slot, large: true),
                      if (owner != null) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            // "Jet Streamers’ city", "Dew Point Dynasty’s city".
                            '$owner${owner!.endsWith('s') ? '’' : '’s'} city',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Txt.link.tint(Ink.soft),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      // A city without points has no number here: its line says why.
      if (score != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                points(score),
                style: Txt.numCity.tint(
                  owner == null ? Ink.accentBright : Ink.text,
                ),
              ),
              const SizedBox(width: 5),
              Text('pts', style: Txt.small.tint(Ink.soft)),
            ],
          ),
        ),
    ],
  );
}
