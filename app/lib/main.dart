import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import 'globe/city.dart';
import 'globe/chrome.dart';
import 'globe/controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  for (final face in ['Nunito', 'Inter']) {
    LicenseRegistry.addLicense(() async* {
      final text = await rootBundle.loadString('assets/fonts/$face-OFL.txt');
      yield LicenseEntryWithLineBreaks([face], text);
    });
  }
  runApp(
    const CupertinoApp(
      debugShowCheckedModeBanner: false,
      theme: CupertinoThemeData(
        brightness: Brightness.dark,
        primaryColor: Color(0xff3be6d2),
      ),
      home: GlobeScreen(),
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
      child: Stack(
        fit: StackFit.expand,
        children: [
          UiKitView(
            viewType: 'earth',
            onPlatformViewCreated: globe.attach,
            creationParamsCodec: const StandardMessageCodec(),
            creationParams: sampleDraft.map((city) => city.toMap()).toList(),
            gestureRecognizers: {
              Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
            },
          ),
          ListenableBuilder(
            listenable: globe,
            builder: (context, _) {
              if (globe.error != null) return Center(child: Text(globe.error!));
              if (!globe.ready) {
                return const Center(child: CupertinoActivityIndicator());
              }
              return GlobeChrome(globe: globe);
            },
          ),
        ],
      ),
    );
  }
}
