import 'package:flutter/widgets.dart';

import '../space.dart';

/// The three parts that [EndsAndCentre] places.
enum EndsPart { start, end, centre }

/// One line with a part at the start, a part at the end and a part in the
/// true centre. Where a long end part leaves no room in the centre, the
/// centre part moves toward the start and keeps a gap to both. The end
/// part is cut only when the other two leave it no room.
class EndsAndCentre extends MultiChildLayoutDelegate {
  static const _gap = Space.s8;

  @override
  void performLayout(Size size) {
    final loose = BoxConstraints.loose(Size(size.width, double.infinity));
    final you = layoutChild(EndsPart.start, loose);
    final chip = layoutChild(EndsPart.centre, loose);
    // The name gets what the other two leave. It is cut only then.
    final name = layoutChild(
      EndsPart.end,
      BoxConstraints(
        maxWidth: (size.width - you.width - chip.width - 2 * _gap).clamp(
          0,
          size.width,
        ),
      ),
    );
    double middle(Size part) => (size.height - part.height) / 2;
    positionChild(EndsPart.start, Offset(0, middle(you)));
    positionChild(EndsPart.end, Offset(size.width - name.width, middle(name)));
    final least = you.width + _gap;
    final most = size.width - name.width - _gap - chip.width;
    positionChild(
      EndsPart.centre,
      Offset(
        ((size.width - chip.width) / 2).clamp(
          least,
          most < least ? least : most,
        ),
        middle(chip),
      ),
    );
  }

  @override
  bool shouldRelayout(EndsAndCentre old) => false;
}
