import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'front.dart';
import 'lens.dart';
import 'style.dart';

part 'surface.dart';
part 'touch.dart';

/// Return an opaque image for one side. Ownership passes to the wave.
/// Use this for already-rendered textures. The callback runs during paint.
typedef WaveCapture = ui.Image Function(
  bool revealed,
  Size size,
  double pixelRatio,
);

/// A handle for one mounted [DistortionWave]. No ticker lives on this object.
class WaveController extends ChangeNotifier {
  _WaveState? _owner;
  bool _notificationPending = false;

  void _changed() {
    if (!hasListeners || _notificationPending) return;
    // A parent's scrub change arrives during build. A listener elsewhere in
    // the tree can only rebuild safely once that frame has finished.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      _notificationPending = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _notificationPending = false;
        if (_owner != null && hasListeners) notifyListeners();
      });
    } else {
      notifyListeners();
    }
  }

  double get progress => _owner?._progress ?? 0;
  bool get isAnimating => _owner?._ticker.isActive ?? false;

  /// Restart from the first view. Geometry is local to the wave, in logical px.
  void play({Rect? source, Offset? focus, double? pressure}) {
    _owner?._play(source, focus, pressure);
  }

  /// Collapse from the current position, keeping the original aim.
  void reverse() => _owner?._run(false);

  /// Return home immediately, without finishing the interrupted run.
  void reset() => _owner?._reset();

  /// Load the shader and take fresh pictures before the next interaction.
  Future<void> prepare() async => _owner?._prepare();
}

/// Refract [child] into [revealedContent] once on each change of [revealed].
///
/// Give both faces an opaque background. The optional [overlay] stays sharp,
/// interactive and outside the snapshots. With no second face the wave travels
/// over [child] and leaves it unchanged. Use [WaveController.play] for repeats.
class DistortionWave extends StatefulWidget {
  const DistortionWave({
    super.key,
    required this.child,
    this.revealedContent,
    this.overlay,
    this.revealed,
    this.controller,
    this.style = const WaveStyle(),
    this.source,
    this.sourceKey,
    this.focus,
    this.cornerRadius = 0,
    this.scale,
    this.resolution,
    this.appearance = WaveAppearance.auto,
    this.reducedMotion = WaveMotion.system,
    this.live = WaveLive.changes,
    this.capture = true,
    this.captureImage,
    this.prewarm = true,
    this.recapture = true,
    this.pressure = false,
    this.pressureValue,
    this.visible = true,
    this.scrub,
    this.onLaunch,
    this.onFinish,
  }) : assert(scale == null || scale > 0),
       assert(resolution == null || resolution > 0),
       assert(cornerRadius >= 0),
       assert(sourceKey == null || source == null),
       assert(
         pressureValue == null || pressureValue >= 0 && pressureValue <= 1,
       );

  final Widget child;
  final Widget? revealedContent, overlay;
  final bool? revealed;
  final WaveController? controller;
  final WaveStyle style;

  /// The emitting control. Omit both to use the last [WaveSource] or button.
  final Rect? source;
  final GlobalKey? sourceKey;

  /// Local touch point. Without one, use the press that triggered the action.
  final Offset? focus;
  final double cornerRadius;

  /// Logical pixels per reference point. Null scales to the available area.
  final double? scale;

  /// Pixels per logical pixel of a snapshot. Null follows the device.
  final double? resolution;
  final WaveAppearance appearance;
  final WaveMotion reducedMotion;
  final WaveLive live;

  /// False draws only the band and edge over a crossfade of the live widgets.
  final bool capture;
  final WaveCapture? captureImage;
  final bool prewarm, recapture;

  /// Enable press estimation or supply a measured value in 0…1 (0.5 neutral).
  final bool pressure;
  final double? pressureValue;

  /// Pause without losing elapsed time, e.g. for a custom obscuring panel.
  /// TickerMode, route visibility, scrolling and app lifecycle are automatic.
  final bool visible;

  /// Hold a fraction of the entire timeline, or null to let playback resume.
  final double? scrub;
  final ValueChanged<double>? onLaunch;
  final ValueChanged<bool>? onFinish;

  @override
  State<DistortionWave> createState() => _WaveState();
}

