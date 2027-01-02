import 'package:flutter/widgets.dart';

import '../../format.dart';
import '../design.dart';

/// A city in a list of all cities: one line under its name, the app's guess,
/// and an action when it is free.
class FreeRow extends StatelessWidget {
  const FreeRow({
    super.key,
    required this.name,
    required this.line,
    required this.guess,
    this.onAdd,
    this.mint = false,
  });

  final String name;
  final String? line;
  final double? guess;
  final VoidCallback? onAdd;

  /// The line under the name is "Free".
  final bool mint;

  /// The column at the end, where the action sits.
  static const actionWidth = 52.0;

  @override
  Widget build(BuildContext context) => Container(
    height: 60,
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: Ink.rule)),
    ),
    child: Row(
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: CityToy(name),
        ),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Txt.row,
              ),
              if (line != null)
                Text(
                  line!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Txt.caption.tint(mint ? Ink.accentBright : Ink.soft),
                ),
            ],
          ),
        ),
        SizedBox(
          width: 56,
          child: Text(
            points(guess),
            textAlign: TextAlign.right,
            style: Txt.numRowWin,
          ),
        ),
        SizedBox(
          width: actionWidth,
          child: onAdd == null
              ? null
              : Align(
                  alignment: Alignment.centerRight,
                  child: RoundButton(
                    GameIcon.plus,
                    id: 'free.add',
                    data: {'city': name},
                    label: 'Swap in $name',
                    onTap: onAdd!,
                    color: Ink.accent,
                    ink: Ink.bar,
                  ),
                ),
        ),
      ],
    ),
  );
}
