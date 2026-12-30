part of 'widget.dart';

// ClipPath retains its native path between frames. Pushing a ClipRRectLayer
// would marshal its 12 coordinates into a new Float32List on every composite.
class _Corners extends CustomClipper<Path> {
  const _Corners(this.radius);
  final double radius;

  @override
  Path getClip(Size size) => Path()
    ..addRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
    );

  @override
  bool shouldReclip(_Corners oldClipper) => radius != oldClipper.radius;
}

class _Faces extends MultiChildRenderObjectWidget {
  const _Faces(this.owner, List<Widget> views) : super(children: views);

  final _WaveState owner;

  @override
  _Surface createRenderObject(BuildContext context) => _Surface(owner);

  @override
  void updateRenderObject(BuildContext context, _Surface renderObject) {
    renderObject.update();
  }
}

// Observe attachment only. A composition callback would allocate and walk the
// layer tree each frame, even if nothing had moved relative to the viewport.
class _VisibilityLayer extends OffsetLayer {
  _VisibilityLayer(this.host);
  final _WaveState host;

  @override
  set offset(Offset value) {
    if (value != super.offset) host._checkVisibility();
    super.offset = value;
  }

  @override
  void attach(Object owner) {
    super.attach(owner);
    host._checkAttachment();
  }

  @override
  void detach() {
    super.detach();
    host._checkAttachment();
  }
}

class _PictureContext extends PaintingContext {
  _PictureContext(OffsetLayer super.layer, super.bounds);

  void record(RenderBox child) {
    paintChild(child, Offset.zero);
    stopRecordingIfNeeded();
  }
}

/// The two child trees share one boundary. Playback invalidates this paint
/// directly and never asks either child to lay out again.
class _Surface extends RenderStack {
  _Surface(this._host)
    : super(
        alignment: Alignment.topLeft,
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
      ) {
    _host._surface = this;
    update();
  }

  final _WaveState _host;
  DistortionWave get _config => _host.config;
  Lens? _lens;
  Future<void>? _prepared;
  WaveFront? _field;
  Textures? _a, _b;
  bool _unsupported = false, _stale = true, _requested = false;
  late DistortionWave _last;
  bool _first = true, _wasLight = false;
  double _pixelRatio = 0;
  Size _lastSize = Size.zero;
  Rect _bounds = Rect.zero;
  final _opacity = LayerHandle<OpacityLayer>();

  @override
  bool get isRepaintBoundary => true;

  @override
  Rect get paintBounds => _bounds;

  @override
  OffsetLayer updateCompositedLayer({required OffsetLayer? oldLayer}) =>
      oldLayer ?? _VisibilityLayer(_host);

  bool get layerAttached => attached && (layer?.attached ?? false);

  bool get onScreen {
    if (!hasSize || size.isEmpty) return false;
    RenderObject node = this;
    while (node.parent != null) {
      final parent = node.parent!;
      if (!parent.paintsChild(node)) return false;
      if (parent is RenderAbstractViewport || parent is RenderView) {
        final rect = MatrixUtils.transformRect(getTransformTo(parent), _bounds);
        if (!rect.overlaps(parent.paintBounds)) return false;
      }
      node = parent;
    }
    return true;
  }

  void update() {
    final w = _config;
    final ratio = w.resolution ?? _host._dpr;
    if (_first ||
        _last.capture != w.capture ||
        _last.captureImage != w.captureImage ||
        _last.scale != w.scale ||
        _last.style.blur != w.style.blur ||
        _pixelRatio != ratio ||
        _wasLight != _host._light ||
        (_last.revealedContent == null) != (w.revealedContent == null)) {
      _dropImages();
      _requested = w.prewarm;
      _unsupported = false;
      _field = null;
    }
    if (_first ||
        _last.style != w.style ||
        _last.source != w.source ||
        _last.sourceKey != w.sourceKey ||
        _last.focus != w.focus ||
        _last.cornerRadius != w.cornerRadius ||
        _last.pressureValue != w.pressureValue) {
      _field = null;
    }
    if (!_first &&
        (_last.child != w.child ||
            _last.revealedContent != w.revealedContent)) {
      _stale = true;
      _unsupported = false;
    }
    if (!_first && w.prewarm != _last.prewarm) {
      _requested = w.prewarm && (_a == null || _stale);
    }
    _wasLight = _host._light;
    _pixelRatio = ratio;
    _last = w;
    _first = false;
    repaint();
  }

  @override
  void performLayout() {
    super.performLayout();
    if (_lastSize != size) {
      _lastSize = size;
      _bounds = Offset.zero & size;
      _field = null;
      _dropImages();
      _requested = _config.prewarm;
    }
    _host._checkVisibility();
  }

  // A descendant changed. Clock ticks bypass this method so they never make
  // a still face dirty. Animation recapture is deliberately opt-in.
  @override
  void markNeedsPaint() {
    _stale = true;
    super.markNeedsPaint();
  }

