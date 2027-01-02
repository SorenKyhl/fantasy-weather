import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'game/backend/api.dart';
import 'game/backend/device.dart';
import 'game/backend/firebase_source.dart';
import 'game/backend/problems.dart';
import 'game/backend/session.dart';
import 'game/backend/tracker.dart';
import 'game/design/design.dart';
import 'game/device_photos.dart';
import 'game/draft.dart';
import 'feel/feel_lab.dart';
import 'game/format.dart';
import 'game/game_controller.dart';
import 'game/globe_link.dart';
import 'game/moments.dart';
import 'game/onboarding.dart';
import 'game/perf.dart';
import 'game/repository.dart';
import 'game/shell.dart';
import 'globe/cast.dart';
import 'globe/chrome.dart';

import 'package:image_picker/image_picker.dart';

import 'globe/city.dart';
import 'globe/controller.dart';
import 'globe/share.dart';

// What the crop page wants from the system's picker: enough for a zoom.
const _photoEdge = 1024.0;
const _photoQuality = 80;

bool _reduced() => WidgetsBinding
    .instance
    .platformDispatcher
    .accessibilityFeatures
    .disableAnimations;

/// The globe's look development controls and what sits behind them (the
/// review lab) are tools, not part of the game: their own taps leave no
/// record. A release build shows them only with `--dart-define=LOOKDEV=true`.
const _lookDev = !kReleaseMode || bool.fromEnvironment('LOOKDEV');

/// The game-feel lab's door at the root, for its captures. [_lookDev] is a
/// compile-time constant: a normal release build holds no lab code.
Widget _feelDoor(Widget game) => _lookDev ? FeelDoor(child: game) : game;

// The properties of an event that name a city. Each goes out as its id.
const _cityKeys = {'city', 'other_city', 'add_city', 'drop_city'};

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
  ProblemReporter? reporter;
  if (BackendConfig.fromBuild case final config?) {
    final source = await FirebaseSource.start(config);
    // Dev builds and agents only: an account that the build names. On the
    // emulators it signs in at once. On the dev project it is one more
    // way on the sign-in page, while Google sign-in is not turned on.
    Future<void> testAccount() => source.signInWithEmail(
      const String.fromEnvironment('BACKEND_EMAIL'),
      const String.fromEnvironment('BACKEND_PASSWORD'),
    );
    if (Session.testAccountBuild && config.emulatorHost != null) {
      await testAccount();
    }
    late final ProblemReporter problems;
    late final ApiTracker tracker;
    final api = ApiClient(
      base: config.api,
      token: source.token,
      // A failed call is one event, under the reference that the person
      // sees.
      onFailure: (failure) => tracker.apiFailed(failure),
    );
    tracker = ApiTracker(
      api: api,
      token: source.token,
      // What waits for the network lives here across a kill.
      store: File(
        '${Directory.systemTemp.parent.path}'
        '/Library/Application Support/events-waiting.json',
      ),
      // A batch that the server will never take is one more problem.
      onFailed: (error, stack) =>
          problems.report(error, stack, kind: 'track_failed'),
    );
    api.headers = tracker.headers;
    reporter = problems = ProblemReporter(api: api, tracker: tracker);
    // What the phone is, from the native side. Nothing waits for it.
    unawaited(
      DeviceInfo.read().then((device) {
        tracker.device = device;
        problems.device = device;
      }),
    );
    // The one door of the screens leads here. A city goes by its id, as
    // the backend knows it.
    Telemetry.sink = (event, properties) => tracker.track(
      event,
      properties: {
        for (final entry in properties.entries)
          if (entry.value case final String name
              when _cityKeys.contains(entry.key))
            '${entry.key}_id': cityId(name)
          else
            entry.key: entry.value,
      },
    );
    // The app on the screen and off it. What waits goes out, and to the
    // disk, when the app leaves the screen.
    AppLifecycleListener(
      onHide: () => unawaited(tracker.hidden()),
      onShow: () => tracker.shown(reduceMotion: _reduced()),
    );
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
      // The app's own gallery asks the system only when the person taps
      // "Choose a photo".
      library: DevicePhotos(),
      testAccount: Session.testAccountBuild && config.emulatorHost == null
          ? testAccount
          : null,
      photoFile: File(
        '${Directory.systemTemp.parent.path}'
        '/Library/Application Support/profile-photo.jpg',
      ),
    );
    // An invite link: the one that started the app, and each one that
    // comes while it runs. This observer is before the app's own, which
    // would take the link for a page of a navigator.
    final first = PlatformDispatcher.instance.defaultRouteName;
    if (first != Navigator.defaultRouteName) {
      session.openLink(first, cold: true);
    }
    WidgetsBinding.instance.addObserver(_Links(session));
    unawaited(session.begin());
  } else {
    sample = await SampleLeagueRepository.load();
  }
  runApp(
    CupertinoApp(
      debugShowCheckedModeBanner: false,
      // Never the link that started the app: the session has it.
      initialRoute: Navigator.defaultRouteName,
      theme: const CupertinoThemeData(
        brightness: Brightness.dark,
        primaryColor: Ink.accentBright,
      ),
      home: _feelDoor(
        GameScreen(repository: sample, session: session, problems: reporter),
      ),
    ),
  );
}

