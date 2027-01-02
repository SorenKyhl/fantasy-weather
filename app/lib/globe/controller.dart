import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../weather/manifest.dart';
import '../weather/repository.dart';
import '../weather/source.dart';
import '../weather/station.dart';
import '../weather/wind.dart';
import 'bar_sample.dart';
import 'bar_values.dart' show CityBarValues;
import 'cast.dart';
import 'city.dart';
import 'duel.dart';
import 'effect.dart';

/// Keeps account/roster data and independent weather imagery on the Flutter
/// side. The channel carries discrete state changes only.
class GlobeController extends ChangeNotifier with WidgetsBindingObserver {
  MethodChannel? _channel;

  /// Discrete native events for the game tracker. This bridge owns no
  /// analytics client. Keep it out of the per-frame widget notification path.
  void Function(String event, Map<String, Object> properties)? onTelemetry;

  static final _eventName = RegExp(r'^client\.globe\.[a-z][a-z0-9_]{0,48}$');

  void _telemetry(Object? payload) {
    if (_disposed || payload is! Map) return;
    final event = payload['event'];
    final raw = payload['properties'];
    if (event is! String ||
        !_eventName.hasMatch(event) ||
        raw is! Map ||
        raw.length > 30) {
      return;
    }
    final properties = <String, Object>{};
    for (final entry in raw.entries) {
      final key = entry.key;
      final value = entry.value;
      if (key is! String || key.isEmpty || key.length > 64) return;
      if (value is bool ||
          value is num && value.isFinite ||
          value is String && value.length <= 1000) {
        properties[key] = value as Object;
      } else {
        return;
      }
    }
    onTelemetry?.call(event, Map.unmodifiable(properties));
  }

  late final GlobeCast cast = GlobeCast(
    (payload) async {
      final channel = _channel;
      if (_disposed || !ready || channel == null) {
        throw StateError('Globe is not ready');
      }
      await channel.invokeMethod<void>('cast', payload);
    },
    onMood: mood,
    onFirstFrame: () => firstFrame,
  );

  Completer<bool> _firstFrame = Completer<bool>();

  /// A visible textured globe, distinct from [ready] for issuing commands.
  /// Cached per view. A pending wait ends with false if that view goes away.
  Future<bool> get firstFrame => _firstFrame.future;

  void _finishFirstFrame(bool shown) {
    if (!_firstFrame.isCompleted) _firstFrame.complete(shown);
  }

  /// Stage weather on the welcome globe without changing the real layers.
  /// The call acknowledges the selection, not the end of the blend.
  Future<void> mood(String? value) async {
    final channel = _channel;
    if (_disposed || !ready || channel == null) return;
    try {
      await channel.invokeMethod<void>('mood', value);
    } on MissingPluginException {
      // Older Vulkan views can still play the character's weather cue.
      if (defaultTargetPlatform != TargetPlatform.android) rethrow;
    }
  }

  WeatherRepository? _repository;
  StationWeather? _stations;
  StationBatch stationReports = const {};
  bool weatherReplay = false;
  CastModel? _preview;
  bool get castPreview => _preview != null;
  CastModel? get previewModel => _preview;

  /// The native renderer runs the whole reel. One command starts it and
  /// another stops it, even when the user exits through the game header.
  void setCastPreview(bool on) {
    if (_disposed || !ready || mode.isNotEmpty || castPreview == on) return;
    _preview = on ? CastModel.mascot : null;
    unawaited(
      _channel?.invokeMethod<void>('cast', {'action': 'preview', 'value': on}),
    );
    closePanel();
  }

  void previewGauge({CastInteraction? action, required double fill}) {
    if (_disposed || !ready || mode.isNotEmpty) return;
    if (!fill.isFinite || fill < 0 || fill > 1) {
      throw RangeError.range(fill, 0, 1, 'fill');
    }
    _preview = action == CastInteraction.nudge
        ? CastModel.yetiAvatar
        : CastModel.mascot;
    unawaited(
      _channel?.invokeMethod<void>('cast', {
        'action': 'previewGauge',
        if (action != null) 'move': action.name,
        'fill': fill,
      }),
    );
    closePanel();
  }

