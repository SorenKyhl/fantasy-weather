// Separate entry point, copied into an isolated build by build-study.sh.
// Both devices read exactly the same JSON. No fixture logic in the game.
import 'dart:convert';
import 'dart:io';

import 'package:fantasy_weather/globe/bar_sample.dart';
import 'package:fantasy_weather/globe/city.dart';
import 'package:fantasy_weather/weather/source.dart';
import 'package:fantasy_weather/weather/wind.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  final root = Directory.systemTemp;
  final sample = await BarSample.load();
  final spec = jsonDecode(
    await File('${root.path}/earth-spec.json').readAsString(),
  );
  final log = <Object>[];
  final reply = File('${root.path}/earth-result.json');
  final events = File('${root.path}/earth-events.jsonl');
  void record(String type, dynamic args) {
    final row = {'type': type, 'args': args};
    log.add(row);
    events.writeAsStringSync('${jsonEncode(row)}\n', mode: FileMode.append);
  }

  Future<void> drive(int id) async {
    final earth = MethodChannel('earth/$id');
    earth.setMethodCallHandler((call) async {
      record(call.method, call.arguments);
    });
    try {
      final config = await earth.invokeMethod('attach', {
        'sample': sample.cities,
        'extraCities': [
          for (final c in globeCities.skip(sampleDraft.length)) c.toMap(),
        ],
      });
      record('attach', config);
      for (final item in spec['commands'] ?? []) {
        final method = item[0] as String;
        if (method == 'wait') {
          await Future<void>.delayed(Duration(milliseconds: item[1] as int));
          continue;
        }
        final args = item.length > 1 ? item[1] : null;
        if (method == 'map' && args['asset'] != null) {
          final bytes = Uint8List.sublistView(
            await rootBundle.load(args.remove('asset')),
          );
          args['bytes'] = args['layer'] == 'wind'
              ? WindGrid.decode(
                  bytes,
                  DateTime.parse(WeatherLayer.wind.sampleTime),
                )
              : bytes;
        }
        try {
          final result = await earth.invokeMethod(method, args);
          if (item.length > 2) {
            throw StateError('Expected ${item[2]} from $method');
          }
          record('ack:$method', result);
        } on PlatformException catch (error) {
          if (item.length < 3 || error.code != item[2]) rethrow;
          record('reject:$method', error.code);
        }
      }
      await Future<void>.delayed(
        Duration(milliseconds: spec['settleMs'] ?? 900),
      );
      final view = WidgetsBinding.instance.platformDispatcher.views.first;
      final size = view.physicalSize;
      final data = {
        'id': spec['id'],
        'pixels': [size.width, size.height],
        'density': view.devicePixelRatio,
        'events': log,
      };
      reply.writeAsStringSync(jsonEncode(data));
    } catch (e, stack) {
      reply.writeAsStringSync(jsonEncode({'error': '$e', 'stack': '$stack'}));
    }
  }

  final params = [for (final c in sampleDraft) c.toMap()];
  final gestures = {
    Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
  };
  runApp(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Platform.isAndroid
          ? AndroidView(
              viewType: 'earth',
              creationParamsCodec: const StandardMessageCodec(),
              creationParams: params,
              gestureRecognizers: gestures,
              onPlatformViewCreated: drive,
            )
          : UiKitView(
              viewType: 'earth',
              creationParamsCodec: const StandardMessageCodec(),
              creationParams: params,
              gestureRecognizers: gestures,
              onPlatformViewCreated: drive,
            ),
    ),
  );
}
