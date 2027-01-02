import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../globe/cast.dart';
import '../model.dart';
import '../photos.dart';
import '../repository.dart';
import 'api.dart';
import 'backend_repository.dart';
import 'league_mapper.dart';
import 'source.dart';
import 'tracker.dart';

/// The sample league on the backend, which anyone may read.
const sampleLeagueId = 'fisher-hall';

/// Where the person is on the way into a league.
enum Stage {
  loading,

  /// The first start found no connection: one line and Try again.
  stalled,

  /// Start a league, enter a code, or look around.
  welcome,

  /// How weather makes points.
  rules,
  signIn,

  /// The person's name and their team's name.
  you,

  /// Name a league and choose its size.
  start,

  /// Enter an invite code.
  join,

  /// The league waits for its teams.
  lobby,

  /// The teams pick their cities in turn.
  draft,

  /// A league with a season: the three tabs.
  playing,
}

enum Goal { start, join }

/// The way from the first launch into a league: sign-in, name, create or
/// join, the wait for the other teams, the draft, and then the game. It
/// reads the backend through [source] and changes it through [api] only.
class Session extends ChangeNotifier {
  Session({
    required this.source,
    required this.api,
    this.seen,
    this.pickPhoto,
    this.library,
    this.photoFile,
    this.testAccount,
    this.onProblem,
    Tracker? tracker,
  }) : tracker = tracker ?? DebugTracker();

  final BackendSource source;
  final ApiClient api;
  final SeenResults? seen;
  final Tracker tracker;

  Stage stage = Stage.loading;
  Goal? intent;
  Account? account;

  /// The league that is open, and my team in it.
  String? leagueId, teamId;

  /// True while the sample league is open for a look around.
  bool looking = false;
  Map<String, dynamic>? league;
  List<Doc> teams = const [];
  Map<String, Map<String, dynamic>> cities = const {};
  LeagueRepository? repository;

  /// What the person typed, kept between the steps.
  String displayName = '', teamName = '';

  /// The character that stands for the person. It stays on this phone: the
  /// backend has no field for a picture yet.
  CastModel character = CastModel.snowmanAvatar;

  void choose(CastModel next) {
    tracker.track(
      'client.character.chosen',
      properties: {
        'character': next.name.replaceAll('Avatar', ''),
        'replaced_photo': photo != null,
      },
    );
    character = next;
    // A character takes the place of a photo.
    var had = false;
    try {
      had = photoFile?.existsSync() ?? false;
      if (had) photoFile!.deleteSync();
    } on FileSystemException {
      // The photo stays on the phone and is not shown.
    }
    notifyListeners();
    if (account?.anonymous != false) return;
    // One after the other: the backend gets both.
    final word = next.name.replaceAll('Avatar', '');
    _sends = _sends.then((_) async {
      try {
        await api.put('/me/character', {'character': word});
        if (had) await api.delete('/me/photo');
      } on ApiFailure catch (error) {
        failure = error;
        notifyListeners();
      }
    });
  }

  // The character and photo changes on their way to the backend, in order.
  Future<void> _sends = Future.value();

  /// Reports a problem that the app found, and gives its reference.
  final String? Function(Object error, StackTrace stack)? onProblem;

  /// True only in a build that names a test account (`BACKEND_EMAIL`). A
  /// constant of the build: the compiler leaves that way on the sign-in
  /// page out of every other build, which offers Google only.
  static const testAccountBuild = String.fromEnvironment('BACKEND_EMAIL') != '';

  /// Dev builds only: signs in with the build's test account, where Google
  /// sign-in is not turned on yet. Null in every other build.
  final Future<void> Function()? testAccount;

  Future<void> useTestAccount() => _run(() async {
    await tracker.flush();
    await testAccount!();
    account = await source.account().first;
    tracker.identify(account!.uid);
    final mine = await _myLeague();
    if (mine != null) return _open(mine.$1, mine.$2);
    stage = Stage.you;
  });

  /// The pictures of the league's managers, by team id. Empty in a look
  /// around: the rules give no profile to an account with no name.
  final photos = <String, Uint8List>{};

