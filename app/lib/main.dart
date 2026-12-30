import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import 'game/backend/firebase_source.dart';
import 'game/backend/session.dart';
import 'game/design/design.dart';
import 'game/game_controller.dart';
import 'game/globe_link.dart';
import 'game/repository.dart';
import 'game/shell.dart';
import 'globe/chrome.dart';
import 'globe/city.dart';
import 'globe/controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  for (final face in ['Nunito', 'Inter']) {
    LicenseRegistry.addLicense(() async* {
      final text = await rootBundle.loadString('assets/fonts/$face-OFL.txt');
      yield LicenseEntryWithLineBreaks([face], text);
    });
  }
  // A build with a backend opens the person's league there. Without one
  // the app runs on its bundled sample, with no network.
  final repository = switch (BackendConfig.fromBuild) {
    final config? => await openBackend(config),
    null => await SampleLeagueRepository.load(),
  };
  runApp(
    CupertinoApp(
      debugShowCheckedModeBanner: false,
      theme: const CupertinoThemeData(
        brightness: Brightness.dark,
        primaryColor: Ink.accentBright,
      ),
      home: GameScreen(repository: repository),
    ),
  );
}

/// The live globe with the game above it.
class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.repository});

  final LeagueRepository repository;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  final controller = GlobeController();
  final _route = launchRoute;
  // One platform view for the life of the screen, wherever it is mounted.
  final _earth = GlobalKey();
  late final globe = NativeGlobe(controller);
  late final game = GameController(repository: widget.repository, globe: globe);

  @override
  void dispose() {
    game.dispose();
    globe.dispose();
    controller.dispose();
    widget.repository.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The globe's capture and benchmark modes own the whole screen.
    return ListenableBuilder(
      listenable: controller,
      builder: (context, earth) {
        final tooling = controller.ready && controller.mode.isNotEmpty;
        return ColoredBox(
          color: Ink.space,
          child: tooling
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    earth!,
                    GlobeChrome(globe: controller),
                  ],
                )
              : GameShell(
                  game: game,
                  background: earth!,
                  route: _route,
                  lookDevelopment: (context) => ListenableBuilder(
                    listenable: controller,
                    builder: (context, _) => GlobeChrome(globe: controller),
                  ),
                ),
        );
      },
      child: UiKitView(
        key: _earth,
        viewType: 'earth',
        onPlatformViewCreated: controller.attach,
        creationParamsCodec: const StandardMessageCodec(),
        creationParams: sampleDraft.map((city) => city.toMap()).toList(),
        gestureRecognizers: {
          Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
        },
      ),
    );
  }
}
