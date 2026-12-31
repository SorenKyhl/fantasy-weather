// Entry point of an isolated release build, never the game APK.
// Only sample data and route measurements leave this process, via local adb.
import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:fantasy_weather/game/backend/api.dart';
import 'package:fantasy_weather/game/backend/device.dart';
import 'package:fantasy_weather/game/backend/problems.dart';
import 'package:fantasy_weather/game/backend/tracker.dart';
import 'package:fantasy_weather/game/design/telemetry.dart';
import 'package:fantasy_weather/game/game_controller.dart';
import 'package:fantasy_weather/game/globe_link.dart';
import 'package:fantasy_weather/game/league_page.dart';
import 'package:fantasy_weather/game/my_cities.dart';
import 'package:fantasy_weather/game/shell.dart';
import 'package:fantasy_weather/main.dart' as game;
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

GameShellState? findGame() {
  GameShellState? found;
  void visit(Element node) {
    if (node case StatefulElement(state: final GameShellState shell)) {
      found = shell;
      return;
    }
    node.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
  return found;
}

// An elapsed timer alone cannot tell us whether a tap reached a row. Observe
// state changes rather than sampling the widget tree or logging every frame.
// The payload includes no city names, league data or account identifiers.
typedef GlobeEvent = ({String event, Map<String, Object> properties});

Future<Map<String, dynamic>> observe(
  GameShellState state,
  String route,
  List<GlobeEvent> native,
) async {
  final controller = state.game;
  final globe = (controller.globe as NativeGlobe).controller;
  final previousEvent = controller.onEvent;
  final previousActive = state.sheet.onActive;
  final previousSink = Telemetry.sink;
  final moments = <Map<String, Object>>[];
  final tabs = <String>[];
  final seenCities = <String>{};
  final detents = <String>[];
  final pairs = <String>[];
  final scrolled = <String>{};
  var motions = 0, results = 0;
  var onResult = false;
  var observing = true;

  // Attach once on each list's first layout. isScrollingNotifier fires at
  // activity boundaries and is disposed with the page's scroll position.
  void watchList(GameTab tab) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!observing || !state.mounted || tab != controller.tab) return;
      void visit(Element node) {
        if (node case StatefulElement(state: final ScrollableState list)) {
          final onPage = tab == GameTab.cities
              ? node.findAncestorWidgetOfExactType<MyCitiesPage>() != null
              : node.findAncestorWidgetOfExactType<LeaguePage>() != null;
          if (onPage) {
            final active = list.position.isScrollingNotifier;
            active.addListener(() {
              if (observing && active.value) scrolled.add(tab.name);
            });
          }
        }
        node.visitChildren(visit);
      }

      state.context.visitChildElements(visit);
    });
  }

  void changed() {
    if (controller.city case final city?) seenCities.add(city);
    final next = controller.tab;
    if (tabs.isEmpty || tabs.last != next.name) {
      tabs.add(next.name);
      if (route == 'lists' && next != GameTab.week) watchList(next);
    }
    final result = controller.page == GamePage.result;
    if (!onResult && result) results++;
    onResult = result;
  }

  void moved() {
    final pair = globe.pair?.state.name;
    if (pair != null && (pairs.isEmpty || pair != pairs.last)) pairs.add(pair);
  }

  controller.addListener(changed);
  globe.addListener(moved);
  controller.onEvent = (name, data) {
    if (name == 'client.sheet.resized') detents.add(data['detent'] as String);
    previousEvent?.call(name, data);
  };
  state.sheet.onActive = (active) {
    if (active) motions++;
    previousActive?.call(active);
  };
  // Listen downstream of the real platform view, controller and game.
  // Startup status is produced by Flutter and can include arbitrary text.
  Telemetry.sink = (event, properties) {
    if (event.startsWith('client.globe.') &&
        event != 'client.globe.ready' &&
        event != 'client.globe.failed') {
      native.add((event: event, properties: properties));
    }
    // Observe the game's own contact listener. A native place command can
    // succeed even if the Flutter stage closes before the first contact.
    if (event.startsWith('client.moment.')) {
      moments.add({
        'event': event,
        for (final key in const [
          'cue',
          'slot',
          'index',
          'ms',
          'reduced',
          'shown',
          'how',
          'hits',
        ])
          if (properties[key] case final value?) key: value,
      });
    }
    previousSink?.call(event, properties);
  };
  try {
    changed();
    final begin = developer.Timeline.now;
    final report = await state.measure(route);
    final end = developer.Timeline.now;
    return {
      'clockStartUs': begin,
      'clockEndUs': end,
      'report': report.toJson(),
      'nativeEvents': [
        for (final row in native)
          {'event': row.event, 'properties': row.properties},
      ],
      'observed': {
        'cities': seenCities.length,
        'sheetMotions': motions,
        'detents': detents,
        'pairs': pairs,
        'tabs': tabs,
        'scrolled': scrolled.toList(),
        'results': results,
        if (route == 'moment' || route == 'celebrate') 'moments': moments,
      },
    };
  } finally {
    observing = false;
    Telemetry.sink = previousSink;
    controller.removeListener(changed);
    globe.removeListener(moved);
    controller.onEvent = previousEvent;
    state.sheet.onActive = previousActive;
  }
}