  /// A moment of the person's own, for the screen to play: `league_created`,
  /// `your_turn`, `picked`, `friend_arrived`. Each with
  /// what the screen needs to show it.
  void Function(String kind, Map<String, Object> about)? onMoment;

  /// The characters of the league's managers, by team id.
  final characters = <String, CastModel>{};

  // The teams that took a seat while the person waits, and have had no
  // moment yet.
  final _arrived = <String>{};

  // A friend took a seat: their character arrives, when it is known. Only
  // while the lobby is in front and nothing else is going on.
  void _welcome() {
    for (final id in _arrived.toList()) {
      _arrived.remove(id);
      final team = teams.where((team) => team.id == id).firstOrNull;
      if (team == null || stage != Stage.lobby || busy) continue;
      onMoment?.call('friend_arrived', {
        'name': team.data['name'] as String? ?? '',
        'model': (characters[id] ?? CastModel.snowmanAvatar).name,
      });
    }
  }

  Future<void> _readPhotos() async {
    if (account == null || account!.anonymous) return _welcome();
    for (final team in teams) {
      final uid = team.data['owner_uid'];
      if (uid is! String) continue;
      try {
        final profile = await source.getDocument('profiles/$uid');
        final photo = profile?['photo'];
        if (photo is Uint8List) {
          photos[team.id] = photo;
        } else {
          photos.remove(team.id);
        }
        final word = profile?['character'];
        final model = CastModel.values
            .where((model) => model.name == '${word}Avatar')
            .firstOrNull;
        if (model != null) {
          characters[team.id] = model;
          // My own character, on a phone that did not choose it.
          if (team.id == teamId) character = model;
        } else {
          characters.remove(team.id);
        }
      } on Exception {
        // No picture for this team: its two letters show.
      }
    }
    _welcome();
    notifyListeners();
  }

  /// Opens the phone's photo library and gives the path of a small copy of
  /// the chosen photo, or null when the person closed it.
  final Future<String?> Function()? pickPhoto;

  /// Where the person's photo is kept. On this phone only: the backend has
  /// no place for a picture yet.
  final File? photoFile;

  /// The person's photo, or null.
  File? get photo => photoFile?.existsSync() ?? false ? photoFile : null;

  /// The person's photo library, for the app's own gallery. Null where
  /// the phone has none for the app: the system's picker is the way then.
  final PhotoLibrary? library;

  /// Opens the system's own picker, which asks for no permission, and
  /// gives the bytes of the chosen photo. Null when the person closed it
  /// or the photo cannot be read: the character stays.
  Future<Uint8List?> pickSystemPhoto() async {
    tracker.track(
      'client.photo.picker_opened',
      properties: {'source': 'system'},
    );
    final String? picked;
    try {
      picked = await pickPhoto?.call();
    } on Exception catch (error, stack) {
      tracker.track(
        'client.photo.failed',
        properties: {'reason': 'picker', 'ref': ?onProblem?.call(error, stack)},
      );
      return null;
    }
    if (picked == null) {
      tracker.track('client.photo.cancelled', properties: {'stage': 'system'});
      return null;
    }
    try {
      return File(picked).readAsBytesSync();
    } on FileSystemException {
      tracker.track('client.photo.failed', properties: {'reason': 'file'});
      return null;
    }
  }

  /// The person's new photo, as the small JPEG that the backend takes.
  /// It shows at once from this phone, and goes to the backend for the
  /// other players. A refusal shows its sentence, and the photo stays on
  /// this phone.
  Future<void> setPhoto(Uint8List jpeg, {required String source}) async {
    final keep = photoFile;
    if (keep == null) return;
    try {
      keep.parent.createSync(recursive: true);
      keep.writeAsBytesSync(jpeg, flush: true);
    } on FileSystemException {
      tracker.track('client.photo.failed', properties: {'reason': 'file'});
      return;
    }
    tracker.track(
      'client.photo.chosen',
      properties: {'bytes': jpeg.length, 'source': source},
    );
    notifyListeners();
    if (account?.anonymous == false) {
      await _run(
        () => api.put('/me/photo', {'image_base64': base64Encode(jpeg)}),
      );
    }
  }

