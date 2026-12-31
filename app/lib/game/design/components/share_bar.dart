import 'dart:ui';

import 'package:flutter/widgets.dart';

import '../design.dart';

/// The two shares of the points as a hairline in two colours. It slides to
/// a new split when the scores change. Under the point where the two lines
/// meet is the difference: "+2.3" ahead, grey "−6.4" behind, nothing tied.
/// While two cities stand alone on the globe, [mineCity] and [theirsCity]
/// are their points: each line gets a part that glows and slowly pulses, as
/// long as that city's share of its team's score. Steady with Reduce Motion.
class ShareBar extends StatefulWidget {
  const ShareBar({
    super.key,
    required this.mine,
    required this.theirs,
    this.mineCity,
    this.theirsCity,
  });

  final double mine, theirs;
  final double? mineCity, theirsCity;

  static const height = 4.0;

  @override
  State<ShareBar> createState() => _ShareBarState();
}

class _ShareBarState extends State<ShareBar> with TickerProviderStateMixin {
  late final _move = AnimationController(vsync: this, value: 1);
  late final _pulse = AnimationController(vsync: this, duration: Motion.pulse);
  List<double> _to = const [0.5, 0, 0, 0];
  late List<double> _from = _to;
  bool _reduced = false;
  static const _leadRoom = 56.0;

  bool get _none => widget.mine + widget.theirs <= 0;

  /// The split, each city's share of its line, and 1 while a pair shows.
  List<double> get _target {
    double part(double? city, double team) =>
        city == null || team <= 0 ? 0 : (city / team).clamp(0.0, 1.0);
    final pair = widget.mineCity != null || widget.theirsCity != null;
    return [
      // Neither side shrinks to nothing.
      if (_none)
        0.5
      else
        (widget.mine / (widget.mine + widget.theirs)).clamp(0.06, 0.94),
      // A part that goes keeps its length while it fades.
      if (pair) part(widget.mineCity, widget.mine) else _to[1],
      if (pair) part(widget.theirsCity, widget.theirs) else _to[2],
      if (pair) 1 else 0,
    ];
  }

  List<double> get _now {
    final t = Motion.arrive.transform(_move.value);
    return [for (var i = 0; i < 4; i++) lerpDouble(_from[i], _to[i], t)!];
  }

  @override
  void initState() {
    super.initState();
    _to = _target;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    _beat();
  }

  @override
  void didUpdateWidget(ShareBar old) {
    super.didUpdateWidget(old);
    final next = _target;
    if (next.indexed.every((e) => e.$2 == _to[e.$1])) return;
    _from = _now;
    _to = next;
    _move
      ..duration = Motion.unless(_reduced, Motion.week)
      ..forward(from: 0);
    _beat();
  }

  void _beat() {
    if (_to[3] > 0 && !_reduced && Motion.loops) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _move.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final margin = widget.mine - widget.theirs;
    final ahead = margin > 0.05, behind = margin < -0.05;
    final lead = ahead
        ? '+${margin.toStringAsFixed(1)}'
        : behind
        ? '−${(-margin).toStringAsFixed(1)}'
        : null;
    return LayoutBuilder(
      builder: (context, box) => SizedBox(
        height: ShareBar.height,
        child: AnimatedBuilder(
          animation: Listenable.merge([_move, _pulse]),
          builder: (context, child) {
            final now = _now;
            final meet = (box.maxWidth - SharePainter.gap) * now[0];
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: SharePainter(
                      now,
                      none: _none,
                      beat: _reduced
                          ? 0.6
                          : Curves.easeInOut.transform(_pulse.value),
                    ),
                  ),
                ),
                // A bar with no room yet has no place for it.
                if (lead != null && box.maxWidth >= _leadRoom)
                  Positioned(
                    // Under the meeting point, and never past an end.
                    left:
                        (meet + SharePainter.gap / 2).clamp(
                          _leadRoom / 2,
                          box.maxWidth - _leadRoom / 2,
                        ) -
                        _leadRoom / 2,
                    top: 10,
                    width: _leadRoom,
                    child: Center(child: child),
                  ),
              ],
            );
          },
          child: CountText(
            margin,
            text: lead ?? '',
            style: Txt.numLead.tint(ahead ? Ink.accentBright : Ink.soft),
          ),
        ),
      ),
    );
  }
}
