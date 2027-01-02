import 'package:flutter/widgets.dart';

import '../design.dart';

/// One side of a row of This week, on two lines, so that a long name
/// stays whole on a narrow phone: the city's toy at the outer edge with
/// its name beside it, and under the name its [score], at the tag.
class WeekSide extends StatelessWidget {
  const WeekSide(
    this.city, {
    super.key,
    required this.left,
    required this.bright,
    required this.score,
  });

  final String city;

  /// My side. False is the other team's, which is the same thing turned
  /// round.
  final bool left;

  /// The name is white: this side is ahead, or it is mine and not behind.
  final bool bright;
  final Widget score;

  /// The size of the toy, and the height of each of the two lines.
  static const toy = 30.0, line = 22.0;

  @override
  Widget build(BuildContext context) {
    final cells = [
      CityToy(city, size: toy),
      const SizedBox(width: 6),
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: left
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.end,
          children: [
            SizedBox(
              height: line,
              child: Align(
                alignment: left ? Alignment.centerLeft : Alignment.centerRight,
                child: Text(
                  city,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Txt.body.tint(bright ? Ink.text : Ink.soft),
                ),
              ),
            ),
            // Half of the tag's column lies on each side.
            Padding(
              padding: EdgeInsets.only(
                left: left ? 0 : WeekRow.tagWidth / 2,
                right: left ? WeekRow.tagWidth / 2 : 0,
              ),
              child: SizedBox(
                height: line,
                child: Align(
                  alignment: left
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: score,
                ),
              ),
            ),
          ],
        ),
      ),
    ];
    return SizedBox(
      height: WeekRow.height,
      child: Row(children: left ? cells : cells.reversed.toList()),
    );
  }
}