  /// An invite code: its length, and every character it can have (the
  /// server's own: no 0, 1, I, L or O).
  static const codeLength = 6;
  static const codeAlphabet = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';

  /// The code in what a person typed, pasted or opened: the code of an
  /// invite link, a short text that is a code alone (any case, spaces and
  /// hyphens), or the word after "code" in a message.
  static String codeIn(String text) {
    String kept(String from) => from
        .toUpperCase()
        .split('')
        .where(codeAlphabet.contains)
        .take(codeLength)
        .join();
    // Both forms of the link: https://host/j/CODE and scheme://j/CODE.
    final link = RegExp(r'/j/([A-Za-z0-9]+)').firstMatch(text)?[1];
    if (link != null) return kept(link);
    final alone = text.replaceAll(RegExp(r'[\s-]'), '');
    if (alone.length <= codeLength + 2) return kept(alone);
    // A message: only what follows the word "code", as in the app's own
    // invite text. Any six letters of a sentence are not a code.
    final said = RegExp(
      '\\bcode\\W{0,3}([$codeAlphabet]{$codeLength})(?![A-Z0-9])',
    ).firstMatch(text.toUpperCase().replaceAll('CODE', 'code'));
    return said?[1] ?? '';
  }

  /// The code of the invite link that opened the app. The join page
  /// starts with it.
  String invited = '';

  /// An invite link opened the app, or came while it runs ([cold] false).
  /// The person goes to the join flow with the code filled: through
  /// sign-in first when that is not done, and the code waits. A person
  /// who is in a league stays there: one league for each person.
  void openLink(String link, {required bool cold}) {
    if (!RegExp(r'(^|/)j/').hasMatch(link)) return;
    final code = codeIn(link.replaceFirst(RegExp(r'^[a-z]+://j/'), '/j/'));
    // Before the backend's first answer nobody knows who the person is or
    // whether they have a league: the link waits, and the start goes on
    // from it (see [_begin]).
    if (stage == Stage.loading || stage == Stage.stalled) {
      _waiting = (code: code, cold: cold);
      return;
    }
    _take(code, cold: cold, inLeague: leagueId != null && !looking);
    notifyListeners();
  }

  // The link that came before the start was done.
  ({String code, bool cold})? _waiting;

  void _take(String code, {required bool cold, required bool inLeague}) {
    tracker.track(
      'client.invite.link_opened',
      properties: {
        'cold': cold,
        'signed_in': account?.anonymous == false,
        'valid': code.length == codeLength,
        'in_league': inLeague,
      },
    );
    if (inLeague) return;
    invited = code;
    intent = Goal.join;
    if (looking) {
      looking = false;
      _close();
      leagueId = teamId = null;
    }
    _toJoin();
  }

  void _toJoin() {
    failure = null;
    stage = account == null || account!.anonymous
        ? Stage.signIn
        : displayName.isEmpty || teamName.isEmpty
        ? Stage.you
        : Stage.join;
  }

  /// Where an invite link goes. Its page opens the app in the join flow,
  /// or says where to get the app.
  static const inviteHost = String.fromEnvironment(
    'INVITE_HOST',
    defaultValue: 'fantasy-snowfall-dev.web.app',
  );

  // Where the server says invite links start (`app_config/mobile`): a
  // later domain is the server's change, not a new build.
  String? _inviteBase;

  /// The link that opens this league's join flow.
  String get inviteLink =>
      '${_inviteBase ?? 'https://$inviteHost/j/'}$inviteCode';

  /// What a person sends to a friend: the link, and the code to type.
  String get inviteText =>
      'Join my Fantasy Snowfall league “${league?['name'] ?? ''}”: $inviteLink\n'
      'Invite code: $inviteCode';

  /// The sizes a league can have.
  static const sizes = [2, 4, 6, 8];

