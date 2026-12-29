import 'package:flutter/widgets.dart';

import '../design.dart';

/// The handle of a sheet.
class Grabber extends StatelessWidget {
  const Grabber({super.key});

  static const height = 20.0;

  @override
  Widget build(BuildContext context) => const SizedBox(
    height: height,
    child: Center(
      child: SizedBox(
        width: 36,
        height: 5,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Ink.grabber,
            borderRadius: Corners.pill,
          ),
        ),
      ),
    ),
  );
}
