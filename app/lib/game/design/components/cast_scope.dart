import 'package:flutter/widgets.dart';

import '../../../globe/cast.dart';

/// The globe's cast, for the parts of a page that show a 3D model. None
/// where there is no globe, as in a test: those parts keep their picture.
class CastScope extends InheritedWidget {
  const CastScope({super.key, required this.cast, required super.child});

  final GlobeCast? cast;

  static GlobeCast? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CastScope>()?.cast;

  @override
  bool updateShouldNotify(CastScope old) => cast != old.cast;
}
