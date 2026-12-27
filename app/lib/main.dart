import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import 'globe/city.dart';
import 'globe/controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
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
              if (globe.mode == 'capture') return const SizedBox.shrink();
              return SafeArea(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (globe.city case final city?)
                          CupertinoButton(
                            onPressed: () => globe.focus(globe.selected!),
                            child: Text('${city.name}, ${city.state}'),
                          ),
                        CupertinoButton(
                          onPressed: globe.home,
                          child: const Icon(CupertinoIcons.globe),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
