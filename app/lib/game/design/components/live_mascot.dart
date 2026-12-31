import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../globe/cast.dart';
import '../design.dart';

/// The mascot over the live globe. With the globe's [cast] it is the 3D
/// model, which plays [clip] with its feet where this part's foot is. Its
/// picture holds the place until the model stands there, and stays when
/// the model cannot show or there is no globe. The model leaves with this
/// part. Nothing opaque may lie over it: the model is drawn by the globe.
class LiveMascot extends StatefulWidget {
  const LiveMascot({
    super.key,
    required this.cast,
    this.clip = CastClip.wave,
    this.cue,
    this.size = Sizes.mascot,
  });

  final GlobeCast? cast;
  final CastClip clip;

  /// An authored take of the motion catalog. [clip] stands where the
  /// take cannot play.
  final String? cue;
  final double size;

  @override
  State<LiveMascot> createState() => _LiveMascotState();
}

class _LiveMascotState extends State<LiveMascot> {
  bool _live = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_enter()));
  }

  @override
  void didUpdateWidget(LiveMascot old) {
    super.didUpdateWidget(old);
    // The globe was not ready at the first frame: the model comes now.
    if (old.cast == null && widget.cast != null) unawaited(_enter());
  }

  Future<void> _enter() async {
    final cast = widget.cast;
    if (cast == null || !mounted) return;
    final box = context.findRenderObject()! as RenderBox;
    final screen = MediaQuery.sizeOf(context);
    final feet = box.localToGlobal(box.size.bottomCenter(Offset.zero));
    try {
      // Before the call: the contact can come before its answer.
      if (widget.cue case final cue?) Takes.enter('hero', cue);
      await cast.place(
        clip: widget.clip,
        cue: widget.cue,
        anchor: CastAnchor.globe(
          x: feet.dx / screen.width,
          // A little above what lies under its feet.
          y: (feet.dy - 12) / screen.height,
          height: widget.size,
        ),
      );
      if (widget.cue case final cue?) {
        Telemetry.event('client.moment.started', {
          'moment': cue,
          'cue': cue,
          'staged': false,
        });
      }
      if (mounted) setState(() => _live = true);
    } on Exception {
      // No model: the picture stays.
    }
  }

  @override
  void dispose() {
    final cast = widget.cast;
    if (widget.cue case final cue?) Takes.leave('hero', cue);
    // The same call is safe when no model was placed.
    if (cast != null) {
      unawaited(cast.clear(slot: 'hero').catchError((Object _) {}));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: _live ? 0 : 1,
    child: CastArt(CastModel.mascot, size: widget.size),
  );
}
