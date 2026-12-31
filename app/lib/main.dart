import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import 'dart:async';
import 'dart:io';

import 'game/backend/api.dart';
import 'game/backend/device.dart';
import 'game/backend/firebase_source.dart';
import 'game/backend/problems.dart';
import 'game/backend/session.dart';
import 'game/backend/tracker.dart';
import 'game/design/design.dart';
import 'game/format.dart';
import 'game/game_controller.dart';
import 'game/globe_link.dart';
import 'game/onboarding.dart';
import 'game/repository.dart';
import 'game/shell.dart';
import 'globe/cast.dart';
import 'globe/chrome.dart';

import 'package:image_picker/image_picker.dart';

import 'globe/city.dart';
import 'globe/controller.dart';
import 'globe/share.dart';

// What the backend asks of a profile picture: small, a JPEG.
const _photoEdge = 192.0;
const _photoQuality = 80;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  for (final face in ['Nunito', 'Inter']) {
    LicenseRegistry.addLicense(() async* {
      final text = await rootBundle.loadString('assets/fonts/$face-OFL.txt');
      yield LicenseEntryWithLineBreaks([face], text);
    });
  }
  // A build with a backend starts on the way into a league there. Without
  // one the app runs on its bundled sample, with no network.
  Session? session;
  LeagueRepository? sample;
  if (BackendConfig.fromBuild case final config?) {
    final source = await FirebaseSource.start(config);
    // Dev builds and agents only: an account that the build names. On the
    // emulators it signs in at once. On the dev project it is one more
    // way on the sign-in page, while Google sign-in is not turned on.
    const email = String.fromEnvironment('BACKEND_EMAIL');
    Future<void> testAccount() => source.signInWithEmail(
      email,
      const String.fromEnvironment('BACKEND_PASSWORD'),
    );
    if (email.isNotEmpty && config.emulatorHost != null) await testAccount();
    late final ProblemReporter problems;
    late final ApiTracker tracker;
    final api = ApiClient(
      base: config.api,
      token: source.token,
      // A failed call is one event, under the reference that the person
      // sees.
      onFailure: (failure) {
        // Not for the events route itself: a record of a record that did
        // not go out would wait with it, and grow with each try.
        if (failure.route.endsWith('/events')) return;
        tracker.track(
          'client.api.failed',
          properties: {
            'ref': failure.ref,
            'code': failure.code,
            'status': failure.status,
            'route': failure.route,
          },
        );
      },
    );
    tracker = ApiTracker(
      api: api,
      token: source.token,
      // A batch that the server will never take is one more problem.
      onFailed: (error, stack) =>
          problems.report(error, stack, kind: 'track_failed'),
    );
    problems = ProblemReporter(api: api, tracker: tracker);
    // What the phone is, from the native side. Nothing waits for it.
    unawaited(
      DeviceInfo.read().then((device) {
        tracker.device = device;
        problems.device = device;
      }),
    );
    // What waits goes out when the app leaves the screen.
    AppLifecycleListener(onHide: () => unawaited(tracker.flush()));
    // What no screen caught: Flutter's own errors, and the rest.
    final shown = FlutterError.onError;
    FlutterError.onError = (details) {
      shown?.call(details);
      problems.report(details.exception, details.stack, kind: 'flutter_error');
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      problems.report(error, stack, kind: 'uncaught_error');
      return false;
    };
    session = Session(
      source: source,
      api: api,
      seen: SeenResults.onDevice(),
      tracker: tracker,
      // The system's own picker: it asks for no permission, and gives the
      // app only the photo that the person chose.
      pickPhoto: () async => (await ImagePicker().pickImage(
        source: ImageSource.gallery,
        // A profile picture needs no place and no date of the photo.
        requestFullMetadata: false,
        maxWidth: _photoEdge,
        maxHeight: _photoEdge,
        imageQuality: _photoQuality,
      ))?.path,
      onProblem: (error, stack) =>
          problems.report(error, stack, kind: 'action_failed'),
      testAccount: email.isNotEmpty && config.emulatorHost == null
          ? testAccount
          : null,
      photoFile: File(
        '${Directory.systemTemp.parent.path}'
        '/Library/Application Support/profile-photo.jpg',
      ),
    );
    unawaited(session.begin());
  } else {
    sample = await SampleLeagueRepository.load();
  }
  runApp(
    CupertinoApp(
      debugShowCheckedModeBanner: false,
      theme: const CupertinoThemeData(
        brightness: Brightness.dark,
        primaryColor: Ink.accentBright,
      ),
      home: GameScreen(repository: sample, session: session),
    ),
  );
}

/// The live globe with the game above it.
class GameScreen extends StatefulWidget {
  const GameScreen({super.key, this.repository, this.session});

  /// The bundled sample league, in a build with no backend.
  final LeagueRepository? repository;

