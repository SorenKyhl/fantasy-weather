import 'dart:async';
import 'dart:math' as math;

import 'source.dart';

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

/// Writes each event to Firestore `/events` and to [also] (Mixpanel, when
/// the build has a token). A write that fails never breaks a screen: it
/// goes to [onFailed].
class BackendTracker implements Tracker {
  BackendTracker({
    required this.source,
    this.platform = 'ios',
    this.appVersion,
    this.also,
    this.onFailed,
  });

  final BackendSource source;
  final String platform;
  final String? appVersion;

  /// The second half of every event, with the same name and properties.
  final void Function(String event, Map<String, Object> properties)? also;
  final void Function(Object error, StackTrace stack)? onFailed;

  String? _uid;
  String _session = uuidV7();

  @override
  void identify(String uid) => _uid = uid;

  @override
  void reset() {
    _uid = null;
    _session = uuidV7();
  }

  @override
  void track(
    String event, {
    String? leagueId,
    int? week,
    Map<String, Object> properties = const {},
  }) {
    final uid = _uid;
    // The rules take an event only from the account that it names.
    if (uid == null) return;
    try {
      also?.call(event, {...properties, 'league_id': ?leagueId, 'week': ?week});
      unawaited(
        source
            .addEvent(uuidV7(), {
              'event': event,
              'source': 'client',
              'user_id': uid,
              'session_id': _session,
              'league_id': ?leagueId,
              'week': ?week,
              'platform': platform,
              'app_version': ?appVersion,
              'properties': properties,
            })
            .catchError((Object error, StackTrace stack) {
              onFailed?.call(error, stack);
            }),
      );
    } on Object catch (error, stack) {
      onFailed?.call(error, stack);
    }
  }
}