class _Links with WidgetsBindingObserver {
  _Links(this.session);

  final Session session;

  @override
  Future<bool> didPushRouteInformation(RouteInformation route) async {
    session.openLink('${route.uri}', cold: false);
    return true;
  }
}

/// The live globe with the game above it.
class GameScreen extends StatefulWidget {
  const GameScreen({super.key, this.repository, this.session, this.problems});

  /// Reports what no screen caught. It asks this screen where the person is.
  final ProblemReporter? problems;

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

  // The big moments of the person's own, which the cast plays over the
  // globe. The Metal renderer and the Vulkan renderer play an authored
  // take; no other platform has one.
  final moments = MomentDirector(
    cues:
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android,
  );

  // What the way into a league says happened, as a moment.
  void _moment(String kind, Map<String, Object> about) {
    switch (kind) {
      case 'league_created':
        moments.play(Moment.leagueCreated(about['name']! as String));
      case 'your_turn':
        moments.play(Moment.yourTurn());
      case 'picked':
        // The last pick has its own page, where the mascot cheers and the
        // eight toys line up: no stage in front of it.
        if (about['last']! as bool) return;
        moments.play(
          Moment.pick(about['city']! as String, about['strength']! as String),
        );
      case 'friend_arrived':
        // What the person waits for in the lobby: the friend's character
        // arrives.
        moments.play(
          Moment.friend(about['name']! as String, about['model']! as String),
        );
    }
  }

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
              ..onBench = ((out, back) =>
                  moments.lineup(Moment.lineup(out, back)))
              ..onEvent = (event, properties) =>
                  Telemetry.event(event, properties));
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
      Telemetry.event('client.page.viewed', {'page': page});
    }
    if (mounted && session.drafted) setState(() {});
  }

  String? _viewed;

  // What the first pages of the way in ask of the globe: its place, and
  // a weather on its map.
  late final _stageGlobe = GlobeStage(
    edge: (share) {
      if (!controller.ready) return;
      // The shift counts from the home pose: the globe takes it first.
      if (!_stagePosed) {
        _stagePosed = true;
        unawaited(controller.pose('home'));
      }
      final shift = share == null ? null : Offset(0, share - GlobeStage.home);
      _stageShift = shift;
      controller.center(shift ?? Offset.zero);
    },
    // The globe stages the weather itself, and leaves its real layers.
    weather: (weather) =>
        unawaited(controller.mood(weather?.name).catchError((Object _) {})),
  );
  bool _stagePosed = false;
  Offset? _stageShift;

  Stage? _faced;

  // On the way in the pages cover the globe. At each new page it turns to
  // its home view behind them, so a moment that opens later finds it
  // there, with no flight to see.
  void _faceHome() {
    final stage = widget.session?.stage;
    if (stage == _faced || _game != null || !controller.ready) return;
    _faced = stage;
    unawaited(controller.pose('home'));
    // The home pose forgets the shift that the page gave the globe: say
    // it again in the same turn, so that no frame shows the globe back
    // up.
    if (_stageShift case final shift?) controller.center(shift);
  }

  // A page on the stage that a moment of the cast can take.
  // Only the stage hears the moments: the page under it is not built again
  // when one starts or ends, so neither edge costs a long frame.
  Widget _staged(Widget page) => ListenableBuilder(
    listenable: moments,
    builder: (context, page) => MomentStage(
      lines: moments.now?.lines,
      top: moments.now?.top ?? Cues.centreTop,
      onSkip: moments.skip,
      child: page!,
    ),
    child: page,
  );

  /// Where the person is now, for the stamp on every event: the screen,
  /// the league, the week that shows, and who they are.
  Map<String, Object> _where() {
    final session = widget.session, game = _game;
    final String screen;
    if (session == null) {
      screen = 'sample';
    } else if (game == null) {
      screen = session.stage == Stage.signIn ? 'sign_in' : session.stage.name;
    } else if (session.drafted) {
      screen = 'draft_done';
    } else {
      final page = game.page;
      screen = [
        page == null ? game.tab.name : '${game.tab.name}.${page.name}',
        if (game.city != null) '+city' else if (game.duel != null) '+duel',
      ].join();
    }
    return {
      'screen': screen,
      'league_id': ?session?.leagueId,
      'week': ?game?.shown?.week,
      if (game?.shown != null) 'past': game!.past != null,
      'account': ?session?.account?.provider,
      'looking': session?.looking ?? false,
    };
  }

  final _started = Stopwatch()..start();
  bool _globeSaid = false;

  // One record of how the globe started: ready, or the error that shows.
  void _globeChanged() {
    moments.cast = controller.ready ? controller.cast : null;
    if (_globeSaid) return;
    if (controller.error case final message?) {
      _globeSaid = true;
      Telemetry.event('client.globe.failed', {'message': message});
    } else if (controller.ready) {
      _globeSaid = true;
      Telemetry.event('client.globe.ready', {
        'ms_from_launch': _started.elapsedMilliseconds,
      });
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.session?.tracker case final ApiTracker tracker) {
      // The context first, so the first event of the launch has its
      // screen too.
      tracker
        ..context = _where
        ..shown(cold: true, reduceMotion: _reduced());
    }
    widget.problems?.where = _where;
    widget.session?.onMoment = _moment;
    // The names of the takes that the build has, for a toy's own idle.
    unawaited(
      rootBundle.loadString('assets/cast/motion-catalog.json').then((text) {
        final cues = (jsonDecode(text) as Map<String, dynamic>)['cues'];
        if (cues is Map<String, dynamic>) moments.catalog = cues.keys.toSet();
      }, onError: (Object _) {}),
    );
    widget.session?.addListener(_faceHome);
    // On the way in the globe is the stage's backdrop: it faces home when
    // a moment starts. In the game the camera is the game's own.
    moments.onStage = () {
      // The keyboard is the system's, over everything: it goes away, or
      // it would cover the actors' feet.
      FocusManager.instance.primaryFocus?.unfocus();
      if (_game == null && controller.ready) {
        unawaited(controller.pose('home'));
      }
    };
    controller
      ..addListener(_globeChanged)
      // What the native globe says about itself: its gestures, a GPU
      // reset, a recovery. Passed on as it is.
      ..onTelemetry = (event, properties) {
        // A moment needs a globe that draws: none while it recovers.
        if (event == 'client.globe.gpu_reset') moments.recovering = true;
        if (event == 'client.globe.renderer_recovered') {
          moments.recovering = false;
        }
        Telemetry.event(event, properties);
      };
  }

  @override
  void dispose() {
    _game?.dispose();
    moments.dispose();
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
        moments
          ..width = MediaQuery.sizeOf(context).width
          ..reduced = MediaQuery.disableAnimationsOf(context);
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
                      _staged(
                        OnboardingPage(
                          session: session,
                          cast: controller.ready ? controller.cast : null,
                          globe: _stageGlobe,
                          share: (text) => unawaited(
                            shareResult(text: text).then(
                              (outcome) => Telemetry.event(
                                'client.invite.share_closed',
                                {
                                  'completed': ?outcome?.completed,
                                  'activity': ?outcome?.activity,
                                },
                              ),
                              onError: (Object error) => Telemetry.event(
                                'client.invite.share_failed',
                                {
                                  'code': error is PlatformException
                                      ? error.code
                                      : '${error.runtimeType}',
                                },
                              ),
                            ),
                          ),
                        ),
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
                      live: moments.cues && !moments.reduced,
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
                  stage: _staged,
                  // For a measurement only: the draft board one pick before
                  // its end, and the page after the last pick, with this
                  // league's own cities. Neither can pick or change.
                  replays: {
                    'draft': (context) {
                      final inset = MediaQuery.paddingOf(context);
                      final cities = game.league!.next.keys.toList();
                      return ColoredBox(
                        color: Ink.ground,
                        child: DraftPage(
                          padding: EdgeInsets.only(
                            top: Space.top(inset.top),
                            bottom: inset.bottom,
                          ),
                          mine: cities.take(cities.length - 1).toList(),
                          left: game.free,
                          choosing: null,
                          selected: null,
                          onSelect: (_) {},
                          onPick: () {},
                          onDone: () {},
                        ),
                      );
                    },
                    'celebrate': (context) => DraftDonePage(
                      cities: game.league!.next.keys.toList(),
                      deadline: deadlineLabel(game.league!.deadline),
                      cast: controller.ready ? controller.cast : null,
                      live: moments.cues && !moments.reduced,
                      onChoose: () {},
                    ),
                  },
                  // For a measurement only: three pick moments over the game,
                  // a small one, a great one, and one that a touch would
                  // end. Nothing is picked.
                  routes: {
                    'moment': () async {
                      final city = game.league!.next.keys.first;
                      for (final strength in const ['small', 'great']) {
                        await pause(Measure.before);
                        moments.play(Moment.pick(city, strength));
                        await pause(Measure.pick);
                      }
                      await pause(Measure.before);
                    },
                  },
                  exits: [
                    if (session != null && session.looking)
                      ('Start or join a league', session.leave),
                    if (session?.account?.anonymous == false)
                      ('Sign out', session!.signOut),
                  ],
                  lookDevelopment: _lookDev
                      ? (context) => ListenableBuilder(
                          listenable: controller,
                          builder: (context, _) => FeelDoor(
                            button: true,
                            cast: controller.ready ? controller.cast : null,
                            child: GlobeChrome(globe: controller),
                          ),
                        )
                      : null,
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
