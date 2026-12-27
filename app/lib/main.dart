import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'globe/controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  runApp(
    const Directionality(
      textDirection: TextDirection.ltr,
      child: GlobeScreen(),
    ),
  );
}

class GlobeScreen extends StatefulWidget {
  const GlobeScreen({super.key});

  @override
  State<GlobeScreen> createState() => _GlobeScreenState();
}

class _GlobeScreenState extends State<GlobeScreen> {
  final globe = GlobeController();

  @override
  void dispose() {
    globe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xff000000),
      child: UiKitView(viewType: 'earth', onPlatformViewCreated: globe.attach),
    );
  }
}
