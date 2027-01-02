import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:image/image.dart' as img;

/// What the phone lets the app see of the person's photos.
enum PhotoAccess {
  all,

  /// Only the photos that the person chose in the system's question.
  limited,
  denied,
}

/// One photo of the library.
abstract class LibraryPhoto {
  String get id;

  /// Its picture for a part that is [pixels] on its shorter side.
  ImageProvider picture(int pixels);

  /// Its bytes, upright, at most [side] pixels on its longer side. Null
  /// when it cannot be read (deleted, or in the cloud with no connection).
  Future<Uint8List?> bytes(int side);
}

/// The person's photo library, newest first. The app asks the system for
/// it only in [open], which a tap on "Choose a photo" calls.
abstract class PhotoLibrary {
  /// Asks the system, the first time with its own question.
  Future<PhotoAccess> open();

  /// How many photos the app may see.
  int get count;

  /// The photos from [start] up to [end].
  Future<List<LibraryPhoto>> range(int start, int end);
}

/// Where a square picture lies in a photo: how far the person zoomed in
/// ([zoom] 1 shows the whole shorter side) and the centre of the square,
/// as parts of the photo's width and height.
@immutable
class PhotoCrop {
  const PhotoCrop({this.zoom = 1, this.x = 0.5, this.y = 0.5});

  final double zoom, x, y;

  /// The most that a person can zoom in.
  static const most = 4.0;

  /// The same crop with the square kept inside a photo of [aspect]
  /// (width by height), and the zoom kept in its range.
  PhotoCrop inside(double aspect) {
    final zoom = this.zoom.clamp(1.0, most);
    // The square's side, as a part of the width and of the height.
    final w = (aspect >= 1 ? 1 / aspect : 1.0) / zoom;
    final h = (aspect >= 1 ? 1.0 : aspect) / zoom;
    return PhotoCrop(
      zoom: zoom,
      x: x.clamp(w / 2, 1 - w / 2),
      y: y.clamp(h / 2, 1 - h / 2),
    );
  }
}

/// The side of a profile picture, and the most bytes that the backend
/// takes for one.
const avatarSide = 192, avatarBytes = 40960;

/// The square of [photo] that [crop] names, as a JPEG of [avatarSide]
/// pixels that the backend takes. Null when the bytes are no picture.
/// Pure Dart: run it with [compute], off the frame.
Uint8List? cropAvatar((Uint8List photo, PhotoCrop crop) job) {
  final (bytes, crop) = job;
  final picture = img.decodeImage(bytes);
  if (picture == null) return null;
  final upright = img.bakeOrientation(picture);
  final fit = crop.inside(upright.width / upright.height);
  final side = math.min(upright.width, upright.height) / fit.zoom;
  final square = img.copyCrop(
    upright,
    x: (fit.x * upright.width - side / 2).round(),
    y: (fit.y * upright.height - side / 2).round(),
    width: side.round(),
    height: side.round(),
  );
  final small = img.copyResize(
    square,
    width: avatarSide,
    height: avatarSide,
    interpolation: img.Interpolation.average,
  );
  // A picture with much detail can be over the limit: less quality then.
  for (final quality in const [82, 70, 55, 40]) {
    final out = img.encodeJpg(small, quality: quality);
    if (out.length <= avatarBytes) return out;
  }
  return null;
}
