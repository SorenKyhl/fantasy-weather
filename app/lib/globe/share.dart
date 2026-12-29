import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter/services.dart' show MethodChannel;

/// Present the iOS share sheet and complete on dismissal, including cancel.
/// The optional iPad anchor is the global logical bounds of the share button.
Future<void> shareResult({
  required String text,
  Uint8List? png,
  Rect? sourceRect,
}) {
  return const MethodChannel('fantasy_weather/share')
      .invokeMethod<void>('shareResult', {
        'text': text,
        if (png != null) 'png': png,
        if (sourceRect != null)
          'sourceRect': [
            sourceRect.left,
            sourceRect.top,
            sourceRect.width,
            sourceRect.height,
          ],
      });
}