class _WaveState extends State<DistortionWave>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker = createTicker(_tick);
  final _touch = _Touch();
  _Surface? _surface;
  ScrollPosition? _scroll;
  Future<void>? _loading;
  ui.FragmentProgram? _program;
  bool _failed = false, _reduce = false, _light = false, _mode = true;
  bool _inView = false, _checkPending = false, _foreground = true;
  bool _needsGeometry = false, _attached = false;
  late final FrameCallback _inspectAfterPaint = _inspectVisibility;
  bool _playing = false, _launchPending = false, _selected = false;
  int _baseUs = 0, _elapsedUs = 0;
  double _progress = 0, _from = 0, _target = 0, _dpr = 1;
  double _pressure = .5, _clearAt = .5;
  Rect? _source;
  Offset? _focus;

  DistortionWave get config => widget;
  bool get _plain => _reduce || _failed || (_surface?._unsupported ?? false);
  bool get _visible => widget.visible && _inView && _mode && _foreground;
  double get _duration => widget.style.seconds;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _attach();
    _progress = unit(widget.scrub ?? (widget.revealed == true ? 1 : 0));
    _pressure = widget.pressureValue ?? .5;
    _selected = _progress >= .5;
    _foreground = _awake(WidgetsBinding.instance.lifecycleState);
  }

  void _attach() {
    final controller = widget.controller;
    assert(controller?._owner == null, 'Use one WaveController per surface.');
    controller?._owner = this;
  }

  @override
  void deactivate() {
    // A replacement can attach to the controller this frame, before disposal.
    widget.controller?._owner = null;
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _attach();
    _checkVisibility();
  }

  static bool _awake(AppLifecycleState? state) =>
      state == null || state == AppLifecycleState.resumed;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = _awake(state);
    _sync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _mode = TickerMode.valuesOf(context).enabled;
    final position = Scrollable.maybeOf(context)?.position;
    if (_scroll != position) {
      _scroll?.removeListener(_checkVisibility);
      _scroll = position;
      _scroll?.addListener(_checkVisibility);
    }
    _updateEnvironment();
    _checkVisibility();
  }

  void _updateEnvironment() {
    final wasReduced = _reduce;
    _reduce =
        widget.reducedMotion == WaveMotion.always ||
        (widget.reducedMotion == WaveMotion.system &&
            MediaQuery.disableAnimationsOf(context));
    _light =
        widget.appearance == WaveAppearance.light ||
        (widget.appearance == WaveAppearance.auto &&
            MediaQuery.platformBrightnessOf(context) == Brightness.light);
    _dpr = MediaQuery.devicePixelRatioOf(context);
    if (wasReduced != _reduce && _playing) {
      _from = _progress;
      _restartClock();
    }
    if (widget.prewarm || widget.scrub != null || _playing) {
      unawaited(_ensureProgram());
    }
    _sync();
  }

  @override
  void didUpdateWidget(DistortionWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._owner = null;
      _attach();
    }
    if (oldWidget.source != widget.source ||
        oldWidget.sourceKey != widget.sourceKey) {
      _source = null;
      _focus = null;
    }
    if (oldWidget.focus != widget.focus) _focus = null;
    if (oldWidget.pressureValue != widget.pressureValue) {
      _pressure = widget.pressureValue ?? .5;
    }
    _updateEnvironment();
    if (widget.scrub != null) {
      _playing = _launchPending = false;
      _sync();
      _seek(unit(widget.scrub!));
    } else if (oldWidget.scrub != null) {
      _run(widget.revealed ?? _progress >= .5);
    } else if (widget.revealed != null &&
        widget.revealed != oldWidget.revealed) {
      _run(widget.revealed!);
    }
    _checkVisibility();
  }

  // Recompute transforms only when the geometry may actually have changed.
  void _checkVisibility() {
    _needsGeometry = true;
    _checkAttachment();
  }

  void _checkAttachment() {
    if (_checkPending || !mounted) return;
    _checkPending = true;
    WidgetsBinding.instance.addPostFrameCallback(_inspectAfterPaint);
  }

  void _inspectVisibility(Duration _) {
    _checkPending = false;
    if (!mounted) return;
    // A sibling repaint may detach and reinsert this layer in the same frame.
    // That is not a visibility change. Avoid walking the tree in that case.
    final box = _surface;
    final attached = box != null && box.layerAttached;
    if (!_needsGeometry && attached == _attached) return;
    _needsGeometry = false;
    _attached = attached;
    _inView = attached && box.onScreen;
    _sync();
  }

  Future<void> _ensureProgram() {
    if (_reduce || _failed) return Future<void>.value();
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      _program = await loadProgram();
    } on Object catch (error) {
      _failed = true;
      debugPrint('DistortionWave falling back to a fade ($error)');
    }
    if (mounted) {
      _surface?.repaint();
      _sync();
    }
  }

  Future<void> _prepare() async {
    await _ensureProgram();
    if (!mounted || _plain) return;
    _surface?.prepare();
    await WidgetsBinding.instance.endOfFrame;
    await _surface?._prepared;
  }

  void _play(Rect? source, Offset? focus, double? pressure) {
    _reset();
    _run(true, source: source, focus: focus, pressure: pressure);
  }

  void _reset() {
    _playing = _launchPending = false;
    _sync();
    _source = null;
    _focus = null;
    _pressure = widget.pressureValue ?? .5;
    _seek(0);
  }

  void _run(bool forward, {Rect? source, Offset? focus, double? pressure}) {
    _target = forward ? 1 : 0;
    if (_progress == _target) {
      _playing = _launchPending = false;
      _sync();
      return;
    }
    final departing = forward && _progress == 0;
    if (departing) {
      final recent = _touch.recent;
      _source =
          source ??
          widget.source ??
          _keyRect() ??
          (recent ? _touch.bounds : _focusedRect());
      final at = recent ? _touch.at : null;
      _focus =
          focus ??
          widget.focus ??
          (at != null && (_source?.contains(at) ?? true) ? at : null);
      _pressure = unit(
        pressure ??
            widget.pressureValue ??
            (widget.pressure && recent ? _touch.value : .5),
      );
    }
    _launchPending = departing;
    _from = _progress;
    _playing = true;
    _surface?.start(fresh: departing || _progress == 1);
    unawaited(_ensureProgram());
    _restartClock();
    _sync();
  }

  void _restartClock() {
    if (_ticker.isActive) _ticker.stop();
    _elapsedUs = _baseUs = 0;
  }

  void _sync() {
    final shouldTick = _playing && _visible && (_plain || _program != null);
    if (shouldTick && !_ticker.isActive) {
      _baseUs = _elapsedUs;
      _ticker.start();
    } else if (!shouldTick && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _tick(Duration elapsed) {
    _elapsedUs = _baseUs + elapsed.inMicroseconds;
    final seconds = _elapsedUs / 1e6;
    final s = widget.style;
    final forward = _target == 1;
    double fraction;
    if (_plain) {
      fraction = seconds / (.3 * (_target - _from).abs());
    } else if (forward) {
      final wall = seconds * s.speed;
      final pace = gain(s.pressureTiming, _pressure, s.pressureResponse);
      final gather = _from == 0 ? s.anticipation : 0;
      final adjusted = wall <= gather * pace
          ? wall / pace
          : wall - gather * (pace - 1);
      fraction = adjusted / _duration;
    } else {
      final u = seconds * s.speed * s.returnSpeed / _duration;
      fraction = ease(u, .22, 1, .36, 1);
    }
    final done = fraction >= 1;
    final value = done ? _target : _from + (_target - _from) * fraction;
    final launch =
        _launchPending && (_plain || value * _duration >= s.anticipation);
    if (launch) _launchPending = false;
    if (done) {
      _playing = false;
      _ticker.stop();
      _surface?.rest();
    }
    _seek(value);
    if (launch) widget.onLaunch?.call(_pressure);
    if (done) widget.onFinish?.call(forward);
  }

  void _select() {
    final next = _progress >= (_plain ? .5 : _clearAt);
    if (next == _selected) return;
    _selected = next;
    _surface?.markNeedsSemanticsUpdate();
    if (SchedulerBinding.instance.schedulerPhase !=
        SchedulerPhase.persistentCallbacks) {
      setState(() {});
    }
  }

  void _seek(double value) {
    final changed = value != _progress;
    _progress = value;
    _select();
    _surface?.repaint();
    if (changed) widget.controller?._changed();
  }

  Rect? _keyRect() =>
      _rectOf(widget.sourceKey?.currentContext?.findRenderObject());
  Rect? _focusedRect() {
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused?.findAncestorStateOfType<_WaveState>() != this) return null;
    return _rectOf(focused?.findRenderObject());
  }

  Rect? _rectOf(RenderObject? obj) {
    final outer = context.findRenderObject();
    if (obj is! RenderBox ||
        !obj.attached ||
        !obj.hasSize ||
        outer is! RenderBox) {
      return null;
    }
    final rect = MatrixUtils.transformRect(
      obj.getTransformTo(outer),
      Offset.zero & obj.size,
    );
    return rect.isEmpty ? null : rect;
  }

  void _down(PointerDownEvent event) {
    final box = context.findRenderObject()! as RenderBox;
    _touch.down(event, box, _rectOf);
  }

  @override
  Widget build(BuildContext context) {
    final two = widget.revealedContent != null;
    return Listener(
      onPointerDown: _down,
      onPointerMove: _touch.move,
      onPointerUp: _touch.up,
      onPointerCancel: _touch.cancel,
      child: ClipPath(
        clipper: _Corners(widget.cornerRadius),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            _Faces(this, [
              ExcludeFocus(excluding: two && _selected, child: widget.child),
              if (two)
                ExcludeFocus(
                  excluding: !_selected,
                  child: widget.revealedContent!,
                ),
            ]),
            if (widget.overlay != null) Positioned.fill(child: widget.overlay!),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _scroll?.removeListener(_checkVisibility);
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    super.dispose();
  }
}