// Exercise the production reader and serializers after the measured route.
// All requests terminate in memory. Keep only the check results, never the
// synthetic session, event IDs, problem reference or request headers.
Future<Map<String, bool>> checkTracker(
  Map<String, String> info,
  List<GlobeEvent> native,
) async {
  final events = <Map<String, dynamic>>[];
  final problem = Completer<Map<String, dynamic>>();
  final previous = Telemetry.sink;
  final version = info['app_version']!.split('+').first;
  final sessions = <String?>[];
  var headers = true;
  final client = MockClient((request) async {
    sessions.add(request.headers['X-Session-Id']);
    headers =
        headers &&
        request.headers['X-App-Version'] == version &&
        request.headers['X-App-Build'] == info['app_build'] &&
        request.headers['X-Platform'] == info['platform'];
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    switch (request.url.path) {
      case '/events':
        events.addAll((body['events'] as List).cast<Map<String, dynamic>>());
      case '/client-problems':
        problem.complete(body);
      default:
        throw StateError('Unexpected local route');
    }
    return http.Response('{}', 200);
  });
  final api = ApiClient(
    base: Uri.parse('https://offline.invalid'),
    token: ({bool fresh = false}) async => 'sample',
    client: client,
  );
  final tracker = ApiTracker(
    api: api,
    token: () async => 'sample',
    every: null,
    context: () => {'screen': 'sample', 'week': 4},
  );
  api.headers = tracker.headers;
  try {
    final early = tracker.device.platform == info['platform'];
    tracker
      ..identify('sample')
      ..track('client.page.viewed', properties: {'page': 'welcome'});
    final device = await DeviceInfo.read();
    tracker
      ..device = device
      ..track('client.auth.signed_in')
      ..track('client.page.viewed', properties: {'page': 'week'});
    // Same control twice. The tracker must keep both distinct actions.
    Telemetry.sink = (name, properties) =>
        tracker.track(name, properties: properties);
    Telemetry.tap('week.row');
    Telemetry.tap('week.row');
    // Exercise production batching and serialization after timing ends.
    for (final row in native) {
      tracker.track(row.event, properties: row.properties);
    }
    ProblemReporter(
      api: api,
      tracker: tracker,
      device: device,
    ).report('sample', null, kind: 'sample');
    await tracker.flush();
    final report = await problem.future.timeout(const Duration(seconds: 2));
    const extra = ['os_version', 'device_model', 'app_build'];
    bool matches(Map<String, dynamic> row) =>
        row['platform'] == info['platform'] &&
        row['app_version'] == version &&
        row['screen'] == 'sample' &&
        row['week'] == 4 &&
        extra.every(
          (key) =>
              row[key] == info[key] &&
              !(row['properties'] as Map).containsKey(key),
        );
    final detail = (report['detail'] as String).split('\n');
    final taps = events.where((e) => e['event'] == 'client.ui.tapped');
    final forwarded = events
        .where((e) => (e['event'] as String).startsWith('client.globe.'))
        .toList();
    return {
      'early': early && events.isNotEmpty && matches(events.first),
      'events': events.length == 6 + native.length && events.every(matches),
      'native':
          forwarded.length == native.length &&
          forwarded.asMap().entries.every((entry) {
            final row = native[entry.key];
            return entry.value['event'] == row.event &&
                mapEquals(
                  (entry.value['properties'] as Map).cast<String, Object>(),
                  row.properties,
                );
          }) &&
          events.map((e) => e['event_id']).toSet().length == events.length,
      'headers':
          headers &&
          sessions.length >= 2 &&
          sessions.first?.isNotEmpty == true &&
          sessions.every((s) => s == sessions.first) &&
          events.every((event) => event['session_id'] == sessions.first),
      'repeatTap':
          taps.length == 2 &&
          taps.every((e) => e['properties']['control'] == 'week.row') &&
          taps.first['event_id'] != taps.last['event_id'] &&
          taps.last['seq'] == taps.first['seq'] + 1,
      'signIn':
          events.length > 1 &&
          events[1]['event'] == 'client.auth.signed_in' &&
          matches(events[1]),
      'problem':
          report['platform'] == info['platform'] &&
          report['app_version'] == info['app_version'] &&
          extra.every((key) => detail.contains('$key: ${info[key]}')),
    };
  } finally {
    Telemetry.sink = previous;
    tracker.dispose();
    client.close();
  }
}