  /// Look controls use a private slot. A normal game placement with
  /// the same model or any user-facing slot name survives the preview.
  void previewObject(CastModel model, {required double fill}) {
    if (_disposed || !ready || mode.isNotEmpty) return;
    if (!fill.isFinite || fill < 0 || fill > 1) {
      throw RangeError.range(fill, 0, 1, 'fill');
    }
    _preview = model;
    unawaited(
      _channel?.invokeMethod<void>('cast', {
        'action': 'preview',
        'value': true,
        'model': model.name,
        'fill': fill,
      }),
    );
    closePanel();
  }

  /// The dated preview belongs only to look development. The game always
  /// returns to the latest station observations on leaving those controls.
  void setWeatherReplay(bool on) {
    if (_disposed || on == weatherReplay) return;
    weatherReplay = on;
    unawaited(_channel?.invokeMethod<void>('weatherReplay', on));
    notifyListeners();
  }

  void _loadFailed(String source, String reason) {
    _telemetry({
      'event': 'client.globe.load_failed',
      'properties': {'source': source, 'reason': reason, 'count': 1},
    });
  }

  void _refreshStations() {
    if (!effects.contains(Effect.cityWeather)) return;
    unawaited(
      _stations?.refresh((reports) {
        if (_disposed || mapEquals(reports, stationReports)) return;
        stationReports = reports;
        final payload = [
          for (final city in sampleDraft)
            reports[stationByCity[city.name]]?.payload,
        ];
        if (kDebugMode) {
          final active = reports.entries.where(
            (e) => e.value.rain > 0 || e.value.snow > 0 || e.value.thunder,
          );
          debugPrint(
            'City weather ${reports.length} stations, active ${active.map((e) => e.key).join(", ")}',
          );
        }
        unawaited(_channel?.invokeMethod<void>('stations', payload));
        notifyListeners();
      }),
    );
  }

  Timer? _timer;
  bool _disposed = false;

  int? selected;
  DraftRoster? get selectedRoster => _week?[selected]?.ring ?? city?.roster;
  Map<String, List<int>> rosters = Map.unmodifiable({
    for (final roster in [DraftRoster.mine, DraftRoster.opponent])
      roster.name: List<int>.unmodifiable([
        for (final (index, city) in sampleDraft.indexed)
          if (city.roster == roster) index,
      ]),
  });

  /// Coordinates in logical points from the top left of the platform view.
  /// Hide pills while moving. The next anchor list restores them at rest.
  List<CityAnchor> anchors = const [];
  bool moving = false;
  int? _destination;
  bool get atCity => selected != null && _destination == selected;
  City? get city => selected == null ? null : globeCities[selected!];
  String mode = '';
  bool nearRadar = true;
  String displayName = '';
  final effects = Effect.values.toSet()
    ..removeAll([Effect.wind, Effect.cityBars]);
  RenderQuality quality = RenderQuality.automatic;

  void setQuality(RenderQuality value) {
    if (quality == value) return;
    quality = value;
    unawaited(_channel?.invokeMethod<void>('quality', value.name));
    notifyListeners();
  }

  BarSample? bars;
  BarMetric metric = BarMetric.rain;
  BarPeriod period = BarPeriod.week;
  bool get showingBars => effects.contains(Effect.cityBars);
  Map<int, CityBarValues>? _week;
  bool get usingBarValues => _week != null && period == BarPeriod.week;
  CityBarValues? get _selectedValues => _week?[selected];
  BarMetric get readingMetric =>
      usingBarValues ? _selectedValues?.metric ?? metric : metric;
  BarReading? get reading => usingBarValues
      ? _selectedValues?.readings[readingMetric]
      : city == null
      ? null
      : bars?.reading(city!.name, metric, period);

