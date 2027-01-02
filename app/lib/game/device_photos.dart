import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:photo_manager/photo_manager.dart';

import 'photos.dart';

/// The phone's photo library through the `photo_manager` plugin: pictures
/// only, newest first, none of the Hidden album. The only file that
/// imports the plugin.
class DevicePhotos implements PhotoLibrary {
  // The plugin's own order is the newest first, by the day a photo was
  // made, and it leaves the Hidden album out.
  static final _newestFirst = FilterOptionGroup(orders: const [OrderOption()]);

  int _count = 0;

  @override
  int get count => _count;

  @override
  Future<PhotoAccess> open() async {
    final PermissionState state;
    try {
      state = await PhotoManager.requestPermissionExtend(
        requestOption: const PermissionRequestOption(
          androidPermission: AndroidPermission(
            type: RequestType.image,
            mediaLocation: false,
          ),
        ),
      );
    } on PlatformException {
      return PhotoAccess.denied;
    } on MissingPluginException {
      return PhotoAccess.denied;
    }
    final access = switch (state) {
      PermissionState.authorized => PhotoAccess.all,
      PermissionState.limited => PhotoAccess.limited,
      _ => PhotoAccess.denied,
    };
    _count = access == PhotoAccess.denied
        ? 0
        : await PhotoManager.getAssetCount(
            type: RequestType.image,
            filterOption: _newestFirst,
          );
    return access;
  }

  @override
  Future<List<LibraryPhoto>> range(int start, int end) async => [
    for (final asset in await PhotoManager.getAssetListRange(
      start: start,
      end: end,
      type: RequestType.image,
      filterOption: _newestFirst,
    ))
      _DevicePhoto(asset),
  ];
}

class _DevicePhoto implements LibraryPhoto {
  const _DevicePhoto(this.asset);

  final AssetEntity asset;

  @override
  String get id => asset.id;

  @override
  ImageProvider picture(int pixels) => _Thumbnail(asset, pixels);

  @override
  Future<Uint8List?> bytes(int side) async {
    try {
      return await asset.thumbnailDataWithOption(
        ThumbnailOption(size: ThumbnailSize.square(side), quality: _quality),
      );
    } on PlatformException {
      return null;
    }
  }
}

const _quality = 88;

/// A photo at a small size, read from the system upright. The image cache
/// keeps it.
@immutable
class _Thumbnail extends ImageProvider<_Thumbnail> {
  const _Thumbnail(this.asset, this.pixels);

  final AssetEntity asset;
  final int pixels;

  @override
  Future<_Thumbnail> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Thumbnail key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final bytes = await asset.thumbnailDataWithOption(
      ThumbnailOption.ios(
        size: ThumbnailSize.square(pixels),
        quality: _quality,
        // The shorter side has the size: the part crops the rest.
        resizeContentMode: ResizeContentMode.fill,
      ),
    );
    if (bytes == null || bytes.isEmpty) {
      throw StateError('No picture for ${asset.id}');
    }
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) =>
      other is _Thumbnail &&
      other.asset.id == asset.id &&
      other.pixels == pixels;

  @override
  int get hashCode => Object.hash(asset.id, pixels);
}
