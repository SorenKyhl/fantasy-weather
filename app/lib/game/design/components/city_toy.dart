import 'package:flutter/widgets.dart';

import '../../../globe/cast.dart';
import '../../../globe/city.dart';
import '../design.dart';

/// The picture of a city: its toy, or a keycap with three letters of its
/// name where the toy is not built yet. Decoration beside the city's name.
class CityToy extends StatelessWidget {
  const CityToy(this.name, {super.key, this.size = 44});

  /// The city's name, as the screens show it: "New Orleans".
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final model = CastModel.forCity(cityId(name));
    if (model != null) return CastArt(model, size: size);
    final letters = name.replaceAll(RegExp('[^A-Za-z]'), '');
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: Ink.second,
          borderRadius: Corners.r12,
        ),
        child: Text(
          letters
              .substring(0, letters.length < 3 ? letters.length : 3)
              .toUpperCase(),
          style: Txt.tag.tint(Ink.text),
        ),
      ),
    );
  }
}