  /// Why the last action failed, in the server's own words.
  ApiFailure? failure;
  bool busy = false;

  final _subs = <StreamSubscription<Object?>>[];
  final _leagueSubs = <StreamSubscription<Object?>>[];

  /// Signs in with no name when nobody is signed in, then opens the
  /// person's league, or the welcome when they have none.
  int _retries = 0;

  Future<void> begin() async {
    // "Try again" on the page with no connection.
    if (stage == Stage.stalled) {
      tracker.track(
        'client.start.retried',
        properties: {'attempt': ++_retries},
      );
    }
    stage = Stage.loading;
    notifyListeners();
    try {
      await _begin();
    } on Exception {
      // No connection at the start. Nothing is lost: the person stays
      // signed in, and Try again starts here again.
      stage = Stage.stalled;
      notifyListeners();
    }
  }

  Future<void> _begin() async {
    for (final sub in _subs) {
      unawaited(sub.cancel());
    }
    _subs.clear();
    account = await source.account().first;
    // An account that the phone kept and the backend no longer has. A
    // lost connection says nothing about the account: it stays.
    if (account != null) {
      try {
        await source.token(fresh: true);
      } on AccountGone {
        tracker.reset();
        await source.signOut();
        account = null;
      } on Exception {
        // Not known now: no connection, or an error that says too little.
        // The first call to the API settles it with the server's word.
      }
    }
    final isNew = account == null;
    if (account == null) {
      await source.signInAnonymously();
      account = await source.account().first;
    }
    tracker
      ..identify(account!.uid)
      ..track(
        'client.auth.signed_in',
        properties: {
          'provider': account!.anonymous ? 'anonymous' : 'account',
          'is_new': isNew,
        },
      );
    _subs.add(
      source.account().listen((next) {
        account = next;
        notifyListeners();
      }),
    );
    displayName = account?.name ?? '';
    unawaited(
      source.getDocument('app_config/mobile').then((config) {
        final base = config?['invite_url_base'];
        if (base is String && base.startsWith('https://')) _inviteBase = base;
      }, onError: (Object _) {}),
    );
    final mine = await _myLeague();
    // An invite link that came before this moment: now its record can say
    // who the person is and whether they have a league.
    final link = _waiting;
    _waiting = null;
    if (mine != null) {
      if (link != null) _take(link.code, cold: link.cold, inLeague: true);
      _open(mine.$1, mine.$2);
    } else {
      stage = Stage.welcome;
      if (link != null) _take(link.code, cold: link.cold, inLeague: false);
      notifyListeners();
    }
  }

  Future<(String, String)?> _myLeague() async {
    final uid = account?.uid;
    if (uid == null) return null;
    final user = await source.getDocument('users/$uid');
    displayName = user?['display_name'] as String? ?? displayName;
    // The league that the person joined last. An entry from before the
    // backend kept the time counts as the oldest.
    MapEntry<String, dynamic>? newest;
    DateTime? at;
    for (final entry
        in (user?['leagues'] as Map<String, dynamic>?)?.entries ??
            const <MapEntry<String, dynamic>>[]) {
      final joined = (entry.value as Map<String, dynamic>?)?['joined_at'];
      final when = joined is DateTime ? joined : DateTime.utc(0);
      if (at == null || when.isAfter(at)) {
        newest = entry;
        at = when;
      }
    }
    final team = (newest?.value as Map<String, dynamic>?)?['team_id'];
    return newest == null || team is! String ? null : (newest.key, team);
  }

  Stage? _viewed;

  /// One `client.page.viewed` for each stage on the way in. The tabs of
  /// the game are viewed by the shell's own listener (see main.dart).
  @override
  void notifyListeners() {
    if (stage != _viewed && stage != Stage.loading && stage != Stage.playing) {
      tracker.track(
        'client.page.viewed',
        leagueId: leagueId,
        properties: {'page': stage.name},
      );
    }
    _viewed = stage;
    super.notifyListeners();
  }

