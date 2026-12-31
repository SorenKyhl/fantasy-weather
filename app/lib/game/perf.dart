import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';

import 'game_controller.dart';
import 'repository.dart';

/// Frame times of the Flutter layer for one scripted route. The globe's own
/// presented frames are measured natively and attached as [globe].
class FrameReport {
  FrameReport(this.route, this.frames, this.globe);

  final String route;
  final List<FrameTiming> frames;
  final Map<String, dynamic>? globe;

  static double _ms(Duration d) => d.inMicroseconds / 1000;

  static Map<String, num> _spread(List<double> values) {
    if (values.isEmpty) return {'count': 0};
    final sorted = [...values]..sort();
    double at(double q) => sorted[((sorted.length - 1) * q).round()];
    double round(double v) => (v * 1000).round() / 1000;
    return {
      'count': sorted.length,
      'p50': round(at(0.5)),
      'p95': round(at(0.95)),
      'p99': round(at(0.99)),
      'worst': round(sorted.last),
      'over17': sorted.where((v) => v > 17).length,
    };
  }

  /// Time between one frame's vsync and the next while Flutter kept drawing.
  /// A gap of more than 100 ms is a pause between animations, not a frame.
  List<double> get intervals {
    final gaps = <double>[];
    for (var i = 1; i < frames.length; i++) {
      final gap =
          (frames[i].timestampInMicroseconds(FramePhase.vsyncStart) -
              frames[i - 1].timestampInMicroseconds(FramePhase.vsyncStart)) /
          1000;
      if (gap < 100) gaps.add(gap);
    }
    return gaps;
  }

  /// Every gap over 17 ms with the cost of the frame that ended it. A small
  /// cost means Flutter had nothing to draw in between (two animations a
  /// moment apart). A large cost means that frame was late.
  List<Map<String, num>> get longGaps {
    final gaps = <Map<String, num>>[];
    for (var i = 1; i < frames.length; i++) {
      final start = frames[i].timestampInMicroseconds(FramePhase.vsyncStart);
      final gap =
          (start -
              frames[i - 1].timestampInMicroseconds(FramePhase.vsyncStart)) /
          1000;
      if (gap > 17 && gap < 100) {
        gaps.add({
          'gapMS': gap,
          'atSeconds':
              (start -
                  frames.first.timestampInMicroseconds(FramePhase.vsyncStart)) /
              1e6,
          'previousTotalMS': _ms(frames[i - 1].totalSpan),
          'nextVsyncOverheadMS': _ms(frames[i].vsyncOverhead),
          'nextTotalMS': _ms(frames[i].totalSpan),
        });
      }
    }
    return gaps;
  }

  /// The first frames one by one: where a page that opens spends its time.
  List<Map<String, num>> get firstFrames => [
    for (final (i, f) in frames.take(16).indexed)
      {
        'atMS':
            (f.timestampInMicroseconds(FramePhase.vsyncStart) -
                frames.first.timestampInMicroseconds(FramePhase.vsyncStart)) /
            1000,
        'gapMS': i == 0
            ? 0
            : (f.timestampInMicroseconds(FramePhase.vsyncStart) -
                      frames[i - 1].timestampInMicroseconds(
                        FramePhase.vsyncStart,
                      )) /
                  1000,
        'vsyncOverheadMS': _ms(f.vsyncOverhead),
        'buildMS': _ms(f.buildDuration),
        'rasterMS': _ms(f.rasterDuration),
        'totalMS': _ms(f.totalSpan),
      },
  ];

  Map<String, dynamic> toJson() => {
    'route': route,
    'scripted': true,
    'flutter': {
      'frames': frames.length,
      'intervalMS': _spread(intervals),
      'buildMS': _spread([for (final f in frames) _ms(f.buildDuration)]),
      'rasterMS': _spread([for (final f in frames) _ms(f.rasterDuration)]),
      'totalMS': _spread([for (final f in frames) _ms(f.totalSpan)]),
      'longGaps': longGaps,
      'firstFrames': firstFrames,
    },
    'globe': globe,
  };

