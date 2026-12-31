import 'package:flutter/widgets.dart';

import '../../../globe/cast.dart';
import '../design.dart';

/// A profile picture in a circle: a character's bust, or the person's own
/// [photo]. The chosen one has a teal ring.
class AvatarDot extends StatelessWidget {
  const AvatarDot(
    this.model, {
    super.key,
    this.size = 44,
    this.selected = false,
    this.id,
    this.onTap,
    this.photo,
  }) : assert(
         onTap == null || id != null,
         'A dot that can be tapped has a name',
       );

  final CastModel model;
  final double size;
  final bool selected;
  final VoidCallback? onTap;

  /// The control's name in the record, where the dot can be tapped.
  final String? id;

  /// The person's own photo, in place of the character.
  final ImageProvider? photo;

  /// The eight characters, in the order of the boards.
  static const characters = [
    CastModel.snowmanAvatar,
    CastModel.penguinAvatar,
    CastModel.sunAvatar,
    CastModel.dropAvatar,
    CastModel.boltAvatar,
    CastModel.bearAvatar,
    CastModel.cactusAvatar,
    CastModel.yetiAvatar,
  ];

  /// "snowmanAvatar" is "Snowman".
  static String nameOf(CastModel model) {
    final name = model.name.replaceAll('Avatar', '');
    return name[0].toUpperCase() + name.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Ink.well,
        border: Border.all(
          width: size > 60 ? 3 : 2,
          color: selected ? Ink.accent : Ink.line,
        ),
      ),
      child: photo == null
          ? CastArt(model, size: size)
          : Image(
              image: photo!,
              width: size,
              height: size,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
            ),
    );
    return Semantics(
      button: onTap != null,
      selected: selected,
      label: photo == null ? nameOf(model) : 'Your photo',
      excludeSemantics: true,
      child: onTap == null
          ? dot
          : Tap(
              id: id!,
              data: {'character': model.name},
              onTap: onTap,
              child: dot,
            ),
    );
  }
}