  void _open(String id, String team) {
    _close();
    leagueId = id;
    teamId = team;
    _leagueSubs
      ..add(
        source.document('leagues/$id').listen((doc) {
          // The league is gone (its last person left it): back to the
          // start, with no word of a fault.
          if (doc == null && league != null) {
            tracker.track(
              'client.league.lost',
              leagueId: id,
              properties: {'reason': 'deleted'},
            );
            _close();
            leagueId = teamId = null;
            unawaited(begin());
            return;
          }
          league = doc;
          _place();
          // The turn came to the person: one time for each turn.
          final mine = stage == Stage.draft && myTurn;
          if (mine && !_myTurn) {
            onMoment?.call('your_turn', {'pick': myPicks.length + 1});
          }
          _myTurn = mine;
        }, onError: _lost),
      )
      ..add(
        source.collection('leagues/$id/teams').listen((docs) {
          final before = {for (final team in teams) team.id};
          teams = [...docs]
            ..sort(
              (a, b) => (a.data['seat'] as int? ?? 0).compareTo(
                b.data['seat'] as int? ?? 0,
              ),
            );
          // A seat filled while the person waits in the lobby.
          if (stage == Stage.lobby && before.isNotEmpty) {
            for (final team in teams) {
              if (!before.contains(team.id) && team.id != teamId) {
                _arrived.add(team.id);
              }
            }
          }
          notifyListeners();
          unawaited(_readPhotos());
        }, onError: _lost),
      );
    // My part in the league: the owner starts the draft, and the part can
    // pass to me when the owner leaves. Not read in a look around.
    final uid = account?.uid;
    if (!looking && uid != null) {
      _leagueSubs.add(
        source.document('leagues/$id/members/$uid').listen((member) {
          _role = member?['role'] as String?;
          notifyListeners();
        }, onError: (Object _) {}),
      );
    }
    if (cities.isEmpty) {
      unawaited(
        source.getCollection('cities').then((docs) {
          cities = {for (final city in docs) city.id: city.data};
          notifyListeners();
        }),
      );
    }
  }

  // The league can no longer be read: the person is not in it any more,
  // or the backend refused. Back to the start, which finds what is true.
  bool _leaving = false;

  void _lost(Object error) {
    if (_leaving) return;
    tracker.track(
      'client.league.lost',
      leagueId: leagueId,
      properties: {
        'reason': 'unreadable',
        'ref': ?onProblem?.call(error, StackTrace.current),
      },
    );
    _close();
    leagueId = teamId = null;
    looking = false;
    unawaited(begin());
  }

  void _close() {
    for (final sub in _leagueSubs) {
      unawaited(sub.cancel());
    }
    _leagueSubs.clear();
    repository?.dispose();
    repository = null;
    _role = null;
    league = null;
    teams = const [];
  }

  /// True from the moment the draft ends on this phone until the person
  /// goes on from the celebration. One time: not after a new start.
  bool drafted = false;

  void celebrated() {
    tracker.track('client.draft.celebrated', leagueId: leagueId);
    drafted = false;
    notifyListeners();
  }

  /// The league's own status decides the screen.
  void _place() {
    final status = league?['status'];
    if (status == null) return;
    if (stage == Stage.draft && status == 'active') {
      drafted = true;
      // The page after the draft is no stage of its own: it gets its view
      // here.
      tracker.track(
        'client.page.viewed',
        leagueId: leagueId,
        properties: {'page': 'draft_done', 'caused_by': 'remote'},
      );
    }
    stage = switch (status) {
      'forming' => Stage.lobby,
      'drafting' => Stage.draft,
      _ => Stage.playing,
    };
    if (stage == Stage.playing) {
      repository ??= BackendLeagueRepository(
        source: source,
        api: api,
        leagueId: leagueId!,
        myTeam: teamId!,
        seen: seen,
        tracker: tracker,
        sample: looking,
        uid: account?.uid,
      );
    }
    notifyListeners();
  }

  // ---- The steps -----------------------------------------------------------