  String get summary {
    final gap = _spread(intervals);
    final raster = _spread([for (final f in frames) _ms(f.rasterDuration)]);
    return '$route · ${frames.length} Flutter frames · interval p50 '
        '${gap['p50'] ?? '—'} worst ${gap['worst'] ?? '—'} ms · over 17 ms: '
        '${gap['over17'] ?? 0} · raster worst ${raster['worst'] ?? '—'} ms';
  }

  /// Beside the globe lane's report, where the device script can read it.
  Future<File> save() async {
    final caches = Directory(
      '${Directory.systemTemp.parent.path}/Library/Caches',
    );
    final folder = caches.existsSync() ? caches : Directory.systemTemp;
    final file = File('${folder.path}/screens-$route.json');
    await file.writeAsString(jsonEncode(toJson()));
    return file;
  }
}

/// Collects Flutter's frame timings while [body] runs.
Future<FrameReport> recordFrames(
  String route,
  Future<void> Function() body, {
  Future<Map<String, dynamic>?> Function()? globe,
}) async {
  final frames = <FrameTiming>[];
  void collect(List<FrameTiming> batch) => frames.addAll(batch);
  // The globe clears its selection and warms up for 1.5 s when it starts.
  final native = globe?.call();
  if (native != null) await Future<void>.delayed(const Duration(seconds: 2));
  SchedulerBinding.instance.addTimingsCallback(collect);
  Map<String, dynamic>? measured;
  try {
    await body();
    // Timings arrive in batches up to a second late.
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    measured = await native?.timeout(
      const Duration(seconds: 20),
      onTimeout: () => null,
    );
  } finally {
    SchedulerBinding.instance.removeTimingsCallback(collect);
  }
  final report = FrameReport(route, frames, measured);
  return report;
}

/// A scripted finger. The events enter Flutter where real touches do, so hit
/// testing, the drag recognizer and the sheet's physics all run. One move per
/// displayed frame.
class ScriptedFinger {
  ScriptedFinger(this._at);

  static int _next = 900;
  final int _pointer = _next++;
  Offset _at;
  final _clock = Stopwatch()..start();

  void _send(PointerEvent event) =>
      GestureBinding.instance.handlePointerEvent(event);

  void down() => _send(
    PointerDownEvent(
      pointer: _pointer,
      position: _at,
      timeStamp: _clock.elapsed,
    ),
  );

  void up() => _send(
    PointerUpEvent(pointer: _pointer, position: _at, timeStamp: _clock.elapsed),
  );

  /// Moves to [target] in [time]. Eased like a hand that stops, or at a
  /// steady speed for a flick that leaves the screen moving.
  Future<void> move(Offset target, Duration time, {bool ease = true}) {
    final from = _at;
    final done = Completer<void>();
    final start = _clock.elapsed;
    void frame(Duration _) {
      final t = ((_clock.elapsed - start).inMicroseconds / time.inMicroseconds)
          .clamp(0.0, 1.0);
      final eased = ease ? t * t * (3 - 2 * t) : t;
      final next = Offset.lerp(from, target, eased)!;
      _send(
        PointerMoveEvent(
          pointer: _pointer,
          position: next,
          delta: next - _at,
          timeStamp: _clock.elapsed,
        ),
      );
      _at = next;
      if (t >= 1) {
        done.complete();
      } else {
        SchedulerBinding.instance.scheduleFrameCallback(frame);
      }
    }

    SchedulerBinding.instance.scheduleFrameCallback(frame);
    return done.future;
  }
}

/// How long the measurement of a moment waits: before each moment, and
/// for the longest pick to end and the page to come back.
abstract final class Measure {
  static const before = 900, pick = 1900;
}

Future<void> pause(int milliseconds) =>
    Future<void>.delayed(Duration(milliseconds: milliseconds));

