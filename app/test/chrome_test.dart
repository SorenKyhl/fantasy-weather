import 'dart:async';
import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:fantasy_weather/globe/bar_sample.dart';
import 'package:fantasy_weather/globe/cast.dart';
import 'package:fantasy_weather/globe/cast_picker.dart';
import 'package:fantasy_weather/globe/chrome.dart';
import 'package:fantasy_weather/globe/city.dart';
import 'package:fantasy_weather/globe/controller.dart';
import 'package:fantasy_weather/globe/effect.dart';
import 'package:fantasy_weather/globe/panel.dart';
import 'package:fantasy_weather/weather/source.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // Check line wrapping and safe-area fit with the bundled typefaces.
    for (final family in ['Inter', 'Nunito']) {
      final loader = FontLoader(family)
        ..addFont(rootBundle.load('assets/fonts/$family.ttf'));
      await loader.load();
    }
  });

  test('older regional maps never override newer global data', () {
    final globe = GlobeController();
    expect(globe.goesAvailable, isTrue);
    final later = globe.observations[WeatherLayer.goes]!.time.add(
      const Duration(hours: 2),
    );
    globe.observations[WeatherLayer.clouds] = Observation(
      WeatherLayer.clouds,
      later,
      SourceState.current,
    );
    expect(globe.goesAvailable, isFalse);
    globe.dispose();
  });

  test('global wind is opt-in and obeys Reduce Motion', () {
    final globe = GlobeController();
    expect(globe.effects, isNot(contains(Effect.wind)));
    expect(Effect.wind.moves, isTrue);
    globe.toggle(Effect.wind, true);
    expect(globe.effects, contains(Effect.wind));
    globe.dispose();
  });

  test('two complete rosters and a stable channel identity', () {
    expect(sampleDraft, [...myDraft, ...opponentDraft]);
    expect(myDraft.length, 8);
    expect(opponentDraft.length, 8);
    expect(sampleDraft[7].name, 'New Orleans');
    expect(sampleDraft[8].name, 'Portland');
    expect(sampleDraft[15].name, 'Los Angeles');
    for (final (i, city) in sampleDraft.indexed) {
      expect(city.toMap()['roster'], i < 8 ? 'mine' : 'opponent');
    }
    expect(
      CityAnchor.parse({'index': 16, 'x': 4, 'y': 4, 'visible': true}),
      isNull,
    );
  });

  group('first textured frame', () {
    const channel = MethodChannel('earth/320');
    const other = MethodChannel('earth/321');
    const config = {'mode': 'offline', 'firstFrameEvent': true};
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late GlobeController globe;
    Future<void> frame(MethodChannel view, [Object? payload]) async {
      await messenger.handlePlatformMessage(
        view.name,
        view.codec.encodeMethodCall(MethodCall('firstFrame', payload)),
        null,
      );
    }

    setUp(() {
      globe = GlobeController();
      for (final view in [channel, other]) {
        messenger.setMockMethodCallHandler(view, (_) async => config);
      }
    });
    tearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      messenger.setMockMethodCallHandler(other, null);
    });

    test(
      'ready allows preparation before the entrance, late listeners see it',
      () async {
        final pending = globe.firstFrame;
        await globe.attach(320);
        expect(globe.ready, isTrue);
        expect(globe.cast.firstFrame, same(pending));
        final answers = <bool>[];
        unawaited(pending.then(answers.add));
        await frame(channel, 1);
        await pumpEventQueue();
        expect(answers, isEmpty);
        await frame(channel);
        await frame(channel);
        expect(await globe.cast.firstFrame, isTrue);
        expect(answers, [true]);
        globe.dispose();
      },
    );

    test(
      'an early presentation waits for the successful attach reply',
      () async {
        final reply = Completer<Object?>();
        final requested = Completer<void>();
        messenger.setMockMethodCallHandler(channel, (_) {
          requested.complete();
          return reply.future;
        });
        final pending = globe.attach(320);
        await requested.future;
        final answers = <bool>[];
        unawaited(globe.firstFrame.then(answers.add));
        await frame(channel);
        await pumpEventQueue();
        expect(answers, isEmpty);
        reply.complete(config);
        await pending;
        expect(await globe.firstFrame, isTrue);
        globe.dispose();
      },
    );

    test('replacement and disposal cancel only the outstanding wait', () async {
      await globe.attach(320);
      final retired = globe.cast.firstFrame;
      await globe.attach(321);
      expect(await retired, isFalse);
      await frame(channel);
      final current = globe.cast.firstFrame;
      expect(current, isNot(same(retired)));
      globe.dispose();
      expect(await current, isFalse);
    });

    test('legacy views and standalone actors keep working', () async {
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => {'mode': 'offline'},
      );
      await globe.attach(320);
      expect(await globe.cast.firstFrame, isTrue);
      expect(await GlobeCast((_) async {}).firstFrame, isTrue);
      globe.dispose();
    });
  });

  test('a replaced globe cannot start a second weather listener', () async {
    final globe = GlobeController();
    const old = MethodChannel('earth/312');
    const next = MethodChannel('earth/313');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final attached = Completer<void>();
    final reply = Completer<Map<String, dynamic>>();
    messenger.setMockMethodCallHandler(old, (call) async {
      attached.complete();
      return reply.future;
    });
    messenger.setMockMethodCallHandler(next, (call) async {
      return {'mode': 'offline', 'name': 'replacement'};
    });
    addTearDown(() {
      globe.dispose();
      messenger.setMockMethodCallHandler(old, null);
      messenger.setMockMethodCallHandler(next, null);
    });
    final original = globe.attach(312);
    await attached.future;
    await globe.attach(313);
    reply.complete({'mode': '', 'name': 'retired'});
    await original;
    expect(globe.ready, isTrue);
    expect(globe.mode, 'offline');
    expect(globe.displayName, 'replacement');
  });

  test('home, last opponent, back and settled label positions', () async {
    final globe = GlobeController();
    const channel = MethodChannel('earth/324');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'attach') {
        return {
          'mode': 'offline',
          'rosters': globe.rosters,
          'quality': 'automatic',
        };
      }
      return null;
    });
    addTearDown(() {
      globe.dispose();
      messenger.setMockMethodCallHandler(channel, null);
    });
    Future<void> event(String name, Object? value) async {
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(MethodCall(name, value)),
        null,
      );
    }

    await globe.attach(324);
    expect(globe.ready, isTrue);
    final initial = calls.first.arguments as Map;
    expect((initial['sample'] as Map).length, 16);
    expect((initial['extraCities'] as List).length, 56);
    expect(globe.rosters['mine'], List.generate(8, (i) => i));
    expect(globe.rosters['opponent'], List.generate(8, (i) => i + 8));
    await globe.pose('home');
    expect(calls.last.method, 'pose');
    expect(calls.last.arguments, 'home');
    await globe.focus(15);
    expect(calls.last.method, 'focus');
    expect(calls.last.arguments, 15);
    await event('city', {'index': 15, 'roster': 'opponent'});
    expect(globe.city?.name, 'Los Angeles');
    expect(globe.selectedRoster, DraftRoster.opponent);
    expect(globe.atCity, isTrue);
    await event('moving', null);
    expect(globe.moving, isTrue);
    await event('anchors', [
      for (var i = 0; i < 16; i++)
        {'index': i, 'x': 201.25, 'y': 437, 'visible': i == 15},
    ]);
    expect(globe.moving, isFalse);
    expect(globe.anchors.length, 16);
    expect(globe.anchors.where((a) => a.visible).single.index, 15);
    expect(globe.anchors.last.x, 201.25);
    await globe.back();
    expect(calls.last.method, 'back');
    await event('city', {'index': -1, 'roster': null});
    expect(globe.selected, isNull);
    expect(globe.selectedRoster, isNull);
    await expectLater(globe.focus(16), throwsRangeError);
  });

  test('every look control appears once', () {
    expect(
      Section.values.expand((s) => s.effects),
      unorderedEquals(Effect.values),
    );
  });

  Future<GlobeController> mount(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final globe = GlobeController()..displayName = 'Test app';
    addTearDown(globe.dispose);
    await tester.pumpWidget(
      CupertinoApp(
        home: ListenableBuilder(
          listenable: globe,
          builder: (context, _) => GlobeChrome(globe: globe),
        ),
      ),
    );
    return globe;
  }

  testWidgets('the gauge picker works on a small phone and releases its slot', (
    tester,
  ) async {
    final sample = await tester.runAsync(BarSample.load);
    final globe = await mount(tester, const Size(320, 568));
    globe
      ..bars = sample
      ..ready = true;
    Future<void> open() async {
      globe.show(ControlPanel.layers);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Camera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Preview a gauge'));
      await tester.pumpAndSettle();
    }

    await open();
    expect(find.text('Thunder · New Orleans'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(globe.previewModel, isNull);
    expect(globe.panel, ControlPanel.layers);
    await tester.tap(find.text('Preview a gauge'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rain · New Orleans 2.67 in'));
    await tester.pumpAndSettle();
    expect(globe.previewModel, CastModel.rainGauge);
    expect(globe.panel, ControlPanel.hidden);
    await open();
    await tester.tap(find.text('Snow · Buffalo 7.3 in'));
    await tester.pumpAndSettle();
    expect(globe.previewModel, CastModel.snowGauge);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(globe.previewModel, isNull);
    expect(tester.takeException(), isNull);
  });

  test('the review catalog covers each shipped model exactly once', () async {
    final week = await BarSample.load();
    final items = [
      CastModel.mascot,
      for (final shelf in CastShelf.values)
        ...shelf.examples(week).map((row) => row.model),
    ];
    expect(items, unorderedEquals(CastModel.values));
    final catalog = jsonDecode(
      await rootBundle.loadString('assets/cast/motion-catalog.json'),
    ) as Map<String, dynamic>;
    final pieces = catalog['pieces'] as Map<String, dynamic>;
    // Studio may deliver a companion before it has a standalone anchor.
    // Every selectable piece needs both its camera fit and picker artwork.
    for (final item in CastShelf.pieces.examples(week)) {
      expect(pieces, contains(item.model.name));
      final art = await rootBundle.load(item.model.art(points: 34));
      expect(art.lengthInBytes, greaterThan(0));
    }
  });

  testWidgets('the avatar chooser replaces only the review slot', (
    tester,
  ) async {
    final globe = await mount(tester, const Size(320, 568));
    globe.ready = true;
    final before = {...globe.effects};
    globe.show(ControlPanel.layers);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Camera'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Preview an avatar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Preview an avatar'));
    await tester.pumpAndSettle();
    expect(find.text('Polar bear'), findsOneWidget);
    await tester.ensureVisible(find.text('Yeti'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yeti'));
    await tester.pumpAndSettle();
    expect(globe.previewModel, CastModel.yetiAvatar);
    expect(globe.effects, before);
    expect(globe.panel, ControlPanel.hidden);
    globe.show(ControlPanel.layers);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Camera'));
    await tester.pumpAndSettle();
    // PageStorage may restore the scrolled camera list. Pull it to
    // the top before using its first button.
    await tester.drag(find.text('Rendering quality'), const Offset(0, 165));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hide model'));
    await tester.pumpAndSettle();
    expect(globe.previewModel, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the gauge shelf reaches the last action on a small phone', (
    tester,
  ) async {
    final globe = await mount(tester, const Size(320, 568));
    globe.ready = true;
    globe.show(ControlPanel.layers);
    await tester.pumpAndSettle();
    for (final title in [
      'Camera',
      'Snow gauge moves',
      'Yeti checks the gauge',
    ]) {
      await tester.ensureVisible(find.text(title));
      await tester.pumpAndSettle();
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
    }
    expect(globe.previewModel, CastModel.yetiAvatar);
    expect(globe.panel, ControlPanel.hidden);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(320, 568), const Size(1040, 880)]) {
    for (final (reward, model) in const [
      ('Invite ticket', CastModel.inviteTicket),
      ('Fantasy Snowfall title', CastModel.titleGauge),
    ]) {
      testWidgets('preview $reward from Camera at $size', (tester) async {
        final globe = await mount(tester, size);
        globe.ready = true;
        final before = {...globe.effects};
        globe.show(ControlPanel.layers);
        await tester.pumpAndSettle();
        for (final title in ['Camera', 'Preview a reward or prop', reward]) {
          if (title == 'Preview a reward or prop' &&
              find.text(title).evaluate().isEmpty) {
            await tester.dragFrom(
              tester.getCenter(find.text('Play mascot reel')),
              const Offset(0, -160),
            );
            await tester.pumpAndSettle();
          }
          expect(find.text(title), findsOneWidget, reason: title);
          await tester.ensureVisible(find.text(title));
          await tester.pumpAndSettle();
          await tester.tap(find.text(title));
          await tester.pumpAndSettle();
        }
        expect(globe.previewModel, model);
        expect(globe.effects, before);
        expect(globe.panel, ControlPanel.hidden);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('the smallest phone can select the 72nd city preview', (
    tester,
  ) async {
    final globe = await mount(tester, const Size(320, 568));
    globe.ready = true;
    final before = {...globe.effects};
    globe.show(ControlPanel.layers);
    await tester.pumpAndSettle();
    for (final title in ['Camera', 'Preview a city', 'Cincinnati']) {
      await tester.ensureVisible(find.text(title));
      await tester.pumpAndSettle();
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
    }
    expect(globe.previewModel, CastModel.cityCincinnati);
    expect(globe.effects, before);
    expect(globe.panel, ControlPanel.hidden);
    expect(tester.takeException(), isNull);
  });

  test('city models map stable scorer IDs to three row sizes', () {
    for (final city in globeCities) {
      final model = CastModel.forCity(city.id)!;
      expect(model.cityId, city.id);
      expect(model.art(points: 28), 'assets/cast/${model.name}-28.webp');
      expect(model.art(points: 36), 'assets/cast/${model.name}-44.webp');
      expect(model.art(points: 44), 'assets/cast/${model.name}-44.webp');
      expect(model.art(points: 96), 'assets/cast/${model.name}.webp');
    }
    expect(CastModel.forCity('new-orleans'), CastModel.cityNewOrleans);
    expect(CastModel.forCity('kansas-city'), CastModel.cityKansasCity);
    expect(CastModel.forCity('st-louis'), CastModel.cityStLouis);
    expect(CastModel.forCity('san-francisco'), CastModel.citySanFrancisco);
    expect(CastModel.forCity('cheyenne'), CastModel.cityCheyenne);
    expect(CastModel.forCity('jacksonville'), CastModel.cityJacksonville);
    expect(CastModel.forCity('jackson'), isNull);
    expect(CastModel.forCity('../mascot'), isNull);
    expect(CastModel.forCity(''), isNull);
    expect(CastModel.sunAvatar.art(points: 28), 'assets/cast/sunAvatar.webp');
  });

  testWidgets('a city can be previewed without league or weather data', (
    tester,
  ) async {
    final globe = await mount(tester, const Size(320, 568));
    globe.ready = true;
    final before = {...globe.effects};
    globe.show(ControlPanel.layers);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Camera'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Preview a city'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Preview a city'));
    await tester.pumpAndSettle();
    expect(find.text('City objects'), findsOneWidget);
    expect(find.text('New Orleans'), findsOneWidget);
    await tester.ensureVisible(find.text('Seattle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Seattle'));
    await tester.pumpAndSettle();
    expect(globe.previewModel, CastModel.citySeattle);
    expect(globe.effects, before);
    expect(globe.panel, ControlPanel.hidden);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(globe.previewModel, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the mascot reel stays inside the look controls', (tester) async {
    final globe = await mount(tester, const Size(320, 568));
    globe.ready = true;
    final before = {...globe.effects};
    Future<void> toggle(String text) async {
      globe.show(ControlPanel.layers);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Camera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
      expect(globe.panel, ControlPanel.hidden);
      expect(globe.effects, before);
    }

    await toggle('Play mascot reel');
    expect(globe.castPreview, isTrue);
    await toggle('Stop mascot reel');
    expect(globe.castPreview, isFalse);
    await toggle('Play mascot reel');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(globe.castPreview, isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final size in const [
    Size(390, 844),
    Size(320, 568),
    Size(844, 390),
    Size(1280, 800),
  ]) {
    testWidgets('controls at ${size.width} × ${size.height}', (tester) async {
      final globe = await mount(tester, size);
      expect(find.text('Sample US radar'), findsOneWidget);
      await tester.tap(find.byIcon(CupertinoIcons.layers));
      await tester.pumpAndSettle();
      expect(globe.panel, ControlPanel.layers);
      await tester.tap(find.text('Clouds'));
      await tester.pumpAndSettle();
      expect(globe.effects, isNot(contains(Effect.clouds)));
      await tester.tap(find.text('Earth'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dusk'));
      await tester.pumpAndSettle();
      expect(globe.panel, ControlPanel.hidden);
      await tester.tap(find.byIcon(CupertinoIcons.map_pin_ellipse));
      await tester.pumpAndSettle();
      expect(globe.panel, ControlPanel.cities);
      await tester.tap(find.text('Buffalo, NY'));
      await tester.pumpAndSettle();
      expect(globe.panel, ControlPanel.hidden);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'city weather switch distinguishes measured and illustrated detail',
    (tester) async {
      final globe = await mount(tester, const Size(320, 568));
      globe.show(ControlPanel.layers);
      await tester.pumpAndSettle();
      final control = find.text('City weather');
      await tester.scrollUntilVisible(
        control,
        70,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Observed intensity'), findsOneWidget);
      expect(
        find.textContaining('Simulated drops, flakes and bolts'),
        findsOneWidget,
      );
      expect(globe.effects, contains(Effect.cityWeather));
      expect(Effect.cityWeather.moves, isFalse);
      await tester.tap(control);
      await tester.pumpAndSettle();
      expect(globe.effects, isNot(contains(Effect.cityWeather)));
      expect(
        globe.effects,
        containsAll([Effect.lightning, Effect.clouds, Effect.radar]),
      );
      await tester.tap(control);
      await tester.pumpAndSettle();
      expect(globe.effects, contains(Effect.cityWeather));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the dated replay is explicit and stays in look development', (
    tester,
  ) async {
    final globe = await mount(tester, const Size(390, 844));
    globe.ready = true;
    globe.toggle(Effect.cityBars, true);
    globe.show(ControlPanel.layers);
    await tester.pumpAndSettle();
    final replay = find.text('Storm replay');
    await tester.scrollUntilVisible(
      replay,
      90,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(globe.weatherReplay, isFalse);
    expect(find.text('No current station reports'), findsOneWidget);
    await tester.tap(replay);
    await tester.pumpAndSettle();
    expect(globe.weatherReplay, isTrue);
    expect(find.textContaining('Bangor rain'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(globe.weatherReplay, isFalse);
    expect(tester.takeException(), isNull);
  });

  test(
    'only the visible sheet positions weather around a selected city',
    () async {
      final globe = GlobeController();
      const channel = MethodChannel('earth/326');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final offsets = <Object?>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'attach') return {'mode': 'offline'};
        if (call.method == 'offset') offsets.add(call.arguments);
        return null;
      });
      addTearDown(() {
        globe.dispose();
        messenger.setMockMethodCallHandler(channel, null);
      });
      await globe.attach(326);
      globe.centerForControls(Offset.zero);
      globe.center(const Offset(0, -0.16));
      globe.centerForControls(const Offset(0, -0.3));
      globe.center(const Offset(0, -0.2));
      globe.centerForControls(Offset.zero);
      globe.centerForControls(null);
      expect(offsets, [
        [0.0, 0.0],
        [0.0, -0.3],
        [0.0, 0.0],
        [0.0, -0.2],
      ]);
    },
  );

  test('moving a sheet sends two edges and never moves the camera', () async {
    final globe = GlobeController();
    const channel = MethodChannel('earth/327');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'attach') return {'mode': 'offline'};
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    globe.sheetActive(true);
    await globe.attach(327);
    globe.sheetActive(false);
    for (var i = 0; i < 5; i++) {
      globe.sheetActive(true);
    }
    globe.sheetActive(false);
    globe.sheetActive(false);
    globe.dispose();
    globe.sheetActive(true);
    expect(calls.map((call) => call.method), ['sheetActive', 'sheetActive']);
    expect(calls.map((call) => call.arguments), [true, false]);
  });

  test('renderer failures give the requested device message', () async {
    final globe = GlobeController();
    const channel = MethodChannel('earth/325');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'renderer');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    addTearDown(globe.dispose);
    await globe.attach(325);
    expect(await globe.firstFrame, isFalse);
    expect(globe.error, "Couldn't load the globe on this device.");
  });

  testWidgets('cloud relief is optional independently of the IR deck', (
    tester,
  ) async {
    final globe = await mount(tester, const Size(375, 812));
    globe.show(ControlPanel.layers);
    await tester.pumpAndSettle();
    final control = find.text('Fine cloud structure');
    await tester.scrollUntilVisible(
      control,
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(globe.effects, contains(Effect.fineClouds));
    await tester.tap(control);
    await tester.pumpAndSettle();
    expect(globe.effects, isNot(contains(Effect.fineClouds)));
    expect(
      globe.effects,
      containsAll([Effect.clouds, Effect.shadows, Effect.crests]),
    );
    await tester.tap(control);
    await tester.pumpAndSettle();
    expect(globe.effects, contains(Effect.fineClouds));
    expect(tester.takeException(), isNull);
  });

  testWidgets('twilight and sunset can be isolated on a small phone', (
    tester,
  ) async {
    final globe = await mount(tester, const Size(320, 568));
    globe.show(ControlPanel.layers);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Earth'));
    await tester.pumpAndSettle();
    final original = globe.effects.toSet();
    for (final effect in [Effect.twilight, Effect.sunset]) {
      expect(original, contains(effect));
      final control = find.text(effect.label);
      await tester.scrollUntilVisible(
        control,
        110,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(control);
      await tester.pumpAndSettle();
      expect(globe.effects, original.difference({effect}));
      await tester.tap(control);
      await tester.pumpAndSettle();
      expect(globe.effects, original);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'satellite tiles can be disabled while the bundled detail stays on',
    (tester) async {
      final globe = await mount(tester, const Size(393, 852));
      globe.show(ControlPanel.layers);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Earth'));
      await tester.pumpAndSettle();
      expect(globe.effects, contains(Effect.network));
      final control = find.text('Stream satellite detail');
      final scrollable = find.byType(Scrollable).last;
      await tester.scrollUntilVisible(control, 120, scrollable: scrollable);
      await tester.pumpAndSettle();
      await tester.tap(control);
      await tester.pumpAndSettle();
      expect(globe.effects, isNot(contains(Effect.network)));
      expect(globe.effects, contains(Effect.detail));
      final credit = find.textContaining(
        'ASTER GDEM is a product of METI and NASA.',
      );
      await tester.scrollUntilVisible(credit, 120, scrollable: scrollable);
      await tester.pumpAndSettle();
      expect(credit, findsOneWidget);
      expect(find.textContaining(satelliteCredit), findsOneWidget);
      expect(find.textContaining(satelliteLicense), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('streamed exports carry the credit on the frame', (tester) async {
    final globe = await mount(tester, const Size(320, 568));
    globe.mode = 'capture';
    globe.toggle(Effect.network, true);
    await tester.pumpAndSettle();
    expect(find.textContaining('EOxCloudless'), findsOneWidget);
    expect(
      find.textContaining('https://creativecommons.org/licenses/by/4.0/'),
      findsOneWidget,
    );
    globe.toggle(Effect.network, false);
    await tester.pumpAndSettle();
    expect(find.textContaining('EOxCloudless'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(320, 568), Size(393, 852), Size(844, 390)]) {
    testWidgets('quality preserves every layer at $size', (tester) async {
      final globe = await mount(tester, size);
      globe.toggle(Effect.cityBars, true);
      final original = globe.effects.toSet();
      expect(globe.quality, RenderQuality.automatic);
      globe.show(ControlPanel.layers);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Camera'));
      await tester.pumpAndSettle();
      for (final quality in [
        RenderQuality.efficient,
        RenderQuality.full,
        RenderQuality.automatic,
      ]) {
        final control = find.text(quality.label);
        await tester.ensureVisible(control);
        await tester.pumpAndSettle();
        await tester.tap(control);
        await tester.pumpAndSettle();
        expect(globe.quality, quality);
        expect(globe.effects, original);
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('offshore focus changes the status without changing the layers', (
    tester,
  ) async {
    final globe = await mount(tester, const Size(402, 874));
    globe.nearRadar = false;
    globe.closePanel();
    await tester.pump();
    expect(find.text('Sample clouds'), findsOneWidget);
    expect(globe.effects.contains(Effect.radar), isTrue);
    globe.toggle(Effect.wind, true);
    await tester.pump();
    expect(find.text('Sample surface wind'), findsOneWidget);
    for (final e in [Effect.wind, Effect.clouds, Effect.lightning]) {
      globe.toggle(e, false);
    }
    await tester.pump();
    expect(find.text('Outside US view'), findsOneWidget);
  });

  testWidgets('The layer and sample time fit a 320 pt footer', (tester) async {
    final globe = await mount(tester, const Size(320, 568));
    globe.toggle(Effect.clouds, false);
    globe.toggle(Effect.radar, false);
    await tester.pumpAndSettle();
    for (final name in [
      'Recent lightning',
      'Sample · ${globe.observations[WeatherLayer.lightning]!.utc}',
    ]) {
      final title = find.text(name).hitTestable();
      expect(title, findsOneWidget);
      expect(
        tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
        isFalse,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Recent lightning marks map time, data state and simulated flashes',
    (tester) async {
      final globe = await mount(tester, const Size(390, 844));
      globe.toggle(Effect.clouds, false);
      globe.toggle(Effect.radar, false);
      for (final (source, expected) in [
        (SourceState.current, 'Latest · 00:00 UTC'),
        (SourceState.saved, 'Saved · 00:00 UTC'),
        (SourceState.sample, 'Sample · 00:00 UTC'),
      ]) {
        globe.observations[WeatherLayer.lightning] = Observation(
          WeatherLayer.lightning,
          DateTime.utc(2026),
          source,
        );
        globe.closePanel();
        await tester.pumpAndSettle();
        expect(find.text(expected), findsOneWidget);
        expect(find.text('Recent lightning').hitTestable(), findsOneWidget);
        expect(WeatherLayer.lightning.label, 'Recent lightning');
        expect(find.text('Lightning'), findsNothing);
        expect(find.textContaining('Live'), findsNothing);
      }
      await tester.tap(find.byIcon(CupertinoIcons.layers));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ControlSheet),
          matching: find.text('Recent lightning'),
        ),
        findsOneWidget,
      );
      final explanation = find.textContaining(
        'NOAA’s 15-minute density map shows active areas.',
      );
      expect(explanation, findsOneWidget);
      expect(
        tester.widget<Text>(explanation).data,
        contains('Flash times are simulated.'),
      );
      await tester.tap(explanation);
      await tester.pumpAndSettle();
      expect(globe.effects.contains(Effect.lightning), isFalse);
    },
  );

  for (final ready in [false, true]) {
    testWidgets(
      'all six sources fit above the home indicator on iPhone 18 Pro (replay $ready)',
      (tester) async {
        final globe = await mount(tester, const Size(402, 874));
        tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
        if (ready) {
          globe.ready = true;
          globe.toggle(Effect.cityBars, true);
        }
        globe.show(ControlPanel.layers);
        await tester.pumpAndSettle();
        final last = find.byType(CupertinoSwitch).at(5);
        expect(tester.getBottomLeft(last).dy, lessThanOrEqualTo(840.1));
        await tester.tap(last);
        await tester.pumpAndSettle();
        expect(globe.effects.contains(Effect.wind), isTrue);
      },
    );
  }
  testWidgets('saved images and disabled weather are labelled', (tester) async {
    final globe = await mount(tester, const Size(402, 874));
    globe.observations[WeatherLayer.radar] = Observation(
      WeatherLayer.radar,
      DateTime.utc(2026, 1, 1),
      SourceState.saved,
    );
    globe.show(ControlPanel.hidden);
    await tester.pump();
    expect(find.text('Saved US radar'), findsOneWidget);
    for (final effect in Effect.values.where((e) => e.layer != null)) {
      globe.toggle(effect, false);
    }
    await tester.pump();
    expect(find.text('Weather off'), findsOneWidget);
    globe.hideControls();
    await tester.pump();
    expect(find.text('Test app'), findsNothing);
  });
}
