import 'dart:async';

import 'api.dart';
import 'device.dart';
import 'tracker.dart';

/// A problem that the app itself found: an exception, a listener that
/// failed. Each gets a reference of the app's own, one event, and one
/// report to the API with the same reference, so one search finds both.
class ProblemReporter {
  ProblemReporter({
    required this.api,
    required this.tracker,
    DeviceInfo? device,
  }) : device = device ?? DeviceInfo.fallback();

  final ApiClient api;
  final Tracker tracker;
  DeviceInfo device;

  /// Where the person is now, as the tracker has it: the report gets its
  /// `screen` and its league from here when the caller names none.
  Map<String, Object> Function()? where;

  /// A fault that repeats in each frame must not flood the backend.
  static const most = 5;
  int _sent = 0;

  /// The API's limits for a report.
  static const _message = 2000, _detail = 8000;

  static String _cut(String text, int length) =>
      text.length <= length ? text : text.substring(0, length);

  /// Reports [error] and gives its reference, or null when this launch has
  /// sent its share already.
  String? report(
    Object error,
    StackTrace? stack, {
    required String kind,
    String? leagueId,
    String? screen,
  }) {
    if (_sent >= most) return null;
    _sent++;
    Map<String, Object> now = const {};
    try {
      now = where?.call() ?? const {};
    } on Object {
      // A report of a fault must not be one more fault.
    }
    leagueId ??= switch (now['league_id']) {
      final String id => id,
      _ => null,
    };
    screen ??= switch (now['screen']) {
      final String name => name,
      _ => null,
    };
    final ref = clientRef();
    tracker.track(
      'client.problem.reported',
      leagueId: leagueId,
      properties: {'ref': ref, 'kind': kind},
    );
    unawaited(
      api
          .post('/client-problems', {
            'ref': ref,
            'kind': kind,
            'message': _cut('$error', _message),
            'league_id': ?leagueId,
            'screen': ?screen,
            'app_version': ?device.version,
            'platform': device.platform,
            // The phone and its system first, then the stack.
            'detail': _cut(
              [
                for (final entry in device.properties.entries)
                  '${entry.key}: ${entry.value}',
                if (stack != null) '$stack',
              ].join('\n'),
              _detail,
            ),
          })
          .then((_) {}, onError: (Object _) {}),
    );
    return ref;
  }
}
