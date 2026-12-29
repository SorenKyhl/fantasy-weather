import 'package:flutter/widgets.dart';

/// Corner radii, by the size of the thing they round.
abstract final class Corners {
  /// A legend key.
  static const r3 = BorderRadius.all(Radius.circular(3));

  /// A tag.
  static const r6 = BorderRadius.all(Radius.circular(6));

  /// The league mark.
  static const r9 = BorderRadius.all(Radius.circular(9));

  /// A row that can be picked.
  static const r12 = BorderRadius.all(Radius.circular(12));

  /// A tall row that can be picked.
  static const r14 = BorderRadius.all(Radius.circular(14));

  /// A card in a list, a banner.
  static const r16 = BorderRadius.all(Radius.circular(16));

  /// A card with a paragraph, a card that pops over a screen.
  static const r20 = BorderRadius.all(Radius.circular(20));

  /// The top of a sheet.
  static const sheet = Radius.circular(24);
  static const sheetTop = BorderRadius.vertical(top: sheet);

  /// A button, a chip, a bar.
  static const pill = BorderRadius.all(Radius.circular(999));
}
