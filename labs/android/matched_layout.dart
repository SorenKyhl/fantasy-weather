import 'package:cupertino_ui/cupertino_ui.dart' as apple;
import 'package:fantasy_weather/game/design/design.dart' show Ink;
import 'package:fantasy_weather/game/game_controller.dart';
import 'package:fantasy_weather/game/globe_link.dart';
import 'package:fantasy_weather/game/repository.dart';
import 'package:fantasy_weather/game/shell.dart';
import 'package:fantasy_weather/globe/controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

// An additional controlled layout for numerical comparisons. The actual
// launches call game.main() and retain each OS's own safe area and bars.
Future<VoidCallback> matchedLayout(
  Widget Function(PlatformViewCreatedCallback) earthView,
) async {
  final sample = await SampleLeagueRepository.load();
  final controller = GlobeController();
  final globe = NativeGlobe(controller);
  final state = GameController(repository: sample, globe: globe);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  const padding = EdgeInsets.only(top: 62, bottom: 34);
  runApp(
    apple.CupertinoApp(
      debugShowCheckedModeBanner: false,
      theme: const apple.CupertinoThemeData(
        brightness: Brightness.dark,
        primaryColor: Ink.accentBright,
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(padding: padding, viewPadding: padding),
        child: child!,
      ),
      // Hold both the navigation clearance and safe area constant in these
      // four cases. target and menu exercise the unmodified app defaults.
      home: GameShell(
        game: state,
        background: earthView(controller.attach),
        clearFoot: false,
      ),
    ),
  );
  return () {
    state.dispose();
    globe.dispose();
    controller.dispose();
    sample.dispose();
  };
}
