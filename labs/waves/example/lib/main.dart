import 'dart:async';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:distortion_waves/distortion_waves.dart';
import 'package:flutter/services.dart';

import 'editor.dart';
import 'presets.dart';
import 'result.dart';
import 'settings.dart';
import 'transport.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  runApp(const WavesApp());
}

class WavesApp extends StatelessWidget {
  const WavesApp({super.key});

  @override
  Widget build(BuildContext context) => const CupertinoApp(
    title: 'Distortion waves',
    debugShowCheckedModeBanner: false,
    theme: CupertinoThemeData(
      brightness: Brightness.dark,
      primaryColor: bright,
      scaffoldBackgroundColor: canvas,
    ),
    home: _Studio(),
  );
}

class _Studio extends StatefulWidget {
  const _Studio();
  @override
  State<_Studio> createState() => _StudioState();
}

class _StudioState extends State<_Studio> {
  final _driver = WaveController();
  final _previewKey = GlobalKey();
  var _settings = Settings(Preset.original);
  var _style = Preset.original.style;
  double? _held = 0;
  bool _editing = false, _playing = false, _back = false, _paused = false;
  bool _resumeReverse = false;
  ResultFace? _first, _second;

  @override
  void dispose() {
    _driver.dispose();
    super.dispose();
  }

  void _choose(Preset preset, {bool reset = false}) {
    _driver.reset();
    setState(() {
      _settings = Settings(preset);
      _style = preset.style;
      _held = reset ? 0 : preset.preview;
      _playing = _back = _paused = _resumeReverse = false;
    });
  }

  void _change() {
    setState(() {
      final directionChanged = _style.type != _settings.type;
      _style = _settings.style;
      if (!_playing && directionChanged) {
        _held = switch (_style.type) {
          WaveType.center => Preset.ring.preview,
          WaveType.vertical => Preset.original.preview,
          WaveType.horizontal => Preset.side.preview,
        };
        _back = _paused = false;
      }
      if (!_playing && (_held == null || _held == 0 || _held == 1)) {
        _held = _settings.preset.preview;
        _back = false;
      }
    });
  }

  void _seek(double position, {bool pause = false}) {
    setState(() {
      _resumeReverse = pause && !_back;
      _back = position >= .5;
      _playing = false;
      _held = position;
      _paused = true;
    });
  }

  void _start({bool reverse = false, bool resume = false}) {
    if (reverse && _driver.progress == 0) return;
    final wasHeld = _held != null;
    setState(() {
      _back = !reverse;
      _held = null;
      _playing = true;
      _paused = false;
    });
    if (resume || reverse) {
      if (!wasHeld && reverse) _driver.reverse();
    } else {
      // Commit the latest geometry before resolving the launch rectangle.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _playing && _back) _driver.play();
      });
    }
  }

  void _playPause() {
    if (_playing) {
      _seek(_driver.progress, pause: true);
    } else {
      final resume = _paused && _driver.progress > 0 && _driver.progress < 1;
      _start(resume: resume, reverse: resume && _resumeReverse);
    }
  }

  void _finish(bool shown) {
    setState(() {
      _back = shown;
      _playing = false;
    });
  }

  Future<void> _prepare() => _driver.prepare();

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      resizeToAvoidBottomInset: false,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, bounds) {
            final large =
                bounds.maxWidth >= 720 ||
                (bounds.maxWidth >= 540 && bounds.maxWidth > bounds.maxHeight);
            final height = bounds.maxHeight;
            final keyboard = MediaQuery.viewInsetsOf(context).bottom;
            final both =
                bounds.maxWidth >= 800 && height >= 580 && keyboard == 0;
            final compact = height < 640 || keyboard > 0;
            final workspaceHeight = both ? math.min(656.0, height) : height;
            final width = math.min(
              large ? (bounds.maxWidth - 68) / 2 : bounds.maxWidth - 32,
              420.0,
            );
            final panelHeight = both
                ? workspaceHeight - (compact ? 110 : 120)
                : (height *
                          (large
                              ? .70
                              : _editing
                              ? .46
                              : .53))
                      .clamp(250.0, large ? 492.0 : 428.0);
            final size = Size(width, panelHeight);
            final preview = Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _preview(size),
                const SizedBox(height: 6),
                SizedBox(
                  width: width,
                  child: Transport(
                    driver: _driver,
                    duration: _style.duration,
                    onPlay: _playPause,
                    playing: _playing,
                    onReturn: () => _start(reverse: true),
                    onSeek: _seek,
                  ),
                ),
              ],
            );
            final editor = Editor(
              settings: _settings,
              size: size,
              changed: _change,
              prepare: _prepare,
            );
            final gallery = _Gallery(
              preset: _settings.preset,
              onSelect: _choose,
              compact: compact,
            );
            final panel = both
                ? Column(
                    children: [
                      SizedBox(height: compact ? 218 : 262, child: gallery),
                      Container(height: .5, color: stroke),
                      Expanded(child: editor),
                    ],
                  )
                : _editing
                ? editor
                : gallery;
            final body = large
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(child: SingleChildScrollView(child: preview)),
                      const SizedBox(width: 36),
                      Expanded(
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 424),
                            child: panel,
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      Offstage(
                        offstage: keyboard > 0 || height <= 470,
                        child: preview,
                      ),
                      const SizedBox(height: 6),
                      Expanded(child: panel),
                    ],
                  );
            return Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: large ? 908 : 460,
                  maxHeight: workspaceHeight,
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 2, 16, keyboard),
                  child: Column(
                    children: [
                      _header(both: both),
                      SizedBox(height: compact ? 2 : 12),
                      Expanded(child: body),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _header({required bool both}) {
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                'Waves',
                style: type(30, weight: FontWeight.w800, spacing: -.9),
              ),
            ),
          ),
          Semantics(
            label: 'Reset preset',
            button: true,
            child: CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: const Size.square(44),
              onPressed: () => _choose(_settings.preset, reset: true),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    CupertinoIcons.arrow_counterclockwise,
                    color: soft,
                    size: 20,
                  ),
                  if (both) ...[
                    const SizedBox(width: 8),
                    Text('Reset preset', style: type(15, color: soft)),
                  ],
                ],
              ),
            ),
          ),
          if (!both) const SizedBox(width: 4),
          if (!both)
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              minimumSize: const Size(44, 44),
              borderRadius: BorderRadius.circular(30),
              color: card,
              onPressed: () => setState(() => _editing = !_editing),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _editing
                        ? CupertinoIcons.square_grid_3x2
                        : CupertinoIcons.slider_horizontal_3,
                    size: 17,
                    color: bright,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    _editing ? 'Presets' : 'Tune',
                    style: type(15, color: bright),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _preview(Size size) {
    final s = _settings;
    final rect = s.boundsIn(size);
    final light =
        s.appearance == WaveAppearance.light ||
        (s.appearance == WaveAppearance.auto &&
            MediaQuery.platformBrightnessOf(context) == Brightness.light);
    if (_first?.direction != s.type || _first?.light != light) {
      _first = ResultFace(done: false, direction: s.type, light: light);
      _second = ResultFace(done: true, direction: s.type, light: light);
    }
    return SizedBox.fromSize(
      size: size,
      child: DistortionWave(
        key: _previewKey,
        controller: _driver,
        revealed: _back,
        style: _style,
        source: rect,
        focus: s.aimIn(size),
        scale: s.scale,
        resolution: s.resolution,
        cornerRadius: s.corner,
        appearance: s.appearance,
        reducedMotion: s.motion,
        live: s.live,
        capture: s.capture,
        prewarm: s.prewarm,
        recapture: s.recapture,
        pressure: s.pressure,
        pressureValue: s.force,
        scrub: _held,
        onFinish: _finish,
        overlay: s.overlay
            ? LiveControl(
                rect: rect,
                direction: s.type,
                done: _back,
                light: light,
                onTap: () => _start(reverse: _back),
              )
            : null,
        revealedContent: s.two ? _second : null,
        child: _first!,
      ),
    );
  }
}