  /// The sample league, with no sign-in: as its first team.
  void lookAround() {
    tracker.track(
      'client.sample.opened',
      properties: {'from': stage == Stage.signIn ? 'sign_in' : 'welcome'},
    );
    looking = true;
    _open(sampleLeagueId, 'team-1');
  }

  /// Back from the sample league to the welcome.
  void leave() {
    tracker.track('client.sample.left');
    looking = false;
    _close();
    leagueId = teamId = null;
    stage = Stage.welcome;
    notifyListeners();
  }

  /// Signs out. The app is then as on its first launch: no name, no
  /// league, the welcome.
  Future<void> signOut() async {
    looking = false;
    _close();
    leagueId = teamId = null;
    displayName = teamName = '';
    stage = Stage.loading;
    notifyListeners();
    // What this person did goes out as this person, before they go.
    tracker.track('client.auth.signed_out');
    await tracker.flush();
    tracker.reset();
    await source.signOut();
    await source.signInAnonymously();
    account = await source.account().first;
    // The account with no name that takes the place of the one that left.
    tracker
      ..identify(account!.uid)
      ..track(
        'client.auth.signed_in',
        properties: {
          'provider': 'anonymous',
          'is_new': true,
          'after': 'sign_out',
        },
      );
    stage = Stage.welcome;
    notifyListeners();
  }

  void want(Goal next) {
    intent = next;
    failure = null;
    stage = Stage.rules;
    notifyListeners();
  }

  /// One step on from the rules: sign in first, unless that is done.
  void next() {
    stage = account == null || account!.anonymous ? Stage.signIn : Stage.you;
    notifyListeners();
  }

  /// The person changes what was refused: its sentence goes.
  void forget() {
    if (failure == null) return;
    failure = null;
    notifyListeners();
  }

  /// One step back.
  void back() {
    failure = null;
    stage = switch (stage) {
      Stage.rules => Stage.welcome,
      Stage.stalled => Stage.stalled,
      Stage.signIn => Stage.rules,
      Stage.you => Stage.rules,
      Stage.start || Stage.join => Stage.you,
      _ => stage,
    };
    notifyListeners();
  }

