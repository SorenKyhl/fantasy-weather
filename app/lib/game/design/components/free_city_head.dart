import 'package:flutter/widgets.dart';

import '../design.dart';

/// The head of the swap sheet: a free city and the app's guess for it.
class FreeCityHead extends StatelessWidget {
  const FreeCityHead({super.key, required this.name, required this.guess});

  final String name, guess;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Txt.sheetTitle,
            ),
            const SizedBox(height: 6),
            const Align(
              alignment: Alignment.centerLeft,
              child: TagPill(
                'Free',
                fill: Ink.accentWash,
                ink: Ink.accentBright,
                size: TagSize.large,
              ),
            ),
          ],
        ),
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(guess, style: Txt.numHero.tint(Ink.accentBright)),
          const SizedBox(height: 2),
          Text('App’s guess', style: Txt.caption.tint(Ink.soft)),
        ],
      ),
    ],
  );
}
