import 'package:flutter/widgets.dart';

import '../design.dart';

/// One photo of the person's library in a grid: a square that the photo
/// fills. It comes in with a short fade when its picture is read.
class PhotoTile extends StatelessWidget {
  const PhotoTile({
    super.key,
    required this.id,
    required this.index,
    required this.picture,
    required this.onTap,
  });

  /// The control's name in the record. Its record has the place in the
  /// grid, never the photo.
  final String id;
  final int index;

  /// Null while the photo's page is on its way: an empty square.
  final ImageProvider? picture;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Photo ${index + 1}',
    excludeSemantics: true,
    child: Tap(
      id: id,
      data: {'index': index},
      onTap: picture == null ? null : onTap,
      press: true,
      child: ClipRRect(
        borderRadius: Corners.r6,
        child: ColoredBox(
          color: Ink.card,
          child: switch (picture) {
            null => const SizedBox.expand(),
            final picture => Image(
              image: picture,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              gaplessPlayback: true,
              frameBuilder: (context, child, frame, sync) => sync
                  ? child
                  : AnimatedOpacity(
                      opacity: frame == null ? 0 : 1,
                      duration: Motion.dim,
                      curve: Motion.ease,
                      child: child,
                    ),
              errorBuilder: (_, _, _) => const SizedBox.expand(),
            ),
          },
        ),
      ),
    ),
  );
}