  /// Replaces the entire week, including team rings and any local weather.
  /// The native clock animates from the last frame. Wait for ready first.
  /// Acknowledgement means accepted, the anchors event marks settlement.
  Future<void> setBarValues(
    Iterable<CityBarValues> values, {
    bool animate = true,
    bool liveWeather = false,
    double bottomInset = 0,
  }) async {
    final channel = _channel;
    if (_disposed || !ready || channel == null) {
      throw StateError('Wait for GlobeController.ready before setting bars.');
    }
    final next = <int, CityBarValues>{};
    for (final row in values) {
      final index = globeCityIndex[row.id];
      if (index == null || next.containsKey(index)) {
        throw ArgumentError.value(row.id, 'id', 'Unknown or duplicate city');
      }
      next[index] = row;
    }
    await channel.invokeMethod<void>('setBarValues', {
      'cities': [for (final row in next.values) row.toMap()],
      'animate': animate,
      'liveWeather': liveWeather,
      'bottomInset': bottomInset,
    });
    if (_disposed || channel != _channel) return;
    _week = next;
    period = BarPeriod.week;
    if (next.isEmpty) {
      effects.remove(Effect.cityBars);
    } else {
      effects.add(Effect.cityBars);
    }
    rosters = Map.unmodifiable({
      for (final team in DraftRoster.values)
        team.name: List<int>.unmodifiable([
          for (var i = 0; i < globeCities.length; i++)
            if (next.containsKey(i) &&
                (next[i]?.ring ?? globeCities[i].roster) == team)
              i,
        ]),
    });
    notifyListeners();
  }

  Future<void> hideBars({bool animate = true, double bottomInset = 0}) =>
      setBarValues(const [], animate: animate, bottomInset: bottomInset);

  void setBars({BarMetric? metric, BarPeriod? period}) {
    if ((metric ?? this.metric) == this.metric &&
        (period ?? this.period) == this.period) {
      return;
    }
    this.metric = metric ?? this.metric;
    this.period = period ?? this.period;
    unawaited(
      _channel?.invokeMethod<void>('bars', {
        'metric': this.metric.name,
        'period': this.period.name,
      }),
    );
    notifyListeners();
  }

  void _barState(Map<dynamic, dynamic>? state) {
    metric = BarMetric.values.firstWhere(
      (x) => x.name == state?['metric'],
      orElse: () => metric,
    );
    period = BarPeriod.values.firstWhere(
      (x) => x.name == state?['period'],
      orElse: () => period,
    );
  }

  Future<void> skyline() async => _channel?.invokeMethod<void>('skyline');
  Future<void>? _windSample;
  bool clean = false;
  bool measuring = false;
  bool manualMeasure = false;
  ControlPanel panel = ControlPanel.hidden;

  void show(ControlPanel next) {
    panel = next;
    notifyListeners();
  }

  void closePanel() => show(ControlPanel.hidden);

  Future<Map<String, dynamic>?> measure({bool manual = false}) async {
    if (measuring) return null;
    manualMeasure = manual;
    measuring = true;
    closePanel();
    try {
      return await _channel?.invokeMapMethod<String, dynamic>(
        'measure',
        manual ? 'touch' : 'route',
      );
    } finally {
      measuring = false;
      manualMeasure = false;
      if (!_disposed) notifyListeners();
    }
  }

  void cancelMeasurement() {
    unawaited(_channel?.invokeMethod<void>('cancelMeasure'));
  }

  void hideControls() {
    clean = true;
    _systemBars(false);
    unawaited(_channel?.invokeMethod<void>('clean'));
    closePanel();
  }

  bool _sheetActive = false;

  /// A translating Flutter sheet can move without changing the globe's
  /// inset. Send only the edges. The native renderer times the fade.
  void sheetActive(bool active) {
    if (_disposed || !ready || _sheetActive == active) return;
    _sheetActive = active;
    unawaited(_channel?.invokeMethod<void>('sheetActive', active));
  }

