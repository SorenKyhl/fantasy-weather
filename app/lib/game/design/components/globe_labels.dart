import 'package:flutter/widgets.dart';

import '../design.dart';

/// Places each label by its bar's roof. A pill never covers another pill or
/// the roof of another city's bar: it takes the first free side (above, the
/// upper corners, right, left, below), and a label with no free side is not
/// shown. A label has 9 points of touch padding above and below its pill.
class LabelLayout extends MultiChildLayoutDelegate {
  LabelLayout(this.leaders, this.anchors, this.others, this.clear);

  /// Where the painter learns which roof each placed pill points at.
  final Leaders leaders;

  /// The roofs of the labelled cities, in rank order.
  final List<Offset> anchors;

  /// The roofs of every other visible city.
  final List<Offset> others;
  final EdgeInsets clear;

  static const _touch = 9.0;
  static const _roof = 9.0;

  /// The visible pill inside a label's touch target.
  Rect _pill(Offset corner, Size box) => Rect.fromLTRB(
    corner.dx,
    corner.dy + _touch,
    corner.dx + box.width,
    corner.dy + box.height - _touch,
  );

  @override
  void performLayout(Size size) {
    final area = clear.deflateRect(Offset.zero & size);
    final pills = <Rect>[];
    final lines = <(Offset, Rect)>[];
    for (var i = 0; i < anchors.length; i++) {
      final box = layoutChild(i, BoxConstraints.loose(size));
      final at = anchors[i];
      final w = box.width, h = box.height;
      final above = at.dy - h + _touch - 6;
      final options = [
        Offset(at.dx - w / 2, above),
        Offset(at.dx + 6, above),
        Offset(at.dx - 6 - w, above),
        Offset(at.dx + 12, at.dy - h / 2),
        Offset(at.dx - 12 - w, at.dy - h / 2),
        Offset(at.dx - w / 2, at.dy + 6 - _touch),
      ];
      bool free(Offset corner) {
        final pill = _pill(corner, box);
        if (pill.left < area.left ||
            pill.right > area.right ||
            pill.top < area.top ||
            pill.bottom > area.bottom) {
          return false;
        }
        if (pills.any((other) => other.inflate(4).overlaps(pill))) return false;
        // Its own bar may pass under it. No other roof may.
        final roofs = [
          ...others,
          for (var j = 0; j < anchors.length; j++)
            if (j != i) anchors[j],
        ];
        return !roofs.any((roof) => pill.inflate(_roof).contains(roof));
      }

      // Of the free sides, the one furthest from the nearest other bar, so
      // the pill reads as this bar's. Earlier sides win a near tie.
      double room(Offset corner) {
        final centre = _pill(corner, box).center;
        var nearest = 80.0;
        for (final roof in others) {
          final d = (roof - centre).distance;
          if (d < nearest) nearest = d;
        }
        return nearest;
      }

      Offset? corner;
      var best = double.negativeInfinity;
      for (final (rank, option) in options.indexed) {
        if (!free(option)) continue;
        final score = room(option) - 5.0 * rank;
        if (score > best) {
          best = score;
          corner = option;
        }
      }
      if (corner == null) {
        // Out of sight and out of reach.
        positionChild(i, Offset(0, -2 * size.height - h));
        continue;
      }
      lines.add((at, _pill(corner, box)));
      pills.add(_pill(corner, box));
      positionChild(i, corner);
    }
    leaders.set(lines);
  }

  @override
  bool shouldRelayout(LabelLayout old) =>
      old.clear != clear ||
      !_same(old.anchors, anchors) ||
      !_same(old.others, others);

  static bool _same(List<Offset> a, List<Offset> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// The placed pills and their roofs, from layout to paint.
class Leaders extends ChangeNotifier {
  List<(Offset, Rect)> lines = const [];

  void set(List<(Offset, Rect)> next) {
    lines = next;
    notifyListeners();
  }
}

/// A dot on the roof and a hairline to the pill, so each label has one owner.
class LeaderPainter extends CustomPainter {
  LeaderPainter(this.leaders) : super(repaint: leaders);

  final Leaders leaders;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = Ink.text
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;
    for (final (roof, pill) in leaders.lines) {
      final end = Offset(
        roof.dx.clamp(pill.left + 10, pill.right - 10),
        roof.dy.clamp(pill.top, pill.bottom),
      );
      canvas
        ..drawLine(roof, end, line)
        ..drawCircle(roof, 2.5, line);
    }
  }

  // The painter fills Home. Without this answer the render object counts
  // every point as a hit, and the globe under it gets no touch.
  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(LeaderPainter old) => old.leaders != leaders;
}

/// Puts [child] beside a point on the globe: to its right when there is room.
class Anchored extends StatelessWidget {
  const Anchored({
    super.key,
    required this.at,
    required this.width,
    required this.child,
  });

  final Offset at;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final left = at.dx > width * 0.7;
    return Positioned(
      top: at.dy - 13,
      left: left ? null : at.dx + 14,
      right: left ? width - at.dx + 14 : null,
      child: child,
    );
  }
}