  /// The way into a league on the backend. Its league, once the person
  /// has one, takes the place of [repository].
  final Session? session;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  final controller = GlobeController();
  final _route = launchRoute;
  // One platform view for the life of the screen, wherever it is mounted.
  final _earth = GlobalKey();
  late final globe = NativeGlobe(controller);

  // The game of the league that is open. Another league is another game.
  GameController? _game;
  bool _bare = false;
  LeagueRepository? _league;

  GameController? get game {
    final league = widget.session?.repository ?? widget.repository;
    if (!identical(league, _league)) {
      _game?.dispose();
      _league = league;
      _game = league == null
          ? null
          : (GameController(repository: league, globe: globe)
              ..addListener(_leagueCame)
              ..onEvent = (event, properties) {
                final city = properties['city'];
                widget.session?.tracker.track(
                  'client.$event',
                  leagueId: widget.session?.leagueId,
                  properties: {
                    for (final entry in properties.entries)
                      if (entry.key != 'city') entry.key: entry.value,
                    // The backend knows a city by its id.
                    if (city is String) 'city_id': cityId(city),
                  },
                );
              });
    }
    return _game;
  }

  // The celebration after a draft waits for the league's first arrival.
  void _leagueCame() {
    final session = widget.session, game = _game;
    if (session == null || game == null) return;
    // One event for each tab or page of the game, when it comes up.
    final page = game.page?.name ?? game.tab.name;
    if (page != _viewed) {
      _viewed = page;
      session.tracker.track(
        'client.page.viewed',
        leagueId: session.leagueId,
        properties: {'page': page},
      );
    }
    if (mounted && session.drafted) setState(() {});
  }

  String? _viewed;

  @override
  void dispose() {
    _game?.dispose();
    globe.dispose();
    controller.dispose();
    widget.repository?.dispose();
    widget.session?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cities = sampleDraft.map((city) => city.toMap()).toList();
    final gestures = {
      Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
    };
    // The globe's capture and benchmark modes own the whole screen.
    return ListenableBuilder(
      listenable: Listenable.merge([controller, widget.session]),
      builder: (context, earth) {
        final tooling = controller.ready && controller.mode.isNotEmpty;
        final session = widget.session;
        final game = this.game;
        // Each manager's picture, or character, for the game's tables.
        if (session != null && game != null) {
          game.pictures = {
            for (final team in session.teams)
              if (session.photos[team.id] != null ||
                  session.characters[team.id] != null)
                team.id: (size) => AvatarDot(
                  session.characters[team.id] ?? CastModel.snowmanAvatar,
                  size: size,
                  photo: switch (session.photos[team.id]) {
                    final bytes? => MemoryImage(bytes),
                    null => null,
                  },
                ),
          };
        }
        // With no league open the globe shows no city: the cities of the
        // last league, or of the globe's own sample, are not this person's.
        if (game == null && controller.ready && !_bare && !tooling) {
          _bare = true;
          unawaited(controller.setBarValues(const [], animate: false));
        } else if (game != null) {
          _bare = false;
        }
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
              : game == null
              // No league yet: the way into one, over the live globe.
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    earth!,
                    if (session != null)
                      OnboardingPage(
                        session: session,
                        cast: controller.ready ? controller.cast : null,
                        share: (text) => unawaited(shareResult(text: text)),
                      ),
                  ],
                )
              : session != null && session.drafted && game.league != null
              // One time, when the draft ends.
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    earth!,
                    DraftDonePage(
                      cities: game.league!.next.keys.toList(),
                      deadline: deadlineLabel(game.league!.deadline),
                      cast: controller.ready ? controller.cast : null,
                      onChoose: () {
                        game.show(GameTab.cities);
                        session.celebrated();
                      },
                    ),
                  ],
                )
              : GameShell(
                  key: ObjectKey(game),
                  game: game,
                  background: earth!,
                  route: _route,
                  clearFoot: defaultTargetPlatform != TargetPlatform.android,
                  exits: [
                    if (session != null && session.looking)
                      ('Start or join a league', session.leave),
                    if (session?.account?.anonymous == false)
                      ('Sign out', session!.signOut),
                  ],
                  lookDevelopment: (context) => ListenableBuilder(
                    listenable: controller,
                    builder: (context, _) => GlobeChrome(globe: controller),
                  ),
                ),
        );
      },
      child: defaultTargetPlatform == TargetPlatform.android
          ? AndroidView(
              key: _earth,
              viewType: 'earth',
              onPlatformViewCreated: controller.attach,
              creationParamsCodec: const StandardMessageCodec(),
              creationParams: cities,
              gestureRecognizers: gestures,
            )
          : UiKitView(
              key: _earth,
              viewType: 'earth',
              onPlatformViewCreated: controller.attach,
              creationParamsCodec: const StandardMessageCodec(),
              creationParams: cities,
              gestureRecognizers: gestures,
            ),
    );
  }
}
