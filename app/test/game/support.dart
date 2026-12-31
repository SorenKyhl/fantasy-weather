import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fantasy_weather/game/backend/source.dart';
import 'package:fantasy_weather/game/design/design.dart';
import 'package:fantasy_weather/game/globe_link.dart';
import 'package:fantasy_weather/game/model.dart';
import 'package:fantasy_weather/game/repository.dart';
import 'package:fantasy_weather/globe/share.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The bundled league, read from disk so tests need no asset bundle.
SampleLeagueRepository sampleRepository({String state = 'sunday'}) =>
    SampleLeagueRepository(
      _json(File('assets/ui/sample-league.json')),
      state: state,
    );

/// [you] makes another team the manager's own.
League sampleLeague({String state = 'sunday', String? you}) {
  final json = _json(File('assets/ui/sample-league.json'));
  if (you != null) (json['league'] as Map<String, dynamic>)['you'] = you;
  return League.fromJson(json, state: state);
}

Map<String, dynamic> _json(File file) =>
    const JsonCodec().decode(file.readAsStringSync()) as Map<String, dynamic>;

Map<String, dynamic> barSample() => _json(File('assets/draft/city-bars.json'));

Future<void> loadFonts() async {
  // A pulse never ends, and a test waits for the screen to be still.
  Motion.loops = false;
  for (final family in ['Inter', 'Nunito']) {
    final loader = FontLoader(family)
      ..addFont(rootBundle.load('assets/fonts/$family.ttf'));
    await loader.load();
  }
}

/// A 390 × 844 phone at 2×, with the boards' status bar and home indicator.
void usePhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(780, 1688);
  tester.view.devicePixelRatio = 2;
  tester.view.padding = const FakeViewPadding(top: 94, bottom: 68);
  addTearDown(tester.view.reset);
}

Widget inApp(Widget child) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(size: Size(390, 844)),
    child: Center(child: child),
  ),
);

/// Stands in for the native globe and records what the screens ask of it.
class FakeGlobe extends ChangeNotifier implements GlobeLink {
  final calls = <String>[];

  @override
  bool ready = true;

  @override
  String? error;

  @override
  String? selected;

  @override
  Metric metric = Metric.rain;

  @override
  Map<String, Offset>? anchors;

  /// What a finger on a bar does: the globe selects the city and says so.
  void tap(String? city) {
    selected = city;
    notifyListeners();
  }

  @override
  void setMetric(Metric next) {
    if (next == metric) return;
    metric = next;
    calls.add('metric ${next.name}');
    notifyListeners();
  }

  @override
  Metric? filter;

  @override
  void setFilter(Metric? next) {
    if (next == filter) return;
    filter = next;
    if (next != null) metric = next;
    calls.add('filter ${next?.name ?? 'all'}');
    notifyListeners();
  }

  @override
  void setLeague(League league, {required bool animate}) => calls.add(
    'league week ${league.week} day ${league.day}'
    '${animate ? '' : ' at once'}',
  );

  @override
  void focusPair(
    RosterCity mine,
    RosterCity theirs, {
    required double top,
    required double bottom,
  }) => calls.add(
    'pair ${mine.name} ${theirs.name} '
    'top ${top.round()} bottom ${bottom.round()}',
  );

  @override
  void clearPair() => calls.add('clear pair');

  /// Each edge the shell reported: true when a sheet starts to move.
  final sheetEdges = <bool>[];

  @override
  void sheetActive(bool active) => sheetEdges.add(active);

  @override
  int pairExits = 0;

  /// What a pinch out of a pair does on the globe.
  void pinchOut() {
    pairExits++;
    notifyListeners();
  }

  @override
  bool systemMenus = false;

  /// What the share sheet got: the text, and the size of the picture.
  final shared = <(String, int)>[];

  @override
  Future<ShareOutcome?> share(String text, {Uint8List? png, Rect? from}) async {
    shared.add((text, png?.length ?? 0));
    return (completed: true, activity: 'messages');
  }

  @override
  void focus(String city) {
    calls.add('focus $city');
    selected = city;
    notifyListeners();
  }

  @override
  void release() {
    calls.add('release');
    selected = null;
    notifyListeners();
  }

  @override
  void shift(Offset fraction) =>
      calls.add('shift ${fraction.dy.toStringAsFixed(2)}');

  @override
  Future<Map<String, dynamic>?> measure() async => null;
}