  Offset _gameCenter = Offset.zero;
  Offset? _lookCenter;

  void center(Offset offset) {
    _gameCenter = offset;
    if (_lookCenter == null) _sendCenter(offset);
  }

  // A city selection updates the game's hidden sheet during look
  // development. Save its latest inset for the return to the game.
  void centerForControls(Offset? offset) {
    if (_disposed || _lookCenter == offset) return;
    _lookCenter = offset;
    _sendCenter(offset ?? _gameCenter);
  }

  void _sendCenter(Offset offset) {
    unawaited(_channel?.invokeMethod<void>('offset', [offset.dx, offset.dy]));
  }

  void toggle(Effect effect, bool on) {
    if (on) {
      effects.add(effect);
      if (effect == Effect.wind) unawaited(_wind());
      if (effect == Effect.cityWeather) _refreshStations();
    } else {
      effects.remove(effect);
      if (effect == Effect.cityBars) {
        setWeatherReplay(false);
      }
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
  Future<void> back() async {
    _destination = null;
    await _channel?.invokeMethod<void>('back');
  }

  Future<void> pose(String name) async =>
      _channel?.invokeMethod<void>('pose', name);

  /// Latest native completion, including a zoom-out dismissal on the map.
  PairEvent? pair;

  /// Use the sheet's destination insets once, in logical points.
  Future<void> focusPair({
    required DuelBar left,
    required DuelBar right,
    required EdgeInsets insets,
    DuelAid aid = DuelAid.arc,
    bool labels = true,
    DuelSegment? segment,
    double elevation = 13,
    bool animate = true,
  }) async {
    if (!ready || _disposed) throw StateError('Globe is not ready');
    await _channel!.invokeMethod<void>('focusPair', {
      'left': left.toMap(),
      'right': right.toMap(),
      'insets': [insets.left, insets.top, insets.right, insets.bottom],
      'aid': aid.name,
      'labels': labels,
      if (segment != null) 'segment': segment.toMap(),
      'elevation': elevation,
      'animate': animate,
    });
  }

  Future<void> clearFocus() async => _channel?.invokeMethod<void>('clearFocus');

  Future<void> focusCity(String id) async {
    final index = globeCityIndex[id];
    if (index == null) throw ArgumentError.value(id, 'id', 'Unknown city');
    await focus(index);
  }

  Future<void> focus(int index) async {
    RangeError.checkValidIndex(index, globeCities, 'index');
    if (!(_week?.containsKey(index) ?? index < sampleDraft.length)) {
      throw RangeError('City is outside the active lineup');
    }
    _destination = index;
    if (!showingBars && !effects.contains(Effect.cities)) {
      toggle(Effect.cities, true);
    }
    closePanel();
    await _channel?.invokeMethod<void>('focus', index);
  }

  bool ready = false;
  String? error;
  final observations = {
    for (final layer in WeatherLayer.values) layer: Observation.sample(layer),
  };

  Future<void> attach(int id) async {
    if (_disposed) return;
    // UIKit can replace the platform view while the controller stays alive.
    // Never retain a second listener, or deliver the old view's maps to it.
    if (_channel != null) {
      _finishFirstFrame(false);
      _firstFrame = Completer<bool>();
      _channel!.setMethodCallHandler(null);
      _stopWeather();
      stationReports = const {};
      observations.updateAll((layer, _) => Observation.sample(layer));
      error = null;
      ready = false;
    }
    final channel = MethodChannel('earth/$id');
    _sheetActive = false;
    _channel = channel;
    var presented = false;
    channel.setMethodCallHandler((call) async {
      if (_disposed || !identical(_channel, channel)) return;
      if (call.method == 'firstFrame' && call.arguments == null) {
        presented = true;
        if (ready) _finishFirstFrame(true);
        return;
      }
      if (call.method == 'castHit') {
        final contact = CastHit.tryParse(call.arguments);
        if (contact != null) cast.onHit?.call(contact);
        return;
      }
      if (call.method == 'telemetry') {
        _telemetry(call.arguments);
        return;
      }
      if (call.method == 'bars') {
        _barState(call.arguments as Map);
        if (!_disposed) notifyListeners();
      }
      if (call.method == 'nearRadar') {
        nearRadar = call.arguments as bool;
        if (!_disposed) notifyListeners();
      }
      if (call.method == 'explore') {
        _destination = null;
        if (!_disposed) notifyListeners();
      }
      if (call.method == 'showControls') {
        clean = false;
        _systemBars(true);
        if (!_disposed) notifyListeners();
      }
      if (call.method == 'pair') {
        final event = PairEvent.parse(call.arguments);
        if (event != null && !_disposed) {
          pair = event;
          notifyListeners();
        }
      }
      if (call.method == 'moving' && !moving) {
        moving = true;
        if (!_disposed) notifyListeners();
      }
      if (call.method == 'anchors' && call.arguments is List) {
        anchors = List<CityAnchor>.unmodifiable(
          (call.arguments as List)
              .map(CityAnchor.parse)
              .whereType<CityAnchor>(),
        );
        moving = false;
        if (!_disposed) notifyListeners();
      }
      if (call.method == 'city') {
        final id = switch (call.arguments) {
          {'index': int index} => index,
          int index => index, // Pre-roster builds.
          _ => -1,
        };
        selected = id >= 0 && id < globeCities.length ? id : null;
        if (selected != _destination) _destination = null;
        if (!_disposed) notifyListeners();
      }
    });
    try {
      bars = await BarSample.load();
    } catch (_) {
      // Missing league data must never prevent the live Earth from starting.
      bars = null;
    }
    if (_disposed || !identical(channel, _channel)) return;
    try {
      final configuration = await channel.invokeMapMethod<String, dynamic>(
        'attach',
        {
          'sample': bars?.cities,
          'extraCities': [
            for (final c in globeCities.skip(sampleDraft.length)) c.toMap(),
          ],
        },
      );
      if (_disposed || !identical(channel, _channel)) return;
      _barState(configuration);
      if (configuration?['rosters'] case Map indices) {
        rosters = Map.unmodifiable({
          for (final team in DraftRoster.values)
            if (indices[team.name] case List values)
              team.name: List<int>.unmodifiable(values.cast<int>()),
        });
      }
      quality = RenderQuality.values.firstWhere(
        (q) => q.name == configuration?['quality'],
        orElse: () => RenderQuality.automatic,
      );
      mode = configuration?['mode'] as String? ?? '';
      nearRadar = configuration?['nearRadar'] as bool? ?? true;
      displayName = configuration?['name'] as String? ?? '';
      final initial = configuration?['effects'] as List<dynamic>?;
      if (initial != null) {
        effects
          ..clear()
          ..addAll(
            Effect.values.where((effect) => initial.contains(effect.name)),
          );
      }
      if (_disposed) return;
      if (mode == 'capture') _systemBars(false);
      ready = true;
      // A fast display may win the race with the attach reply. Views
      // predating the presentation signal keep their original timing.
      if (presented || configuration?['firstFrameEvent'] != true) {
        _finishFirstFrame(true);
      }
      notifyListeners();
      if (_disposed || !identical(channel, _channel)) return;
      if (mode == 'capture' ||
          mode == 'offline' ||
          mode == 'benchmark' ||
          mode == 'cast' ||
          mode == 'weather' ||
          mode == 'weatherViews' ||
          mode == 'weatherCost') {
        if (effects.contains(Effect.wind)) unawaited(_wind());
        return;
      }
      final cache = Directory('${Directory.systemTemp.path}/earth-maps-v1');
      final manifests = WeatherManifests.forIOS();
      _repository = WeatherRepository(
        // Old emulator samples must not hide behind a newer dev observation,
        // or escape into a subsequent dev build on the same simulator.
        directory: manifests?.emulator == true
            ? Directory('${cache.path}/fixtures')
            : cache,
        upload: _upload,
        manifests: manifests,
        directFallback:
            !Platform.isIOS ||
            const bool.fromEnvironment('NOAA_FALLBACK', defaultValue: true),
        uploadReady: (layer, bytes, time) =>
            _upload(layer, bytes, time, ready: true),
        onFailure: _loadFailed,
      );
      if (mode.isEmpty && configuration?['weatherFixture'] != true) {
        _stations = StationWeather(directory: cache, onFailure: _loadFailed);
      }
      WidgetsBinding.instance.addObserver(this);
      _activate();
    } on PlatformException {
      if (_disposed || !identical(channel, _channel)) return;
      _finishFirstFrame(false);
      error = "Couldn't load the globe on this device.";
      notifyListeners();
    }
  }

  void _systemBars(bool visible) {
    if (_channel == null) return;
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: visible ? SystemUiOverlay.values : [],
      ),
    );
  }

