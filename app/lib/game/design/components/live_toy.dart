import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../globe/cast.dart';
import '../../../globe/city.dart';
import '../design.dart';

/// A city's toy over the live globe. With the globe's [cast] it is the 3D
/// model, which plays [cue] after [wait] with its foot where this part's
/// foot is. Its picture holds the place until then, and stays when the
/// model cannot show. Nothing opaque may lie over it.
class LiveToy extends StatefulWidget {
  const LiveToy(
    this.city, {
    super.key,
    required this.cast,
    required this.cue,
    this.wait = Duration.zero,
    this.size = Sizes.toy,
  });

  /// The city's name, as the screens show it.
  final String city;
  final GlobeCast? cast;
  final String cue;
  final Duration wait;
  final double size;

  @override
  State<LiveToy> createState() => _LiveToyState();
}

class _LiveToyState extends State<LiveToy> {
  bool _live = false;
  Timer? _waits;

  String get _slot => 'toy-${cityId(widget.city)}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _waits = Timer(widget.wait, () => unawaited(_enter()));
    });
  }

  Future<void> _enter() async {
    final cast = widget.cast;
    final model = CastModel.forCity(cityId(widget.city));
    if (cast == null || model == null || !mounted) return;
    final box = context.findRenderObject()! as RenderBox;
    final screen = MediaQuery.sizeOf(context);
    final feet = box.localToGlobal(box.size.bottomCenter(Offset.zero));
    try {
      // Before the call: the contact can come before its answer.
      Takes.enter(_slot, widget.cue);
      await cast.place(
        slot: _slot,
        model: model,
        cue: widget.cue,
        anchor: CastAnchor.card(
          x: feet.dx / screen.width,
          y: feet.dy / screen.height,
          height: widget.size,
        ),
      );
      if (mounted) setState(() => _live = true);
    } on Exception {
      // No model: the picture stays.
    }
  }

  @override
  void dispose() {
    _waits?.cancel();
    Takes.leave(_slot, widget.cue);
    final cast = widget.cast;
    if (cast != null) {
      unawaited(cast.clear(slot: _slot).catchError((Object _) {}));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: _live ? 0 : 1,
    child: CityToy(widget.city, size: widget.size),
  );
}
