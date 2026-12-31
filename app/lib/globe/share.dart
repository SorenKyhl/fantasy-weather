import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter/services.dart' show MethodChannel;

/// Only the completion flag and a bounded class of activity cross back.
typedef ShareOutcome = ({bool completed, String? activity});

/// Present the share sheet. Older platform implementations can return null.
/// The optional iPad anchor is the global logical bounds of the share button.
Future<ShareOutcome?> shareResult({
  required String text,
  Uint8List? png,
  Rect? sourceRect,
}) async {
  final result = await const MethodChannel('fantasy_weather/share')
      .invokeMethod<Object?>('shareResult', {
        'text': text,
        'png': ?png,
        if (sourceRect != null)
          'sourceRect': [
            sourceRect.left,
            sourceRect.top,
            sourceRect.width,
            sourceRect.height,
          ],
      });
  if (result is! Map || result['completed'] is! bool) return null;
  final activity = result['activity'];
  const allowed = {
    'copy',
    'save',
    'print',
    'airdrop',
    'messages',
    'mail',
    'other',
  };
  return (
    completed: result['completed'] as bool,
    activity: activity is String && allowed.contains(activity)
        ? activity
        : null,
  );
}