  Future<void> _upload(
    WeatherLayer layer,
    Uint8List bytes,
    DateTime time, {
    bool ready = false,
  }) async {
    final channel = _channel;
    final pixels = layer == WeatherLayer.wind
        ? await Isolate.run(() => WindGrid.decode(bytes, time))
        : bytes;
    if (_disposed || !identical(channel, _channel)) return;
    await channel?.invokeMethod<void>('map', {
      'layer': layer.name,
      'bytes': pixels,
      if (ready && layer == WeatherLayer.radar) 'encoding': layer.encoding,
      if (time != DateTime.parse(layer.sampleTime))
        'observed': time.millisecondsSinceEpoch ~/ 1000,
    });
  }

  Future<void> _loadWindSample() async {
    final channel = _channel;
    const layer = WeatherLayer.wind;
    final sample = await rootBundle.load('assets/weather/wind.grib2');
    if (_disposed || !identical(channel, _channel)) return;
    await _upload(
      layer,
      Uint8List.sublistView(sample),
      DateTime.parse(layer.sampleTime),
    );
  }

  // Serialize the first upload with cache/network reads so the sample can
  // never arrive after and replace a newer forecast.
  Future<void> _wind() async {
    final channel = _channel;
    if (channel == null) return;
    await (_windSample ??= _loadWindSample().catchError((Object error) {
      if (_disposed || !identical(channel, _channel)) return;
      // Report once on the shared Future, not again every refresh minute.
      final reason = weatherFailureReason(error);
      if (reason != null) _loadFailed(WeatherLayer.wind.name, reason);
    }));
    if (!_disposed &&
        identical(channel, _channel) &&
        effects.contains(Effect.wind)) {
      _refreshLayer(WeatherLayer.wind);
    }
  }

  void _activate() {
    _timer?.cancel();
    _refresh();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _refresh());
  }

  void _refresh() {
    _refreshStations();
    _repository?.watch(_refreshLayers);
    _refreshLayers();
  }

  void _refreshLayers() {
    if (_disposed) return;
    for (final layer in WeatherLayer.values) {
      if (layer == WeatherLayer.wind) {
        if (effects.contains(Effect.wind)) unawaited(_wind());
      } else {
        _refreshLayer(layer);
      }
    }
  }

  void _refreshLayer(WeatherLayer layer) {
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _activate();
    } else {
      _timer?.cancel();
      _repository?.pause();
    }
  }

  void _stopWeather() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _timer = null;
    _repository?.close();
    _repository = null;
    _stations?.close();
    _stations = null;
    _windSample = null;
  }

  @override
  void dispose() {
    if (clean || mode == 'capture') _systemBars(true);
    _disposed = true;
    _finishFirstFrame(false);
    _stopWeather();
    onTelemetry = null;
    cast.onHit = null;
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }
}
