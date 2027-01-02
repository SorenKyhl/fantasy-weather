import 'package:flutter/widgets.dart';

import '../../photos.dart';
import '../design.dart';

/// A photo under a round window, for a profile picture: the person moves
/// it with one finger and zooms it with two, and the window shows what the
/// picture will be. The photo never leaves an empty part in the window.
class CropView extends StatelessWidget {
  const CropView({
    super.key,
    required this.id,
    required this.picture,
    required this.aspect,
    required this.crop,
    required this.window,
    required this.onChanged,
  });

  /// The control's name in the record.
  final String id;
  final ImageProvider picture;

  /// The photo's width by its height.
  final double aspect;
  final PhotoCrop crop;

  /// The window's width, in points. It is in the middle of this part.
  final double window;
  final ValueChanged<PhotoCrop> onChanged;

  /// The photo's size on the screen at this zoom: its shorter side fills
  /// the window at zoom 1.
  Size get _shown => Size(
    window * crop.zoom * (aspect > 1 ? aspect : 1),
    window * crop.zoom * (aspect > 1 ? 1 : 1 / aspect),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final centre = box.biggest.center(Offset.zero);
      final shown = _shown;
      return Semantics(
        label: 'Your photo. Move it with one finger, zoom with two.',
        child: Pinch(
          id: id,
          onChange: (moved, spread, at) {
            final zoom = (crop.zoom * spread).clamp(1.0, PhotoCrop.most);
            final grew = zoom / crop.zoom;
            // The point under the fingers stays under them while it zooms.
            final from = at - centre;
            onChanged(
              PhotoCrop(
                zoom: zoom,
                x:
                    crop.x +
                    (from.dx * (1 - 1 / grew) - moved.dx / grew) / shown.width,
                y:
                    crop.y +
                    (from.dy * (1 - 1 / grew) - moved.dy / grew) / shown.height,
              ).inside(aspect),
            );
          },
          child: Stack(
            children: [
              Positioned(
                left: centre.dx - crop.x * shown.width,
                top: centre.dy - crop.y * shown.height,
                width: shown.width,
                height: shown.height,
                child: Image(
                  image: picture,
                  fit: BoxFit.fill,
                  gaplessPlayback: true,
                  excludeFromSemantics: true,
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _Window(window)),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// The veil over the photo, with the round window in its middle and a
/// ring at the window's edge.
class _Window extends CustomPainter {
  const _Window(this.width);

  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final hole = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: width / 2,
    );
    canvas
      ..drawPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRect(Offset.zero & size),
          Path()..addOval(hole),
        ),
        Paint()..color = Ink.veil,
      )
      ..drawOval(
        hole,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = Ink.accent,
      );
  }

  @override
  bool shouldRepaint(_Window old) => old.width != width;
}