/// What the phone's motor is asked for from now on, in order: the last
/// word of each request ("selectionClick", "lightImpact").
List<String?> hearHaptics(WidgetTester tester) {
  final felt = <String?>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'HapticFeedback.vibrate') {
      felt.add((call.arguments as String?)?.split('.').last);
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return felt;
}

Map<String, dynamic> backendFixture() =>
    _json(File('test/game/fixtures/fisher-hall.json'));

/// The backend's documents from the fixture, as plain maps, with no
/// Firebase. A test changes [docs] and calls [changed].
class FakeSource implements BackendSource {
  FakeSource() {
    final all = backendFixture();
    docs['leagues/fisher-hall'] = all['league'] as Map<String, dynamic>;
    docs['app_config/mobile'] = all['config'] as Map<String, dynamic>;
    docs['leagues/fisher-hall/standings/current'] =
        all['standings'] as Map<String, dynamic>;
    void put(String path, Object? list) {
      for (final item in list! as List<dynamic>) {
        docs['$path/${(item as Map<String, dynamic>)['id']}'] = item;
      }
    }

    put('leagues/fisher-hall/teams', all['teams']);
    put('cities', (all['cities'] as Map<String, dynamic>).values.toList());
    for (final week in (all['weeks'] as Map<String, dynamic>).values) {
      final n = (week as Map<String, dynamic>)['id'];
      docs['leagues/fisher-hall/weeks/$n'] = week;
      put('leagues/fisher-hall/weeks/$n/matchups', week['matchups']);
      put('leagues/fisher-hall/weeks/$n/lineups', week['lineups']);
    }
    for (final reading in all['readings'] as List<dynamic>) {
      final r = reading as Map<String, dynamic>;
      docs['cities/${r['city_id']}/readings/${r['date']}'] = r;
    }
  }

  final docs = <String, Map<String, dynamic>>{};
  final _changes = StreamController<void>.broadcast();
  Account? who = const Account(uid: 'seed-soren', anonymous: false);

  void changed() => _changes.add(null);

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    await for (final _ in _changes.stream) {
      yield read();
    }
  }

  List<Doc> _in(String path) => [
    for (final entry in docs.entries)
      if (entry.key.startsWith('$path/') &&
          !entry.key.substring(path.length + 1).contains('/'))
        (id: entry.key.substring(path.length + 1), data: entry.value),
  ];

  @override
  Stream<Account?> account() => _watch(() => who);

  /// No connection: what needs the network throws.
  bool offline = false;

  /// The backend no longer has the account that the phone kept.
  bool gone = false;

  @override
  Future<String?> token({bool fresh = false}) async {
    if (gone) throw const AccountGone();
    if (offline && fresh) throw const Offline();
    return who == null ? null : 'token-of-${who!.uid}${fresh ? '-fresh' : ''}';
  }

  @override
  Future<void> signInAnonymously() async {
    if (offline) throw Exception('offline');
    who = const Account(uid: 'anonymous-1', anonymous: true);
    changed();
  }

  bool googleFails = false;

  /// The person closes Google's sheet.
  bool googleCancels = false;

  @override
  Future<bool> signInWithGoogle() async {
    if (googleFails) throw Exception('No client id');
    if (googleCancels) return false;
    who = const Account(uid: 'anonymous-1', anonymous: false, name: 'Sam');
    changed();
    return true;
  }

  @override
  Future<void> signInWithEmail(String email, String password) async {
    who = Account(uid: 'seed-${email.split('@').first}', anonymous: false);
    changed();
  }

  @override
  Future<void> signOut() async {
    // A new account after it is not gone.
    gone = false;
    who = null;
    changed();
  }

  @override
  Stream<Map<String, dynamic>?> document(String path) =>
      _watch(() => docs[path]);

  @override
  Stream<List<Doc>> collection(String path) => _watch(() => _in(path));

  @override
  Future<Map<String, dynamic>?> getDocument(String path) async {
    if (offline) throw Exception('offline');
    return docs[path];
  }

  @override
  Future<List<Doc>> getCollection(String path) async => _in(path);

  @override
  Stream<List<Map<String, dynamic>>> readings(
    String city,
    String first,
    String last,
  ) => _watch(
    () => [
      for (final doc in _in('cities/$city/readings'))
        if (doc.id.compareTo(first) >= 0 && doc.id.compareTo(last) <= 0)
          doc.data,
    ],
  );
}