  void repaint() => super.markNeedsPaint();

  void start({required bool fresh}) {
    _field = null;
    if (fresh && _config.recapture && _stale) _requested = true;
    repaint();
  }

  void prepare() {
    _requested = true;
    _unsupported = false;
    repaint();
  }

  void rest() {
    if (_config.recapture) _release();
  }

  void _dropImages() {
    _a?.dispose();
    _b?.dispose();
    _a = _b = null;
  }

  void _release() {
    _dropImages();
    _lens?.dispose();
    _lens = null;
    _field = null;
  }

  RenderBox get _active => _host._selected ? lastChild! : firstChild!;

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      _active.hitTest(result, position: position);

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (firstChild != null) visitor(_active);
  }

  @override
  bool paintsChild(RenderObject child) => child == _active;

  ui.Image? _snapshot(RenderBox child, bool second) {
    final limit = math.min(
      4096 / size.longestSide,
      math.sqrt(9000000 / size.width / size.height),
    );
    final ratio = math.min(_pixelRatio, limit);
    final custom = _config.captureImage;
    if (custom != null) return custom(second, size, ratio);
    final target = OffsetLayer();
    try {
      _PictureContext(target, _bounds).record(child);
      if (!target.supportsRasterization()) return null;
      return target.toImageSync(_bounds, pixelRatio: ratio);
    } finally {
      target.dispose();
    }
  }

  void _capture(WaveFront front) {
    _requested = _stale = false;
    _dropImages();
    final two = childCount > 1;
    if (!_config.capture) {
      // Flutter requires valid bindings even on a branch with no texture reads.
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder);
      final picture = recorder.endRecording();
      _a = Textures(picture.toImageSync(1, 1), 0, const Size(1, 1));
      picture.dispose();
    } else {
      final a = _snapshot(firstChild!, false);
      final b = two ? _snapshot(lastChild!, true) : null;
      if (a == null || (two && b == null)) {
        a?.dispose();
        b?.dispose();
        _unsupported = true;
        return;
      }
      final blur = front.style.blur * (front.light ? .35 : 1);
      final points = Size(front.width, front.height);
      _a = Textures(a, blur, points);
      if (b != null) _b = Textures(b, blur, points);
    }
    _lens!.images(_a!, _b, capture: _config.capture);
    if (!_host._playing && _config.scrub == null) {
      _prepared = _lens!.prepare(front);
    }
  }

  WaveFront _configure() {
    final w = _config;
    final front = WaveFront(
      style: w.style,
      size: size,
      scale: w.scale ?? autoScale(size),
      source: _host._source ?? w.source ?? _host._keyRect(),
      focus: _host._focus ?? w.focus,
      pressure: _host._pressure,
      light: _host._light,
    );
    _lens ??= Lens(_host._program!);
    _lens!.bind(front, size, w.cornerRadius, _host._dpr);
    var lo = 0.0;
    var hi = 1.0;
    for (var i = 0; i < 16; i++) {
      final mid = (lo + hi) / 2;
      front.sample(mid);
      if (front.cleared) {
        hi = mid;
      } else {
        lo = mid;
      }
    }
    _host._clearAt = hi;
    // The first frame can already be held beyond the front. Correct focus
    // after paint even if the scrubber never sends a second value.
    if ((_host._progress >= hi) != _host._selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_host.mounted) _host._select();
      });
    }
    return front;
  }

  void _paintNext(PaintingContext context, Offset offset) =>
      context.paintChild(lastChild!, offset);

  void _fade(PaintingContext context, Offset offset, double value) {
    if (value < 1 || childCount == 1) context.paintChild(firstChild!, offset);
    if (childCount == 1 || value <= 0) return;
    if (value >= 1) {
      _paintNext(context, offset);
    } else {
      _opacity.layer = context.pushOpacity(
        offset,
        (value * 255).round(),
        _paintNext,
        oldLayer: _opacity.layer,
      );
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (size.isEmpty) return;
    final p = _host._progress;
    final moving = p > 0 && p < 1;
    if (_host._plain || _host._program == null) {
      _fade(context, offset, p);
      return;
    }
    if (moving || _requested) {
      final front = _field ??= _configure();
      final live = _config.live;
      if (_a == null ||
          _requested ||
          (moving &&
              _config.capture &&
              (live == WaveLive.animations ||
                  (live == WaveLive.changes && _stale)))) {
        _capture(front);
      }
      if (moving && !_unsupported) {
        front.sample(p);
        if (!_config.capture) {
          _fade(context, offset, smooth((front.moved - .08) / .62));
        }
        // A repaint boundary's paint coordinate system always starts at zero.
        assert(offset == Offset.zero);
        _lens!.paint(context.canvas, front, p);
        return;
      }
    }
    _fade(context, offset, p);
  }

  @override
  void dispose() {
    _host._surface = null;
    _opacity.layer = null;
    _release();
    super.dispose();
  }
}
