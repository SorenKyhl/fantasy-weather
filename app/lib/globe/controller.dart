import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../weather/repository.dart';
import '../weather/source.dart';
import 'city.dart';
import 'effect.dart';

/// Keeps account/roster data and independent weather imagery on the Flutter
/// side. The channel carries discrete state changes only.
class GlobeController extends ChangeNotifier with WidgetsBindingObserver {
  MethodChannel? _channel;
  WeatherRepository? _repository;
  Timer? _timer;
  bool _disposed = false;

  int? selected;
  int? _destination;
  bool get atCity => selected != null && _destination == selected;
  City? get city => selected == null ? null : sampleDraft[selected!];
  String mode = '';
  String displayName = '';
  final effects = Effect.values.toSet();
  bool clean = false;
  bool measuring = false;
  ControlPanel panel = ControlPanel.hidden;

  void show(ControlPanel next) {
    panel = next;
    notifyListeners();
  }

  void closePanel() => show(ControlPanel.hidden);

  Future<Map<String, dynamic>?> measure() async {
    if (measuring) return null;
    measuring = true;
    closePanel();
    try {
      return await _channel?.invokeMapMethod<String, dynamic>('measure');
    } finally {
      measuring = false;
      if (!_disposed) notifyListeners();
    }
  }

  void hideControls() {
    clean = true;
    unawaited(_channel?.invokeMethod<void>('clean'));
    closePanel();
  }

  void center(Offset offset) {
    unawaited(_channel?.invokeMethod<void>('offset', [offset.dx, offset.dy]));
  }

  void toggle(Effect effect, bool on) {
    if (on) {
      effects.add(effect);
    } else {
      effects.remove(effect);
    }
    _applyEffects();
    notifyListeners();
  }

  bool get goesAvailable {
    final regional = observations[WeatherLayer.goes]!;
    final global = observations[WeatherLayer.clouds]!;
    return !regional.time.isBefore(global.time);
  }

  void _applyEffects() {
    unawaited(
      _channel?.invokeMethod<void>('effects', [
        for (final e in effects)
          if (e != Effect.goes || goesAvailable) e.name,
      ]),
    );
  }

  void light(String target) {
    unawaited(_channel?.invokeMethod<void>('light', target));
    closePanel();
  }

  Future<void> clear() async => _channel?.invokeMethod<void>('clear');
  Future<void> home() async => _channel?.invokeMethod<void>('home');
  Future<void> focus(int index) async {
    _destination = index;
    if (!effects.contains(Effect.cities)) toggle(Effect.cities, true);
    closePanel();
    await _channel?.invokeMethod<void>('focus', index);
  }

  bool ready = false;
  String? error;
  final observations = {
    for (final layer in WeatherLayer.values) layer: Observation.sample(layer),
  };

  Future<void> attach(int id) async {
    final channel = MethodChannel('earth/$id');
    _channel = channel;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'explore') {
        _destination = null;
        if (!_disposed) notifyListeners();
      }
      if (call.method == 'showControls') {
        clean = false;
        if (!_disposed) notifyListeners();
      }
      if (call.method == 'city') {
        final id = call.arguments as int;
        selected = id >= 0 && id < sampleDraft.length ? id : null;
        if (selected != _destination) _destination = null;
        if (!_disposed) notifyListeners();
      }
    });
    try {
      final configuration = await channel.invokeMapMethod<String, dynamic>(
        'attach',
      );
      mode = configuration?['mode'] as String? ?? '';
      displayName = configuration?['name'] as String? ?? '';
      final initial = configuration?['effects'] as List<dynamic>?;
      if (initial != null) {
        effects.retainWhere((effect) => initial.contains(effect.name));
      }
      if (_disposed) return;
      ready = true;
      notifyListeners();
      if (mode == 'capture' || mode == 'offline' || mode == 'benchmark') return;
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
          final hadDetail = goesAvailable;
          observations[layer] = frame;
          if (hadDetail != goesAvailable) _applyEffects();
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
