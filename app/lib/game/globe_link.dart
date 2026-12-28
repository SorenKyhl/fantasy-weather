import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../globe/bar_sample.dart';
import '../globe/city.dart';
import '../globe/controller.dart';
import '../globe/effect.dart';
import 'model.dart';

/// What the game screens ask of the globe, and what the globe tells them.
/// The screens depend on this, not on the native channel, so widget tests
/// run with a fake and the channel can grow without touching the screens.
abstract class GlobeLink implements Listenable {
  bool get ready;
  String? get error;

  /// The city the player selected on the globe, by name.
  String? get selected;

  /// The metric the bars show now.
  Metric get metric;
  void setMetric(Metric metric);

  /// Where each visible city's bar top is on screen, in logical points.
  /// Null until the globe reports positions, and while the camera moves.
  Map<String, Offset>? get anchors;

  /// Flies to the city and selects it.
  void focus(String city);

  /// Clears the selection and returns the camera.
  void release();

  /// Moves the planet's centre by a fraction of the view: +y is down.
  void shift(Offset fraction);

  /// Records the globe's own presented frames for 16 seconds while the
  /// caller drives the screen. Null when the globe cannot measure.
  Future<Map<String, dynamic>?> measure();
}

/// The live globe, through the globe lane's [GlobeController].
class NativeGlobe extends ChangeNotifier implements GlobeLink {
  NativeGlobe(this.controller) {
    controller.addListener(_changed);
  }

  final GlobeController controller;
  bool _prepared = false;
  Offset _shift = Offset.zero;

  /// The globe's capture, benchmark and measurement modes own the view:
  /// fixed poses, fixed layers. The game must change nothing there.
  bool get _tooling => controller.mode.isNotEmpty;

  void _changed() {
    if (controller.ready && !_prepared && !_tooling) {
      _prepared = true;
      // The game always shows the drafted cities as bars, from the low
      // home view that leaves black space for the matchup card.
      if (!controller.showingBars) controller.toggle(Effect.cityBars, true);
      controller.pose('home');
      if (_shift != Offset.zero) controller.center(_shift);
    }
    notifyListeners();
  }

  @override
  bool get ready => controller.ready;

  @override
  String? get error => controller.error;

  @override
  String? get selected => controller.city?.name;

  @override
  Metric get metric => Metric.values.byName(controller.metric.name);

  @override
  void setMetric(Metric metric) =>
      controller.setBars(metric: BarMetric.values.byName(metric.name));

  @override
  Map<String, Offset>? get anchors {
    if (controller.moving || controller.anchors.isEmpty) return null;
    return {
      for (final anchor in controller.anchors)
        if (anchor.visible)
          sampleDraft[anchor.index].name: Offset(anchor.x, anchor.y),
    };
  }

  @override
  void focus(String city) {
    final index = sampleDraft.indexWhere((c) => c.name == city);
    if (index >= 0) controller.focus(index);
  }

  @override
  void release() => controller.back();

  @override
  void shift(Offset fraction) {
    if (fraction == _shift) return;
    _shift = fraction;
    if (controller.ready && !_tooling) controller.center(fraction);
  }

  @override
  Future<Map<String, dynamic>?> measure() => controller.measure(manual: true);

  @override
  void dispose() {
    controller.removeListener(_changed);
    super.dispose();
  }
}