class _Gallery extends StatelessWidget {
  const _Gallery({
    required this.preset,
    required this.onSelect,
    required this.compact,
  });
  final Preset preset;
  final ValueChanged<Preset> onSelect;
  final bool compact;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.only(bottom: 12),
    children: [
      Row(
        children: [
          Text(
            'Presets',
            style: type(20, weight: FontWeight.w700, spacing: -.3),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FittedBox(
              alignment: Alignment.centerRight,
              fit: BoxFit.scaleDown,
              child: Text('Tap to preview', style: type(13, color: soft)),
            ),
          ),
        ],
      ),
      SizedBox(height: compact ? 8 : 14),
      for (var row = 0; row < 2; row++)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              for (var column = 0; column < 3; column++) ...[
                if (column != 0) const SizedBox(width: 10),
                Expanded(child: _tile(Preset.values[3 * row + column])),
              ],
            ],
          ),
        ),
    ],
  );

  Widget _tile(Preset item) {
    final active = item == preset;
    return Semantics(
      selected: active,
      button: true,
      label: item.label,
      onTap: () => onSelect(item),
      excludeSemantics: true,
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: () => onSelect(item),
        child: Container(
          height: compact ? 76 : 96,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: active ? const Color(0xff143633) : navy,
            borderRadius: BorderRadius.circular(16),
          ),
          foregroundDecoration: BoxDecoration(
            border: Border.all(
              color: active ? bright : stroke,
              width: active ? 1.5 : .5,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final size = box.biggest;
                    return DistortionWave(
                      style: item.style,
                      scale: size.width / 500,
                      appearance: WaveAppearance.dark,
                      // Thumbnails are static colour swatches, including in Reduce Motion.
                      reducedMotion: WaveMotion.never,
                      capture: false,
                      scrub: item.preview,
                      source: switch (item.style.type) {
                        WaveType.vertical => Rect.fromLTWH(
                          8,
                          size.height * .76,
                          size.width - 16,
                          12,
                        ),
                        WaveType.horizontal => Rect.fromLTWH(
                          0,
                          5,
                          12,
                          size.height - 10,
                        ),
                        WaveType.center => Rect.fromCircle(
                          center: size.center(Offset.zero),
                          radius: 7,
                        ),
                      },
                      child: const ColoredBox(color: navy),
                    );
                  },
                ),
              ),
              SizedBox(
                height: 34,
                child: Center(
                  child: Text(
                    item.label,
                    style: type(14, color: active ? bright : paper),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
