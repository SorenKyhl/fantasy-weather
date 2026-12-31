import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'api.dart';
import 'device.dart';

/// What the app records about its own use. The screens call only this.
abstract interface class Tracker {
  /// A user action. [event] is `client.<feature>.<action>`, from the
  /// backend's docs/events.md. [properties] is flat: String, num or bool.
  void track(
    String event, {
    String? leagueId,
    int? week,
    Map<String, Object> properties = const {},
  });

  /// When an account exists, and again after the link to Google.
  void identify(String uid);

  /// On sign-out. Starts a new session id.
  void reset();

  /// Sends what waits, now: before the identity changes.
  Future<void> flush();
}

typedef TrackedEvent = ({
  String event,
  String? leagueId,
  int? week,
  Map<String, Object> properties,
});

/// For tests and for the app without a backend: events stay in memory.
class DebugTracker implements Tracker {
  final events = <TrackedEvent>[];
  String? uid;

  @override
  void track(
    String event, {
    String? leagueId,
    int? week,
    Map<String, Object> properties = const {},
  }) => events.add((
    event: event,
    leagueId: leagueId,
    week: week,
    properties: properties,
  ));

  @override
  void identify(String uid) => this.uid = uid;

  @override
  void reset() => uid = null;

  @override
  Future<void> flush() async {}
}

