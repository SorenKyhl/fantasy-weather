import 'dart:async';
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

/// Sends each event to the API (`POST /events`) in small batches. The
/// server names the person from the token, stores the event, and sends it
/// on to Mixpanel where a token exists: the app has no other sink.
///
/// An event belongs to the person who was signed in when it happened. It
/// goes out with that person's token, or not at all: when the identity
/// changes, what is still waiting is sent first ([flush]) or dropped.
/// A send that fails never breaks a screen.
class ApiTracker implements Tracker {
  ApiTracker({
    required this.api,
    required this.token,
    DeviceInfo? device,
    Duration? every = const Duration(seconds: _seconds),
    this.onFailed,
  }) : device = device ?? DeviceInfo.fallback() {
    if (every != null) {
      _timer = Timer.periodic(every, (_) => unawaited(flush()));
    }
  }

  final ApiClient api;

  /// The ID token of the account that is signed in now.
  final Future<String?> Function() token;

  /// What the phone is. It can come a moment after the start: events made
  /// before it carry the defaults.
  DeviceInfo device;
  final void Function(Object error, StackTrace stack)? onFailed;

  static const _seconds = 5;

  /// The API's limits for a batch and for the properties of one event.
  static const batch = 20, keys = 30, keyLength = 64, textLength = 1000;

  /// More than this waits only when nothing can be sent for a long time:
  /// the oldest go first.
  static const most = 200;

  Timer? _timer;
  String? _uid;
  String _session = uuidV7();
  final _waiting = <(String uid, Map<String, Object> event)>[];
  Future<void>? _sending;

  /// How many events wait to be sent.
  int get waiting => _waiting.length;

  @override
  void identify(String uid) {
    // Another person: nothing of the one before may go out as them.
    if (_uid != null && _uid != uid) _waiting.clear();
    _uid = uid;
  }

  @override
  void reset() {
    _waiting.clear();
    _uid = null;
    _session = uuidV7();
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
    final uid = _uid;
    // Before an account exists there is nobody to record it for.
    if (uid == null) return;
    _waiting.add((
      uid,
      {
        'event_id': uuidV7(),
        'event': event,
        'session_id': _session,
        'league_id': ?leagueId,
        'week': ?week,
        'platform': device.platform,
        'app_version': ?device.version,
        'properties': flat({
          // Once for each sign-in: the phone and its system.
          if (event == 'client.auth.signed_in') ...device.properties,
          ...properties,
        }),
      },
    ));
    if (_waiting.length > most) _waiting.removeAt(0);
    if (_waiting.length >= batch) unawaited(flush());
  }

  /// Sends what waits, now. Call it before the identity changes and when
  /// the app goes to the background. It never throws.
  @override
  Future<void> flush() => _sending ??= _flush().whenComplete(() {
    _sending = null;
  });

  Future<void> _flush() async {
    while (_waiting.isNotEmpty) {
      final uid = _uid;
      final String? id;
      try {
        id = await token();
      } on Exception {
        return;
      }
      // The token is this person's only when the identity did not change
      // while it was fetched, and the batch is theirs.
      if (uid == null || id == null || uid != _uid) return;
      final sent = [
        for (final (who, event) in _waiting.take(batch))
          if (who == uid) event,
      ];
      if (sent.isEmpty) return _waiting.clear();
      try {
        await api.post('/events', {'events': sent}, id);
      } on ApiFailure catch (failure) {
        // Too many, or a batch that the server will never take: dropped,
        // with no loop. Anything else waits for the next try, with the
        // same ids, so nothing is stored twice.
        if (failure.code == 'events/too_many' ||
            failure.code == 'request/invalid') {
          _waiting.removeWhere((entry) => sent.contains(entry.$2));
          if (failure.code == 'request/invalid') {
            onFailed?.call(failure, StackTrace.current);
          }
        }
        return;
      }
      _waiting.removeWhere((entry) => sent.contains(entry.$2));
    }
  }

  void dispose() => _timer?.cancel();
}