// Flutter's release logger truncates even ASCII at 1,023 bytes on Android.
// Compress after the last measurement, then leave room for the chunk header.
// The host verifies order, gzip checksum and JSON. No app logs or tokens.
void publish(Map<String, dynamic> data) {
  final encoded = base64.encode(gzip.encode(utf8.encode(jsonEncode(data))));
  const size = 896;
  final total = (encoded.length / size).ceil();
  for (var part = 0; part < total; part++) {
    final stop = part + 1 == total ? encoded.length : (part + 1) * size;
    final chunk = encoded.substring(part * size, stop);
    print('SNOW_DATA $part/$total $chunk');
  }
}

Future<void> main() async {
  final startedPid = pid;
  const route = String.fromEnvironment('SNOW_ROUTE', defaultValue: 'drag');
  try {
    if (const String.fromEnvironment('BACKEND').isNotEmpty ||
        const String.fromEnvironment('BACKEND_EMULATOR').isNotEmpty) {
      throw StateError('This build is for the offline sample only');
    }
    WidgetsFlutterBinding.ensureInitialized();
    const device = MethodChannel('fantasy_weather/device');
    final info = await device.invokeMapMethod<String, String>('info');
    await game.main();
    await Future<void>.delayed(const Duration(seconds: 6));
    final state = findGame();
    final controller = state?.widget.game;
    if (state == null ||
        controller == null ||
        controller.league == null ||
        !controller.globe.ready ||
        controller.globe.error != null) {
      throw StateError('Sample startup failed');
    }
    print('SNOW_READY $route $startedPid');
    await Future<void>.delayed(const Duration(seconds: 2));
    final native = <GlobeEvent>[];
    final data = await observe(state, route, native);
    final attached = await device.invokeMapMethod<String, String>('info');
    if (info == null || !mapEquals(info, attached)) {
      throw StateError('Device context changed after globe creation');
    }
    publish({
      ...data,
      'device': info,
      'contextChecks': await checkTracker(info, native),
    });
  } catch (error) {
    print('SNOW_FAILED ${error.runtimeType}');
  } finally {
    // Give the host time to collect the final presentation records, then
    // dispose the actual platform view before exiting our own test process.
    await Future<void>.delayed(const Duration(seconds: 2));
    runApp(const SizedBox.shrink());
    await WidgetsBinding.instance.endOfFrame.timeout(
      const Duration(seconds: 2),
      onTimeout: () {},
    );
    // Closing the Android activity first can destroy this Dart isolate
    // while the process is still cached. Exit only this dedicated lab PID.
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (pid == startedPid) exit(0);
  }
}
