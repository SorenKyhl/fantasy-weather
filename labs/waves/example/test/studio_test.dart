import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:distortion_waves/distortion_waves.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waves_example/main.dart';
import 'package:waves_example/presets.dart';
import 'package:waves_example/result.dart';
import 'package:waves_example/settings.dart';
import 'package:waves_example/transport.dart';

void sizeWindow(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

void main() {
  test('all editor knobs round-trip each preset and have valid ranges', () {
    for (final p in Preset.values) {
      final settings = Settings(p);
      final style = settings.style;
      expect(style.look, p.style.look);
      expect(style.type, p.style.type);
      expect(style.palette, p.style.palette);
      for (final knob in Knob.values) {
        final value = knob.read(style);
        expect(value, knob.read(p.style), reason: '$p $knob');
        expect(value, inInclusiveRange(knob.min, knob.max), reason: '$p $knob');
        settings.values[knob] = value == knob.max ? knob.min : knob.max;
        expect(knob.read(settings.style), isNot(value), reason: '$p $knob');
        settings.values[knob] = value;
      }
    }
  });

  test('a custom source remains reachable after the preview shrinks', () {
    final settings = Settings(Preset.side)
      ..bounds = const Rect.fromLTWH(300, 341, 100, 72)
      ..aim = const Offset(378, 360);
    const small = Size(288, 250);
    expect(settings.boundsIn(small), const Rect.fromLTWH(188, 178, 100, 72));
    expect(settings.aimIn(small), const Offset(288, 250));
    expect(settings.boundsIn(const Size(420, 432)), settings.bounds);
  });

  for (final size in const [
    Size(320, 568),
    Size(393, 852),
    Size(402, 874),
    Size(874, 402),
    Size(800, 600),
    Size(1280, 800),
  ]) {
    testWidgets('preview, controls and editor fit $size', (tester) async {
      sizeWindow(tester, size);
      await tester.pumpWidget(const WavesApp());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(Transport), findsOneWidget);
      for (final item in tester.renderObjectList<RenderBox>(
        find.byType(DistortionWave),
      )) {
        expect(item.size.isEmpty, isFalse);
      }
      final both = size.width >= 800 && size.height >= 580;
      if (both) {
        expect(find.text('Presets'), findsOneWidget);
        expect(find.text('Tune'), findsNothing);
      } else {
        await tester.tap(find.text('Tune'));
        await tester.pumpAndSettle();
      }
      for (final group in Group.values) {
        expect(find.text(group.label), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byIcon(CupertinoIcons.chevron_right));
        await tester.pumpAndSettle();
      }
      if (!both) await tester.tap(find.text('Presets'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('rotate and show a keyboard mid-run without losing the clock', (
    tester,
  ) async {
    const portrait = Size(402, 874);
    sizeWindow(tester, portrait);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(const WavesApp());
    await tester.pumpAndSettle();
    final handle = tester.widget<Transport>(find.byType(Transport)).driver;
    await tester.tap(find.byType(ActionPill));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 230));
    final at = handle.progress;
    tester.view.physicalSize = const Size(874, 402);
    await tester.pump();
    expect(handle.progress, closeTo(at, .001));
    expect(handle.isAnimating, isTrue);
    tester.view.physicalSize = portrait;
    await tester.pump();
    await tester.tap(find.text('Tune'));
    await tester.pump();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pump();
    expect(handle.isAnimating, isFalse);
    final held = handle.progress;
    await tester.pump(const Duration(seconds: 6));
    expect(handle.progress, held);
    tester.view.resetViewInsets();
    await tester.pump();
    await tester.pump();
    expect(handle.isAnimating, isTrue);
    await tester.pumpAndSettle();
    expect(handle.progress, 1);
  });

  testWidgets('tap, pause, scrub, reverse and switch presets', (tester) async {
    sizeWindow(tester, const Size(402, 874));
    await tester.pumpWidget(const WavesApp());
    await tester.pumpAndSettle();
    final handle = tester.widget<Transport>(find.byType(Transport)).driver;
    await tester.tap(find.byType(ActionPill));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 240));
    expect(handle.isAnimating, isTrue);
    await tester.tap(find.byIcon(CupertinoIcons.pause_fill));
    await tester.pumpAndSettle();
    final held = handle.progress;
    await tester.pump(const Duration(seconds: 2));
    expect(handle.progress, held);
    expect(handle.isAnimating, isFalse);
    final track = find.bySemanticsLabel('Wave progress');
    await tester.tapAt(tester.getCenter(track));
    await tester.pumpAndSettle();
    expect(handle.progress, closeTo(.5, .02));
    await tester.tap(find.byIcon(CupertinoIcons.arrow_uturn_left));
    await tester.pumpAndSettle();
    expect(handle.progress, 0);
    for (final p in Preset.values) {
      await tester.ensureVisible(find.text(p.label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(p.label));
      await tester.pumpAndSettle();
      expect(handle.progress, p.preview);
      expect(tester.takeException(), isNull);
    }
  });
}