/// One scripted route of the frame measurements. The globe cannot take
/// scripted touches from Flutter, so a city opens through the call a tap on
/// its bar makes. [cardHeight] is the city card's height and [rowsTop] the
/// top edge of the rows sheet at its tall height.
Future<void> runRoute(
  String route, {
  required GameController game,
  required Size size,
  required double cardHeight,
  required double rowsTop,
}) async {
  final names = [for (final c in game.league!.home.cities) c.name];
  final w = size.width, h = size.height;
  switch (route) {
    case 'win':
      // Monday morning first, with no page: the change of the week's
      // moment redraws This week, and that is not what this route measures.
      // Then the result opens as not seen, for the first time since the
      // app started, and the wave runs once behind the headline (from 1.5 s
      // in the report). Then the same page again, where nothing may run.
      final sample = game.repository;
      if (sample is SampleLeagueRepository) sample.show('monday');
      await pause(1500);
      game.replayResult();
      await pause(1800);
      game.back();
      await pause(500);
      game.preview('monday');
      await pause(1200);
      game.back();
      await pause(300);
    case 'drag':
      game.openCity(names.first);
      await pause(1800);
      final top = h - cardHeight + 24;
      for (var i = 0; i < 2; i++) {
        final finger = ScriptedFinger(Offset(w / 2, top))..down();
        const slow = Duration(milliseconds: 700);
        await finger.move(Offset(w / 2, top + 190), slow);
        await finger.move(Offset(w / 2, top - 170), slow);
        await finger.move(Offset(w / 2, top + 60), slow);
        finger.up();
        await pause(900);
      }
      final flick = ScriptedFinger(Offset(w / 2, top))..down();
      await flick.move(
        Offset(w / 2, top + 150),
        const Duration(milliseconds: 160),
        ease: false,
      );
      flick.up();
      await pause(1500);
    case 'rows':
      // The rows sheet: down to two rows, up to five, twice, then up to
      // all rows.
      final top = rowsTop + 12;
      for (var i = 0; i < 2; i++) {
        const slow = Duration(milliseconds: 600);
        final down = ScriptedFinger(Offset(w / 2, top))..down();
        await down.move(Offset(w / 2, top + 200), slow);
        down.up();
        await pause(900);
        final up = ScriptedFinger(Offset(w / 2, top + 180))..down();
        await up.move(Offset(w / 2, top - 20), slow);
        up.up();
        await pause(900);
      }
      final lift = ScriptedFinger(Offset(w / 2, top + 200))..down();
      await lift.move(
        Offset(w / 2, top + 80),
        const Duration(milliseconds: 500),
      );
      lift.up();
      await pause(1200);
    case 'fly':
      for (final name in [names[2], names[1], names[0]]) {
        game.openCity(name);
        await pause(2600);
        game.closeCity();
        await pause(1900);
      }
    case 'duel':
      // One tap on the first row, as a finger does it: the row moves to
      // the caption and the globe shows the pair. Then back to the list.
      await pause(1000);
      ScriptedFinger(Offset(w / 2, rowsTop + 50))
        ..down()
        ..up();
      await pause(3300);
      game.closeDuel();
      await pause(2500);
    case 'draft':
      // The shell shows the draft board with this league's cities, for
      // reading only. The list of cities goes up and down under a finger,
      // slow and then fast. Nothing is picked.
      await pause(1200);
      for (final time in const [600, 600, 220]) {
        final up = ScriptedFinger(Offset(w / 2, h * 0.75))..down();
        await up.move(Offset(w / 2, h * 0.3), Duration(milliseconds: time));
        up.up();
        await pause(900);
        final down = ScriptedFinger(Offset(w / 2, h * 0.35))..down();
        await down.move(Offset(w / 2, h * 0.75), Duration(milliseconds: time));
        down.up();
        await pause(900);
      }
    case 'celebrate':
      // The shell shows the page after the last pick: the mascot lands
      // and the eight cities stand in a row. Then it goes away.
      await pause(4000);
    case 'tabs':
      for (final tab in [...GameTab.values.skip(1), GameTab.week]) {
        game.show(tab);
        await pause(900);
      }
    case 'lists':
      // My cities and League over the live globe: each list goes up and
      // down under a finger, then back to This week.
      for (final tab in [GameTab.cities, GameTab.league]) {
        game.show(tab);
        await pause(900);
        for (var i = 0; i < 2; i++) {
          const slow = Duration(milliseconds: 500);
          final up = ScriptedFinger(Offset(w / 2, size.height * 0.7))..down();
          await up.move(Offset(w / 2, size.height * 0.3), slow);
          up.up();
          await pause(700);
          final down = ScriptedFinger(Offset(w / 2, size.height * 0.3))..down();
          await down.move(Offset(w / 2, size.height * 0.7), slow);
          down.up();
          await pause(700);
        }
      }
      game.show(GameTab.week);
      await pause(900);
    default:
      await pause(12000);
  }
}
