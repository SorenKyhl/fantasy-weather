// Entry point of an isolated release build, never the game APK.
// Only sample data and route measurements leave this process, via local adb.
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:fantasy_weather/game/shell.dart';
import 'package:fantasy_weather/main.dart' as game;
import 'package:flutter/widgets.dart';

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
    final begin = developer.Timeline.now;
    final report = await state.measure(route);
    final end = developer.Timeline.now;
    publish({
      'clockStartUs': begin,
      'clockEndUs': end,
      'report': report.toJson(),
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
