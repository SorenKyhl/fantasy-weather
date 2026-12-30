import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:distortion_waves/distortion_waves.dart';
import 'package:flutter/foundation.dart';

import 'presets.dart';
import 'result.dart';
import 'study.dart';

/// `flutter run --debug -d <simulator-id> -t lib/benchmark.dart`
/// No interaction, artificial frame pump or custom driver is needed.
void main() => runApp(
  const CupertinoApp(debugShowCheckedModeBanner: false, home: _Benchmark()),
);

class _Benchmark extends StatefulWidget {
  const _Benchmark();
  @override
  State<_Benchmark> createState() => _BenchmarkState();
}

class _BenchmarkState extends State<_Benchmark> {
  final _driver = WaveController();
  final _frames = <ui.FrameTiming>[];
  final _phase = <int>[];
  final _clock = Stopwatch();
  final _preparation = Stopwatch();
  late Completer<void> _finished;
  // Null is the small, colour-only study after the two sizes of lens.
  static const _studyOnly = bool.fromEnvironment('WAVES_BENCH_STUDY_ONLY');
  static const _prepareFirst = bool.fromEnvironment(
    'WAVES_BENCH_PREPARE_FIRST',
  );
  Preset? _preset = _studyOnly ? null : Preset.original;
  bool _full = false;
  bool _done = false;
  bool _recording = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_measure()));
  }

  static const repeats = int.fromEnvironment(
    'WAVES_BENCH_REPEATS',
    defaultValue: 1,
  );

  Future<void> _measure() async {
    if (repeats <= 0) throw ArgumentError.value(repeats, 'WAVES_BENCH_REPEATS');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    // By default the first run includes program loading and the first snapshot.
    // Prepare it too to compare the first launch of a new shader build.
    if (_prepareFirst) await _prepare();
    await _sample(0);
    for (var pass = 1; pass <= repeats; pass++) {
      if (!_studyOnly) {
        for (final full in [false, true]) {
          for (final preset in [Preset.original, Preset.ring, Preset.side]) {
            await _prepared(pass, preset, full: full);
          }
        }
      }
      await _prepared(pass, null, full: false);
    }
    debugPrintSynchronously('WAVES_BENCH_DONE');
    if (mounted) setState(() => _done = true);
  }

  Future<void> _prepare() async {
    _preparation
      ..reset()
      ..start();
    await _driver.prepare();
    _preparation.stop();
  }

  Future<void> _prepared(int pass, Preset? preset, {required bool full}) async {
    if (!mounted) return;
    _driver.reset();
    setState(() {
      _full = full;
      _preset = preset;
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await _prepare();
    await _sample(pass);
  }

  Future<void> _sample(int pass) async {
    if (!mounted) return;
    final binding = WidgetsBinding.instance;
    final view = View.of(context);
    const mode = kDebugMode
        ? 'debug'
        : kProfileMode
        ? 'profile'
        : 'release';
    // Wait for the engine's batched frame reports on both sides of the run.
    const flush = Duration(milliseconds: kDebugMode ? 300 : 1300);
    await Future<void>.delayed(flush);
    if (!mounted) return;
    _frames.clear();
    _phase.clear();
    binding.addTimingsCallback(_record);
    _recording = true;
    _finished = Completer<void>();
    _clock
      ..reset()
      ..start();
    _driver.play();
    await _finished.future.timeout(const Duration(seconds: 12));
    _clock.stop();
    await Future<void>.delayed(flush);
    if (!mounted) return;
    binding.removeTimingsCallback(_record);
    _recording = false;
    if (_frames.length < 5) throw StateError('No frame timings reported');
    final vsync = [
      for (var i = 1; i < _phase.length; i++) _phase[i] - _phase[i - 1],
    ];
    final hz = view.display.refreshRate;
    final result = <String, Object>{
      'mode': mode,
      'pass': pass,
      'cold': pass == 0 && !_prepareFirst,
      'type': _preset?.name ?? 'monday',
      'box': _preset == null
          ? '${MediaQuery.sizeOf(context).width.round()}x212'
          : _full
          ? 'screen'
          : '336x400',
      'dpr': view.devicePixelRatio,
      'displayHz': hz,
      'frames': _frames.length,
      'prepareUs': _preparation.elapsedMicroseconds,
      'elapsedUs': _clock.elapsedMicroseconds,
      'buildUs': _stats(_frames.map((f) => f.buildDuration.inMicroseconds)),
      'rasterUs': _stats(_frames.map((f) => f.rasterDuration.inMicroseconds)),
      // The UI and raster threads are pipelined. Report the slower stage of
      // each frame as well as both distributions and the observed cadence.
      'pipelineUs': _stats(
        _frames.map(
          (f) => math.max(
            f.buildDuration.inMicroseconds,
            f.rasterDuration.inMicroseconds,
          ),
        ),
      ),
      'vsyncDeltaUs': _stats(vsync),
      'longIntervals': vsync.where((us) => us > 1.5e6 / hz).length,
      'slowFrames': [
        for (var i = 0; i < _frames.length; i++)
          if (_frames[i].buildDuration.inMicroseconds > 8333 ||
              _frames[i].rasterDuration.inMicroseconds > 8333 ||
              i > 0 && vsync[i - 1] > 1.5e6 / hz)
            i,
      ].take(8).toList(),
    };
    debugPrintSynchronously('WAVES_BENCH ${jsonEncode(result)}');
  }

  void _record(List<ui.FrameTiming> batch) {
    _frames.addAll(batch);
    for (final f in batch) {
      _phase.add(f.timestampInMicroseconds(ui.FramePhase.vsyncStart));
    }
  }

  Map<String, int> _stats(Iterable<int> times) {
    final sorted = times.toList()..sort();
    int quantile(double q) => sorted[(sorted.length * q).ceil() - 1];
    return {
      'p50': quantile(.5),
      'p95': quantile(.95),
      'p99': quantile(.99),
      'max': sorted.last,
      'over8333': sorted.where((t) => t > 8333).length,
      'over16667': sorted.where((t) => t > 16667).length,
    };
  }

  @override
  void dispose() {
    if (_recording) WidgetsBinding.instance.removeTimingsCallback(_record);
    _driver.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = _full ? MediaQuery.sizeOf(context) : const Size(336, 400);
    final style = _preset?.style;
    return ColoredBox(
      color: canvas,
      child: Center(
        child: _done
            ? Text('Benchmark complete', style: type(22))
            : style == null
            ? SizedBox(
                width: double.infinity,
                height: 212,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    monday.layer(
                      controller: _driver,
                      prewarm: false,
                      reducedMotion: WaveMotion.never,
                      onFinish: (_) => _finished.complete(),
                    ),
                    Center(child: Text('You won.', style: type(40))),
                  ],
                ),
              )
            : SizedBox.fromSize(
                size: size,
                child: DistortionWave(
                  controller: _driver,
                  prewarm: false,
                  style: style,
                  appearance: WaveAppearance.dark,
                  source: launchRect(style.type, size),
                  cornerRadius: _full ? 0 : 32,
                  reducedMotion: WaveMotion.never,
                  onFinish: (_) => _finished.complete(),
                  revealedContent: ResultFace(
                    done: true,
                    direction: style.type,
                    staticButton: true,
                  ),
                  child: ResultFace(
                    done: false,
                    direction: style.type,
                    staticButton: true,
                  ),
                ),
              ),
      ),
    );
  }
}