  Future<void> _run(
    Future<void> Function() action, {
    Future<void> Function(ApiFailure failure)? also,
  }) async {
    if (busy) return;
    busy = true;
    failure = null;
    notifyListeners();
    try {
      await action();
    } on ApiFailure catch (error) {
      failure = error;
      await also?.call(error);
      // A sign-in that is gone: the app starts again, at the welcome.
      if (error.signedOut) {
        busy = false;
        await signOut();
      }
    } on Exception catch (error, stack) {
      // Not the API: the sign-in sheet, the photo, the phone. The person
      // gets a line with a reference, and the report has the cause.
      tracker.track(
        'client.action.failed',
        properties: {'page': stage.name, 'kind': '${error.runtimeType}'},
      );
      failure = ApiFailure(
        code: 'client/failed',
        userMessage: 'That didn’t work. Try again.',
        ref: onProblem?.call(error, stack) ?? clientRef(),
        status: 0,
        route: '',
      );
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> google() => _run(() async {
    tracker.track('client.auth.google_started');
    await tracker.flush();
    if (!await source.signInWithGoogle()) {
      tracker.track('client.auth.google_cancelled');
      return;
    }
    account = await source.account().first;
    tracker
      ..identify(account!.uid)
      ..track('client.auth.google_linked');
    if (displayName.isEmpty) displayName = account?.name ?? '';
    // A person who has a league already goes straight to it.
    final mine = await _myLeague();
    if (mine != null) return _open(mine.$1, mine.$2);
    stage = Stage.you;
  });

  /// A pick among the best tenth of the cities left is great, and among
  /// the best half good.
  static const great = 0.1, good = 0.5;

  /// How many cities each team picks.
  static const picksEach = 8;

  /// The longest name that a table row shows in full.
  static const nameLimit = 20;

  /// Why a name cannot be used, or null.
  static String? nameProblem(String name) {
    final clean = name.trim();
    if (clean.isEmpty) return 'Enter a name.';
    if (clean.length > nameLimit) return 'Use $nameLimit characters or fewer.';
    return null;
  }

  /// How long the server's team name may take. Past it the app's own
  /// list answers.
  static const _suggestSeconds = 3;
  static const suggestFor = Duration(seconds: _suggestSeconds);

  /// A team name from the server, a pun on [name], that is none of [not].
  /// Null when the server gave none in time: the caller has its own list.
  /// Never an error for the person.
  Future<String?> suggestTeam(String name, List<String> not) async {
    if (account?.anonymous != false) return null;
    try {
      final answer = await api
          .post('/team-names/suggest', {
            if (name.trim().isNotEmpty) 'name': name.trim(),
            if (not.isNotEmpty) 'not_these': not.take(20).toList(),
          })
          .timeout(suggestFor);
      final found = answer['team_name'];
      return found is String && nameProblem(found) == null ? found : null;
    } on Exception {
      return null;
    }
  }

  Future<void> saveYou(String name, String team) => _run(() async {
    displayName = name.trim();
    teamName = team.trim();
    await api.put('/me', {'display_name': displayName});
    tracker.track('client.user.renamed');
    stage = intent == Goal.join ? Stage.join : Stage.start;
  });

  Future<void> create(String name, int size) => _run(() async {
    final made = await api.post('/leagues', {
      'name': name.trim(),
      'team_name': teamName,
      'size': size,
    });
    tracker.track(
      'client.league.created',
      leagueId: made['league_id'] as String,
      properties: {'size': size},
    );
    _open(made['league_id'] as String, made['team_id'] as String);
    onMoment?.call('league_created', {'name': name.trim()});
  });

  Future<void> join(String code) => _run(
    () async {
      final joined = await api.post('/leagues/join', {
        // The server takes any letter case, spaces and hyphens.
        'invite_code': code.trim(),
        'team_name': teamName,
      });
      tracker.track(
        'client.league.joined',
        leagueId: joined['league_id'] as String,
      );
      _open(joined['league_id'] as String, joined['team_id'] as String);
    },
    also: (failure) async {
      // In this league already: open it.
      if (failure.code != 'league/already_member') return;
      final mine = await _myLeague();
      if (mine != null) {
        this.failure = null;
        _open(mine.$1, mine.$2);
      }
    },
  );

  Future<void> startDraft() => _run(() async {
    await api.post('/leagues/$leagueId/draft/start');
    tracker.track('client.draft.started', leagueId: leagueId);
  });

  bool _myTurn = false;

  Future<void> pick(String cityId) => _run(() async {
    // How strong the pick is: its place among the cities that were left,
    // by what each usually scores.
    final left = freeCities;
    final place = left.indexWhere((city) => city.name == cityName(cityId));
    final made = await api.post('/leagues/$leagueId/draft/picks', {
      'city_id': cityId,
    });
    onMoment?.call('picked', {
      'city': cityName(cityId),
      'strength': place < 0 || left.isEmpty
          ? 'small'
          : place < left.length * Session.great
          ? 'great'
          : place < left.length * Session.good
          ? 'good'
          : 'small',
      'last': myPicks.length >= Session.picksEach - 1,
    });
    tracker.track(
      'client.draft.picked',
      leagueId: leagueId,
      properties: {
        'city_id': cityId,
        'pick_number': ?(made['pick_number'] as int?),
      },
    );
  });

  // ---- What the lobby and the draft show -----------------------------------

  int get size => league?['size'] as int? ?? 0;
  String get inviteCode => league?['invite_code'] as String? ?? '';
  String? _role;

  /// True for the person who starts the draft. The backend says who: the
  /// founder, or the first joiner when the founder left.
  bool get owner {
    final role = _role;
    if (role != null) return role == 'owner';
    final founder = league?['created_by_uid'];
    return founder != null && founder == account?.uid;
  }

  /// True when to leave is to delete: nobody else is in the league.
  bool get leavingDeletes => teams.length <= 1;

  /// Leaves the league while it waits for its teams. The seat is free
  /// again. The league of the last person goes with them.
  Future<void> leaveLeague() => _run(() async {
    final deleted = leavingDeletes;
    final left = leagueId;
    // The league's listeners lose their right to read at once: that is
    // the leave, not a lost league.
    _leaving = true;
    var gone = false;
    try {
      await api.delete('/leagues/$leagueId/membership');
    } on ApiFailure catch (failure) {
      // The league is not there any more: the leave is done already (the
      // server can answer this after its own second try). No error line.
      if (failure.code != 'league/not_found') rethrow;
      gone = true;
    } finally {
      _leaving = false;
    }
    tracker.track(
      'client.league.left',
      leagueId: left,
      properties: {
        'league_deleted': deleted || gone,
        if (gone) 'already_gone': true,
      },
    );
    _close();
    leagueId = teamId = null;
    final other = await _myLeague();
    // Never back into the league that was left, whatever a list still says.
    if (other != null && other.$1 != left) return _open(other.$1, other.$2);
    stage = Stage.welcome;
  });
  bool get full => teams.length >= size && size > 0;

  /// The picks so far, in order: (team id, city id).
  List<(String, String)> get picks => [
    for (final pick in league?['draft_picks'] as List<dynamic>? ?? const [])
      (
        (pick as Map<String, dynamic>)['team_id'] as String,
        pick['city_id'] as String,
      ),
  ];

  /// The team that picks now. Seats go in order and turn round each round.
  Doc? get turn {
    final n = picks.length;
    if (size == 0 || teams.length < size || n >= size * 8) return null;
    final round = n ~/ size, seat = n % size;
    return teams[round.isOdd ? size - 1 - seat : seat];
  }

  bool get myTurn => turn?.id == teamId;

  /// How many picks come before my next one. 0 on my turn.
  int? get turnsUntilMine {
    var n = picks.length;
    for (var wait = 0; n < size * 8; wait++, n++) {
      final round = n ~/ size, seat = n % size;
      if (teams[round.isOdd ? size - 1 - seat : seat].id == teamId) return wait;
    }
    return null;
  }

  List<String> get myPicks => [
    for (final (team, city) in picks)
      if (team == teamId) city,
  ];

  /// The cities of the pool that nobody has, the snowiest and wettest
  /// first, each with the points of a normal week at the season's start.
  List<CityInfo> get freeCities {
    final taken = {for (final (_, city) in picks) city};
    final start = league?['season_start_date'] as String?;
    final week = start == null ? 0 : isoWeek(start) - 1;
    double? usual(String id, Metric metric, String field) {
      final city = cities[id];
      if ((city?['eligible'] as Map<String, dynamic>?)?[metric.name] == false) {
        return null;
      }
      final normals =
          (city?['normals'] as Map<String, dynamic>?)?[field] as List<dynamic>?;
      final normal = normals == null || week >= normals.length
          ? null
          : (normals[week] as num?)?.toDouble();
      return normal == null ? null : normal / backendRates[metric]!;
    }

    return [
      for (final id in league?['city_ids'] as List<dynamic>? ?? const [])
        if (!taken.contains(id) && cities.containsKey(id))
          () {
            final rain = usual(id as String, Metric.rain, 'rain_in') ?? 0;
            final snow = usual(id, Metric.snow, 'snow_in') ?? 0;
            return CityInfo(
              name: cities[id]!['name'] as String,
              state: cities[id]!['state'] as String? ?? '',
              owner: null,
              usualKind: snow > rain ? Metric.snow : Metric.rain,
              usual: snow > rain ? snow : rain,
              next: const {},
            );
          }(),
    ]..sort((a, b) => b.usual!.compareTo(a.usual!));
  }

  /// The id of a city of the pool, by its name.
  String cityId(String name) =>
      cities.entries.firstWhere((city) => city.value['name'] == name).key;

  String cityName(String id) => cities[id]?['name'] as String? ?? id;

  @override
  void dispose() {
    for (final sub in _subs) {
      unawaited(sub.cancel());
    }
    _close();
    super.dispose();
  }
}
