import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What the phone is, for each event and each problem report. The native
/// side of each platform answers on one channel
/// (`fantasy_weather/device`, method `info`).
class DeviceInfo {
  const DeviceInfo({
    this.platform = 'ios',
    this.osVersion,
    this.model,
    this.appVersion,
    this.appBuild,
  });

  /// What stands until the native side answers: the platform that the app
  /// was built for, and nothing else. So no event carries a wrong one.
  factory DeviceInfo.fallback() => DeviceInfo(
    platform: defaultTargetPlatform == TargetPlatform.android
        ? 'android'
        : 'ios',
  );

  /// "ios" or "android".
  final String platform;
  final String? osVersion, model, appVersion, appBuild;

  /// "1.0.0+12", as the backend's records have it. Null when not known.
  /// The native side can give the version with its build already in it:
  /// a build is added only where there is none.
  String? get version {
    final version = appVersion;
    if (version == null) return null;
    return appBuild == null || version.contains('+')
        ? version
        : '$version+$appBuild';
  }

  /// The version alone, "1.0.0", and the build alone, "12": an event has a
  /// place for each. The native side can give the two as one text.
  String? get versionAlone => appVersion?.split('+').first;
  String? get build =>
      appBuild ??
      switch (appVersion?.split('+')) {
        [_, final build, ...] => build,
        _ => null,
      };

  /// The fields that have no place of their own in an event.
  Map<String, Object> get properties => {
    'os_version': ?osVersion,
    'device_model': ?model,
    'app_build': ?appBuild,
  };

  /// Asks the native side. A platform that does not answer yet gives the
  /// defaults: nothing waits for it and nothing fails.
  static Future<DeviceInfo> read([
    MethodChannel channel = const MethodChannel('fantasy_weather/device'),
  ]) async {
    try {
      final info = await channel.invokeMapMethod<String, Object?>('info');
      String? text(String key) => switch (info?[key]) {
        final String value when value.isNotEmpty => value,
        final num value => '$value',
        _ => null,
      };
      return DeviceInfo(
        platform: text('platform') ?? DeviceInfo.fallback().platform,
        osVersion: text('os_version'),
        model: text('device_model'),
        appVersion: text('app_version'),
        appBuild: text('app_build'),
      );
    } on MissingPluginException {
      return DeviceInfo.fallback();
    } on PlatformException {
      return DeviceInfo.fallback();
    }
  }
}