/// A UUID of version 7: its first 48 bits are the time, so ids sort by
/// creation.
String uuidV7([math.Random? random, DateTime? now]) {
  final from = random ?? math.Random.secure();
  final ms = (now ?? DateTime.now()).millisecondsSinceEpoch;
  final bytes = [
    for (var shift = 40; shift >= 0; shift -= 8) (ms >> shift) & 0xff,
    for (var i = 0; i < 10; i++) from.nextInt(256),
  ];
  bytes[6] = 0x70 | (bytes[6] & 0x0f);
  bytes[8] = 0x80 | (bytes[8] & 0x3f);
  final hex = [for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0')]
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

/// One event that waits: who it belongs to (null before an account
/// exists), and its body for the API.
class _Waiting {
  _Waiting(this.uid, this.event);
  String? uid;
  final Map<String, Object?> event;

  Map<String, Object?> toJson() => {'uid': uid, 'event': event};
}

/// Sends each event to the API (`POST /events`) in small batches. The
/// server names the person from the token, stores the event, and sends it
/// on to Mixpanel where a token exists: the app has no other sink.
///
/// Every event gets the same stamp here, in one place: where the person
/// was ([context]), a count that rises by one in a session (`seq`), the
/// phone's own time (`client_ts`), and what the phone is. No caller sets
/// these again.
///
/// An event belongs to the person who was signed in when it happened, and
/// goes out with that person's token. One made before an account exists
/// waits for the account of this phone. Nothing is lost in silence: what
/// waits lives in [store] across a kill, a refused batch waits and goes
/// again, and what must be dropped is counted in one
/// `client.telemetry.dropped`. A send that fails never breaks a screen.
class ApiTracker implements Tracker {
  ApiTracker({
    required this.api,
    required this.token,
    DeviceInfo? device,
    this.context,
    this.store,
    this.every = const Duration(seconds: _everySeconds),
    DateTime Function()? now,
    this.onFailed,
  }) : device = device ?? DeviceInfo.fallback(),
       _now = now ?? DateTime.now {
    _shown = _now();
    // What the last run kept is read before anything is written.
    _writes = store == null ? Future.value() : _load();
  }

  final ApiClient api;

  /// The ID token of the account that is signed in now.
  final Future<String?> Function() token;

  /// What the phone is. It can come a moment after the start: an event
  /// made before it gets what is known when it is sent.
  DeviceInfo device;

  /// Where the person is now: `screen`, `league_id`, `week`, `past`,
  /// `account`, `looking`. Read once for each event. Each has its own
  /// place in the event, beside its name.
  Map<String, Object> Function()? context;

  /// Where the events that wait are kept across a kill. Null: memory only.
  final File? store;

  /// How long an event waits at most before it is sent. Null: no timer,
  /// only [flush] sends.
  final Duration? every;
  final DateTime Function() _now;
  final void Function(Object error, StackTrace stack)? onFailed;

  static const _everySeconds = 20, _restSeconds = 60, _awayMinutes = 30;
  static const _minute = Duration(minutes: _one);
  static const _one = 1;

  /// The API's limits for a batch and for the properties of one event.
  static const batch = 20, keys = 30, keyLength = 64, textLength = 1000;

  /// More than this waits only when nothing can be sent for a long time:
  /// the oldest go first, and are counted.
  static const most = 1000;

  /// After the server said "too many": the batch waits this long.
  static const rest = Duration(seconds: _restSeconds);

  /// Away for longer than this, the next use is a new session.
  static const away = Duration(minutes: _awayMinutes);

  /// The same failure more often than this in a minute is counted, not
  /// sent again each time.
  static const sameFailures = 10;

  Timer? _timer;
  String? _uid;
  String _session = uuidV7();
  int _seq = 0;
  final _waiting = <_Waiting>[];
  final _lost = <String, int>{};
  DateTime? _restUntil;
  late DateTime _shown;
  DateTime? _hidden;
  Future<void>? _sending;
  late Future<void> _writes;
  bool _saveQueued = false;

  // After a batch that the server refused whole: how many events still
  // go one at a time, so that only the bad one is dropped.
  int _alone = 0;
  final _failures = <String, (DateTime, int)>{};

  /// How many events wait to be sent.
  int get waiting => _waiting.length;

  @override
  void identify(String uid) {
    // Another person: nothing of the one before may go out as them. What
    // was made with no account is this phone's, so it is this person's.
    final before = _waiting.length;
    _waiting.removeWhere((entry) => entry.uid != null && entry.uid != uid);
    _lose(before - _waiting.length, 'other_account');
    for (final entry in _waiting) {
      entry.uid = uid;
    }
    _uid = uid;
    _changed();
  }

  @override
  void reset() {
    final before = _waiting.length;
    _waiting.removeWhere((entry) => entry.uid != null);
    _lose(before - _waiting.length, 'signed_out');
    _uid = null;
    _newSession();
    _changed();
  }

  void _newSession() {
    _session = uuidV7();
    _seq = 0;
  }

  void _lose(int count, String reason) {
    if (count > 0) _lost[reason] = (_lost[reason] ?? 0) + count;
  }

  /// Text, numbers and true or false only, within the API's limits. What
  /// does not fit is left out: the event still goes.
  static Map<String, Object> flat(Map<String, Object> properties) => {
    for (final entry in properties.entries.take(keys))
      if (entry.key.length <= keyLength)
        if (entry.value case final String text)
          entry.key: text.length <= textLength
              ? text
              : text.substring(0, textLength)
        else if (entry.value is num || entry.value is bool)
          entry.key: entry.value,
  };

  @override
  void track(
    String event, {
    String? leagueId,
    int? week,
    Map<String, Object> properties = const {},
  }) {
    _add(event, leagueId, week, properties, _where());
  }

  Map<String, Object> _where() {
    try {
      return context?.call() ?? const {};
    } on Object catch (error, stack) {
      // The record of a tap must never break the tap.
      onFailed?.call(error, stack);
      return const {};
    }
  }

  // The fields of the context that have a place of their own in an event,
  // each with its type. Anything else that a context gives is a property.
  static bool _text(Object? value) => value is String && value.length <= 64;
  static final _places = <String, bool Function(Object?)>{
    'league_id': _text,
    'week': (value) => value is int,
    'screen': _text,
    'past': (value) => value is bool,
    'account': const {'anonymous', 'google', 'password'}.contains,
    'looking': (value) => value is bool,
  };

  void _add(
    String event,
    String? leagueId,
    int? week,
    Map<String, Object> properties, [
    Map<String, Object> where = const {},
  ]) {
    _waiting.add(_event(event, leagueId, week, properties, where));
    if (_waiting.length > most) {
      _waiting.removeAt(0);
      _lose(1, 'queue_full');
    }
    _changed();
    if (_waiting.length >= batch) unawaited(flush());
  }

  static const _dropped = 'client.telemetry.dropped';

  _Waiting _event(
    String event,
    String? leagueId,
    int? week,
    Map<String, Object> properties,
    Map<String, Object> where,
  ) => _Waiting(_uid, {
    'event_id': uuidV7(),
    'event': event,
    'session_id': _session,
    'seq': ++_seq,
    'client_ts': _now().millisecondsSinceEpoch,
    for (final place in _places.entries)
      if (where[place.key] case final value? when place.value(value))
        place.key: value,
    // What a caller names itself wins over the context.
    'league_id': ?leagueId,
    'week': ?week,
    'properties': flat({
      for (final entry in where.entries)
        if (!_places.containsKey(entry.key)) entry.key: entry.value,
      ...properties,
    }),
  });

  /// One failed API call. A failure that repeats (a listener in a loop) is
  /// counted after the first [sameFailures] in a minute, and one event
  /// says how many more there were.
  void apiFailed(ApiFailure failure) {
    // Not for the events route itself: a record of a record that did not
    // go out would wait with it, and grow with each try.
    if (failure.route.endsWith('/events')) return;
    final key = '${failure.route} ${failure.code}';
    final now = _now();
    var (since, count) = _failures[key] ?? (now, 0);
    if (now.difference(since) >= _minute) {
      if (count > sameFailures) {
        track(
          'client.api.failed',
          properties: {
            'code': failure.code,
            'route': failure.route,
            'repeated': count - sameFailures,
          },
        );
      }
      (since, count) = (now, 0);
    }
    _failures[key] = (since, count + 1);
    if (count >= sameFailures) return;
    track(
      'client.api.failed',
      properties: {
        'ref': failure.ref,
        'code': failure.code,
        'status': failure.status,
        'route': failure.route,
      },
    );
  }

  /// The app left the screen: one event, and what waits goes out and to
  /// the disk now, because the system can end the app at any time after.
  Future<void> hidden() async {
    if (_hidden != null) return;
    final now = _hidden = _now();
    track(
      'client.app.backgrounded',
      properties: {'foreground_ms': now.difference(_shown).inMilliseconds},
    );
    // First the disk, which is sure; then the network, and the disk again
    // with what is left.
    await save();
    await flush();
    await save();
  }

  /// The app is on the screen: at the start ([cold]), and each time it
  /// comes back. After a long time away it is a new session.
  void shown({bool cold = false, bool? reduceMotion}) {
    final now = _now();
    final left = _hidden;
    if (left == null && !cold) return;
    final gone = left == null ? Duration.zero : now.difference(left);
    if (gone >= away) _newSession();
    _hidden = null;
    _shown = now;
    track(
      'client.app.foregrounded',
      properties: {
        'away_ms': gone.inMilliseconds,
        'cold': cold,
        'reduce_motion': ?reduceMotion,
      },
    );
  }

  // Something waits, or stopped waiting: the disk hears of it soon, and
  // the timer runs only while there is something to send.
  void _changed() {
    // At once, not after a wait: a crash in the next moment must not
    // take the last events with it.
    if (store != null && !_saveQueued) unawaited(save());
    _arm();
  }

  void _arm() {
    final every = this.every;
    if (every == null || _timer != null) return;
    if (_uid == null || (_waiting.isEmpty && _lost.isEmpty)) return;
    final until = _restUntil?.difference(_now()) ?? Duration.zero;
    _timer = Timer(until > every ? until : every, () {
      _timer = null;
      unawaited(flush());
    });
  }

  /// Sends what waits, now. Call it before the identity changes and when
  /// the app goes to the background. It never throws.
  @override
  Future<void> flush() => _sending ??= _flush().whenComplete(() {
    _sending = null;
    _changed();
  });

  // What the phone is, on an event that was made before the native side
  // answered. An event keeps the build that made it.
  Map<String, Object?> _stamped(Map<String, Object?> event) => {
    'platform': device.platform,
    'app_version': ?_short(device.versionAlone, 32),
    'app_build': ?_short(device.build, 32),
    'os_version': ?_short(device.osVersion, 32),
    'device_model': ?_short(device.model, 64),
    ...event,
  };

  // True after the server refused the stamp at the top level of an event.
  bool _old = false;

  static const _moved = {
    'seq',
    'client_ts',
    'screen',
    'past',
    'account',
    'looking',
    'app_build',
    'os_version',
    'device_model',
  };

  static Map<String, Object?> _oldShape(Map<String, Object?> event) => {
    for (final entry in event.entries)
      if (!_moved.contains(entry.key) && entry.key != 'properties')
        entry.key: entry.value,
    'properties': flat({
      for (final key in _moved) key: ?event[key],
      ...(event['properties']! as Map).cast<String, Object>(),
    }),
  };

  static String? _short(String? text, int length) =>
      text == null || text.length <= length ? text : text.substring(0, length);

  /// What every call to the API says about the app, as headers: the
  /// server puts them on its own events and log lines, so they sit in the
  /// same session as the taps.
  Map<String, String> headers() => {
    'X-Session-Id': _session,
    'X-Platform': device.platform,
    for (final (name, value) in [
      ('X-App-Version', device.versionAlone),
      ('X-App-Build', device.build),
    ])
      if (value != null && _header.hasMatch(value)) name: value,
  };

  static final _header = RegExp(r'^[\w.+-]{1,64}$');

  Future<void> _flush() async {
    while (_waiting.isNotEmpty || _lost.isNotEmpty) {
      final rest = _restUntil;
      if (rest != null && _now().isBefore(rest)) return;
      final uid = _uid;
      final String? id;
      try {
        id = await token();
      } on Exception {
        return;
      }
      // The token is this person's only when the identity did not change
      // while it was fetched.
      if (uid == null || id == null || uid != _uid) return;
      // What had to be dropped since the last send, as one event each.
      for (final reason in _lost.keys.toList()) {
        final count = _lost.remove(reason)!;
        _waiting.add(
          _event(_dropped, null, null, {
            'count': count,
            'reason': reason,
          }, _where()),
        );
      }
      final sent = [
        for (final entry in _waiting)
          if (entry.uid == uid) entry,
      ].take(_alone > 0 ? 1 : batch).toList();
      if (sent.isEmpty) return;
      for (final entry in sent) {
        final stamped = _stamped(entry.event);
        entry.event
          ..clear()
          ..addAll(stamped);
      }
      try {
        await api.post('/events', {
          'events': [
            for (final entry in sent)
              _old ? _oldShape(entry.event) : entry.event,
          ],
        }, id);
      } on ApiFailure catch (failure) {
        if (failure.code == 'events/too_many') {
          // The server wants a pause. The batch waits and goes again,
          // with the same ids, so nothing is stored twice.
          _restUntil = _now().add(ApiTracker.rest);
        } else if (failure.code == 'request/invalid' && !_old) {
          // A server from before the stamp had its own places: the same
          // batch goes again with the stamp inside the properties.
          _old = true;
          continue;
        } else if (failure.code == 'request/invalid' && sent.length > 1) {
          // One bad event refuses the whole batch: its events go again
          // one at a time, so that only the bad one is dropped.
          _alone = sent.length;
          continue;
        } else if (failure.code == 'request/invalid') {
          // An event that the server will never take: dropped, counted,
          // and one problem report. The count of what was dropped is not
          // counted itself, or it would never end.
          _waiting.remove(sent.single);
          if (sent.single.event['event'] != _dropped) {
            _lose(1, 'refused');
            onFailed?.call(failure, StackTrace.current);
          }
          // On with the others of its batch. The count goes out with the
          // next send, not in a loop now.
          if (_alone > 0 && --_alone > 0) continue;
        }
        return;
      }
      _restUntil = null;
      _waiting.removeWhere(sent.contains);
      if (_alone > 0) _alone = math.max(0, _alone - sent.length);
    }
  }

  /// Writes what waits to [store], now. It never throws.
  Future<void> save() {
    final file = store;
    if (file == null) return Future.value();
    _saveQueued = true;
    return _writes = _writes.then((_) async {
      _saveQueued = false;
      // What waits now, and the counts of what was dropped.
      final text = jsonEncode({
        'events': [for (final entry in _waiting) entry.toJson()],
        'lost': _lost,
      });
      try {
        await file.parent.create(recursive: true);
        await file.writeAsString(text, flush: true);
      } on FileSystemException {
        // Not saved: the events live while the app does.
      }
    });
  }

  // What the last run of the app could not send. It goes first.
  Future<void> _load() async {
    final file = store!;
    try {
      if (!await file.exists()) return;
      final read = jsonDecode(await file.readAsString());
      final kept = [
        for (final entry
            in (read is Map ? read['events'] : read) as List<dynamic>)
          _Waiting(
            (entry as Map)['uid'] as String?,
            (entry['event'] as Map).cast<String, Object?>(),
          ),
      ];
      if (read case {'lost': final Map<dynamic, dynamic> lost}) {
        for (final entry in lost.entries) {
          _lose(entry.value as int, entry.key as String);
        }
      }
      final uid = _uid;
      final mine = [
        for (final entry in kept)
          if (uid == null || entry.uid == null || entry.uid == uid)
            entry..uid = uid ?? entry.uid,
      ];
      _lose(kept.length - mine.length, 'other_account');
      _waiting.insertAll(0, mine);
      while (_waiting.length > most) {
        _waiting.removeAt(0);
        _lose(1, 'queue_full');
      }
      // After this read is done, not inside it.
      scheduleMicrotask(_changed);
    } on FileSystemException {
      // Nothing kept.
    } on FormatException {
      // A file that was cut off in a kill: nothing kept.
    } on TypeError {
      // A file of another shape: nothing kept.
    }
  }

  void dispose() {
    _timer?.cancel();
  }
}
