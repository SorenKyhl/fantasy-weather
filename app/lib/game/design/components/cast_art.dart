import 'package:flutter/widgets.dart';

import '../../../globe/cast.dart';

/// A still picture of one of the game's 3D models: the mascot, a gauge, a
/// character, a city's toy. With a [label] it speaks; without one it is
/// decoration beside words that say the same.
class CastArt extends StatelessWidget {
  const CastArt(this.model, {super.key, required this.size, this.label});

  final CastModel model;
  final double size;
  final String? label;

  @override
  Widget build(BuildContext context) => Image.asset(
    model.art(points: size),
    width: size,
    height: size,
    fit: BoxFit.contain,
    semanticLabel: label,
    excludeFromSemantics: label == null,
  );
}
