import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../weather/repository.dart';
import '../weather/source.dart';

/// Keeps account/roster data and independent weather imagery on the Flutter
/// side. The channel carries discrete state changes only.
class GlobeController extends ChangeNotifier with WidgetsBindingObserver {
  MethodChannel? _channel;
  WeatherRepository? _repository;
  Timer? _timer;
  bool _disposed = false;

  String mode = '';
  bool ready = false;
  String? error;
  final observations = {
    for (final layer in WeatherLayer.values) layer: Observation.sample(layer),
  };

  Future<void> attach(int id) async {
    final channel = MethodChannel('earth/$id');
    _channel = channel;
    try {
      mode = await channel.invokeMethod<String>('attach') ?? '';
      if (_disposed) return;
      ready = true;
      notifyListeners();
      if (mode == 'capture' || mode == 'offline') return;
      _repository = WeatherRepository(
        directory: Directory('${Directory.systemTemp.path}/earth-maps-v1'),
        upload: (layer, bytes) async {
          await channel.invokeMethod<void>('map', {
            'layer': layer.name,
            'bytes': bytes,
          });
        },
      );
      WidgetsBinding.instance.addObserver(this);
      _activate();
    } on PlatformException {
      error = 'The Earth renderer couldn’t start on this device.';
      if (!_disposed) notifyListeners();
    }
  }

  void _activate() {
    _timer?.cancel();
    _refresh();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _refresh());
  }

  void _refresh() {
    for (final layer in WeatherLayer.values) {
      unawaited(
        _repository?.refresh(layer, (frame) {
          if (_disposed) return;
          observations[layer] = frame;
          if (kDebugMode) {
            debugPrint(
              'Map ${layer.name} ${frame.source.name} ${frame.time.toIso8601String()}',
            );
          }
          notifyListeners();
        }),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _activate();
    } else {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _repository?.close();
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }
}
