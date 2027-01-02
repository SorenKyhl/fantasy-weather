import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../../globe/cast.dart';
import '../design.dart';

part 'live_model_seen.dart';

/// A 3D model of the cast in a page, where its picture ([child]) is. The
/// globe draws the model under the page, with its foot at the middle of
/// this part's lower edge, so nothing opaque may lie over it. The picture
/// holds the place until the model is there, and whenever it cannot be:
/// no globe, a page that moves, a model that does not load.
///
/// The model follows this part when the page scrolls. It leaves with the
/// part, and when the page starts to leave.
class LiveModel extends StatefulWidget {
  const LiveModel(
    this.model, {
    super.key,
    required this.slot,
    required this.size,
    required this.child,
    this.cue,
    this.play = 0,
    this.window = false,
    this.onHit,
  });

  final CastModel model;

  /// The model's own name on the globe's stage.
  final String slot;

  /// The model's height, in points.
  final double size;

  /// The still picture of the model, of the size of this part.
  final Widget child;

  /// The take that the model plays each time [play] changes, and when
  /// another model takes the place after that. None, and before the
  /// first [play]: the model's own rest.
  final String? cue;
  final int play;

  /// True opens a round window of this part's size in the page's ground.
  /// A part that stands over the bare globe needs none.
  final bool window;

  /// The take made its contact, on the frame that shows it.
  final VoidCallback? onHit;

  @override
  State<LiveModel> createState() => _LiveModelState();
}

class _LiveModelState extends State<LiveModel> {
  GlobeCast? _cast;
  FlowScope? _flow;

  /// Where this part is on the screen, and where the model stands.
  Rect? _here, _placed;

  /// A part that the page drew smaller has a smaller model.
  double _scale = 1;
  bool _live = false, _busy = false;
  String? _took;

  Listenable? _motion;

  bool get _settled => _flow?.settled ?? true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cast = CastScope.of(context);
    final flow = FlowScope.of(context);
    if (!identical(flow?.presence, _flow?.presence)) {
      _motion?.removeListener(_sync);
      _motion = flow?.motion?..addListener(_sync);
    }
    _flow = flow;
    _sync();
  }

  @override
  void didUpdateWidget(LiveModel old) {
    super.didUpdateWidget(old);
    if (old.model != widget.model || old.slot != widget.slot) {
      // Another model in the same place: it comes with its take. Its
      // picture holds the place until it stands there.
      _placed = null;
      _live = false;
      _sync();
    } else if (old.play != widget.play && _live && widget.cue != null) {
      _take(widget.cue!);
      unawaited(
        _cast
            ?.play(CastClip.wave, slot: widget.slot, cue: widget.cue)
            .catchError((Object _) {}),
      );
    }
  }

  void _take(String cue) {
    if (_took case final took?) Takes.leave(widget.slot, took);
    _took = cue;
    // Before the call: the contact can come before its answer.
    Takes.enter(widget.slot, cue, onHit: widget.onHit);
  }

  // The part is at [here] on this frame.
  void _seen(Rect here, double scale) {
    if (_here == here) return;
    _here = here;
    _scale = scale;
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  void _sync() {
    if (!mounted) return;
    final cast = _cast, here = _here;
    if (cast == null || here == null || !_settled) return _leave();
    if (_busy || _placed == here) return;
    unawaited(_place(cast, here));
  }

  Future<void> _place(GlobeCast cast, Rect here) async {
    final screen = MediaQuery.sizeOf(context);
    final x = here.center.dx / screen.width, y = here.bottom / screen.height;
    // Off the screen: nothing to show.
    if (x < 0 || x > 1 || y < 0 || y > 1) return _leave();
    final first = _placed == null;
    _busy = true;
    _placed = here;
    try {
      // A move of a model that stands keeps its take's clock.
      // A model that comes plays its take only after a first [play].
      final cue = first && widget.play > 0 ? widget.cue : null;
      if (cue != null) _take(cue);
      await cast.place(
        slot: widget.slot,
        model: widget.model,
        cue: cue,
        anchor: CastAnchor.card(x: x, y: y, height: widget.size * _scale),
      );
      if (!mounted) return;
      if (widget.window) _flow?.window(this, here);
      if (!_live) setState(() => _live = true);
    } on Exception {
      // No model: the picture stays.
      _placed = null;
      if (mounted && _live) setState(() => _live = false);
    } finally {
      _busy = false;
    }
    // The part moved while the globe answered.
    if (mounted && _here != _placed) _sync();
  }

  void _leave() {
    if (_placed == null && !_live) return;
    _placed = null;
    _clear();
    if (_live) setState(() => _live = false);
  }

  void _clear() {
    if (_took case final took?) Takes.leave(widget.slot, took);
    _took = null;
    _flow?.window(this, null);
    // The same call is safe when no model was placed.
    unawaited(_cast?.clear(slot: widget.slot).catchError((Object _) {}));
  }

  @override
  void dispose() {
    _motion?.removeListener(_sync);
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Seen(
    onSeen: _seen,
    // The picture stays a moment over the model that comes, then gives
    // it the place: no empty frame between the two.
    child: AnimatedOpacity(
      opacity: _live ? 0 : 1,
      duration: _live ? Motion.quick : Duration.zero,
      curve: const Interval(0.5, 1),
      child: widget.child,
    ),
  );
}
