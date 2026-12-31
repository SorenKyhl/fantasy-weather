// A separate debug application. Use real onboarding pages and their PopScope,
// populated with synthetic data. No account, cloud project or analytics client.
import 'dart:convert';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart' as apple;
import 'package:fantasy_weather/game/backend/api.dart';
import 'package:fantasy_weather/game/backend/session.dart';
import 'package:fantasy_weather/game/backend/source.dart';
import 'package:fantasy_weather/game/design/design.dart' show Ink;
import 'package:fantasy_weather/game/design/telemetry.dart';
import 'package:fantasy_weather/game/onboarding.dart';
import 'package:flutter/widgets.dart';
import 'package:http/testing.dart';

class _Offline implements BackendSource {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected request in the Back study');
}

void main() {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final name = binding.platformDispatcher.defaultRouteName.split('/').last;
  final initial = Stage.values.byName(name);
  final session =
      Session(
          source: _Offline(),
          api: ApiClient(
            base: Uri.parse('https://offline.invalid'),
            client: MockClient(
              (_) => throw StateError('Unexpected HTTP request'),
            ),
            token: ({bool fresh = false}) async => null,
          ),
        )
        ..stage = initial
        ..intent = Goal.start
        ..teamId = 'home'
        ..leagueId = 'sample'
        ..teams = [
          (id: 'home', data: {'name': 'First snow'}),
          (id: 'away', data: {'name': 'Lake effect'}),
        ]
        ..cities = {
          'buffalo': {'name': 'Buffalo', 'state': 'NY'},
          'seattle': {'name': 'Seattle', 'state': 'WA'},
        }
        ..league = {
          'size': initial == Stage.lobby ? 4 : 2,
          'name': 'Snow league',
          'invite_code': 'SAMPLE',
          'city_ids': ['buffalo', 'seattle'],
        };
  Telemetry.sink = (event, fields) {
    if (event == 'client.ui.tapped' && fields['control'] == 'system.back') {
      print('BACK_TAP ${jsonEncode({'page': session.stage.name, ...fields})}');
    }
  };
  AppLifecycleListener(
    onStateChange: (value) {
      print('BACK_LIFECYCLE ${value.name}');
    },
  );
  session.addListener(() => print('BACK_STAGE ${session.stage.name}'));
  runApp(
    apple.CupertinoApp(
      initialRoute: '/',
      debugShowCheckedModeBanner: false,
      theme: const apple.CupertinoThemeData(
        brightness: Brightness.dark,
        primaryColor: Ink.accentBright,
      ),
      home: ListenableBuilder(
        listenable: session,
        builder: (context, _) => OnboardingPage(session: session),
      ),
    ),
  );
  const source = String.fromEnvironment('BACK_SOURCE');
  binding.addPostFrameCallback((_) => print('BACK_READY $name $pid $source'));
}
