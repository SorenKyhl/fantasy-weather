import 'package:flutter/widgets.dart';

void main() => runApp(
  const Directionality(
    textDirection: TextDirection.ltr,
    child: ColoredBox(color: Color(0xff000000), child: UiKitView(viewType: 'earth')),
  ),
);
