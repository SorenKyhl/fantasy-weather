import 'dart:ui' as ui;

import 'package:distortion_waves/distortion_waves.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget scene({
  WaveController? controller,
  double? scrub,
  bool? revealed,
  ValueChanged<bool>? onFinish,
  ValueChanged<double>? onLaunch,
  WaveMotion motion = WaveMotion.system,
  bool visible = true,
  bool enabled = true,
  bool offstage = false,
  Widget? overlay,
  Rect? source,
  Offset? focus,
  WaveCapture? captureImage,
  bool capture = true,
  bool pressure = false,
  bool prewarm = true,
  bool recapture = true,
  WaveLive live = WaveLive.changes,
  Widget? child,
  Widget? next,
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: Center(
    child: SizedBox(
      width: 320,
      height: 384,
      child: Offstage(
        offstage: offstage,
        child: TickerMode(
          enabled: enabled,
          child: DistortionWave(
            controller: controller,
            source: source,
            focus: focus,
            capture: capture,
            pressure: pressure,
            prewarm: prewarm,
            recapture: recapture,
            live: live,
            captureImage: captureImage,
            scrub: scrub,
            revealed: revealed,
            visible: visible,
            reducedMotion: motion,
            appearance: WaveAppearance.dark,
            cornerRadius: 28,
            onFinish: onFinish,
            onLaunch: onLaunch,
            overlay: overlay,
            revealedContent: next ?? const ColoredBox(color: Color(0xff174a4a)),
            child: child ?? const ColoredBox(color: Color(0xff18202f)),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('a colour-only strip can fade out without a separate mask', (
    tester,
  ) async {
    final key = GlobalKey();
    Future<List<int>> alphaByRow(double fade) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RepaintBoundary(
              key: key,
              child: SizedBox(
                width: 240,
                height: 120,
                child: DistortionWave(
                  capture: false,
                  appearance: WaveAppearance.dark,
                  style: WaveStyle(
                    type: WaveType.horizontal,
                    particleCount: 0,
                    verticalFade: fade,
                  ),
                  scrub: .2,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      return (await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = (await image.toByteData())!;
        final rows = List<int>.filled(image.height, 0);
        for (var y = 0; y < image.height; y++) {
          for (var x = 0; x < image.width; x++) {
            rows[y] += data.getUint8(4 * (y * image.width + x) + 3);
          }
        }
        image.dispose();
        return rows;
      }))!;
    }

    final plain = await alphaByRow(0);
    final faded = await alphaByRow(.25);
    expect(plain[60], greaterThan(0));
    expect(faded[60], plain[60]);
    expect(faded.first, lessThan(plain.first / 10));
    expect(faded.last, lessThan(plain.last / 10));
  });

  testWidgets('a replacement can reuse the controller in the same frame', (
    tester,
  ) async {
    final c = WaveController();
    addTearDown(c.dispose);
    await tester.pumpWidget(scene(controller: c));
    await tester.pumpAndSettle();
    c.play();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(c.progress, greaterThan(0));
    await tester.pumpWidget(IgnorePointer(child: scene(controller: c)));
    await tester.pumpAndSettle();
    expect(c.progress, 0);
    c.play();
    await tester.pump();
    expect(c.isAnimating, isTrue);
    await tester.pumpAndSettle();
    expect(c.progress, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(c.progress, 0);
  });

  testWidgets('moving a keyed surface reconnects its existing controller', (
    tester,
  ) async {
    final c = WaveController();
    addTearDown(c.dispose);
    final keyed = KeyedSubtree(
      key: GlobalKey(),
      child: scene(controller: c),
    );
    await tester.pumpWidget(keyed);
    await tester.pumpAndSettle();
    c.play();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    final before = c.progress;
    expect(before, greaterThan(0));
    await tester.pumpWidget(IgnorePointer(child: keyed));
    expect(c.progress, before);
    await tester.pumpAndSettle();
    expect(c.progress, 1);
  });

  testWidgets('play, launch, finish, return, reset', (tester) async {
    final controller = WaveController();
    final events = <Object>[];
    await tester.pumpWidget(
      scene(controller: controller, onFinish: events.add, onLaunch: events.add),
    );
    await tester.pumpAndSettle();
    controller.play(pressure: .5);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(events, isEmpty);
    expect(controller.progress, closeTo(.4 / 3.62, .0001));
    await tester.pump(const Duration(milliseconds: 150));
    expect(events, [.5]);
    await tester.pump(const Duration(seconds: 4));
    expect(events, [.5, true]);
    expect(controller.isAnimating, isFalse);
    controller.reverse();
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(events, [.5, true, false]);
    controller.play();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    controller.reset();
    expect(controller.progress, 0);
    await tester.pumpAndSettle();
    expect(events, [.5, true, false]);
  });
  testWidgets('only the destination reached after a reversal finishes', (
    tester,
  ) async {
    final c = WaveController();
    final ends = <bool>[];
    Widget page(bool shown) =>
        scene(controller: c, revealed: shown, onFinish: ends.add);
    await tester.pumpWidget(page(false));
    await tester.pumpAndSettle();
    await tester.pumpWidget(page(true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    final turn = c.progress;
    expect(turn, closeTo(.8 / 3.62, .001));
    await tester.pumpWidget(page(false));
    await tester.pump();
    expect(c.progress, turn);
    await tester.pump(const Duration(milliseconds: 100));
    expect(c.progress, lessThan(turn));
    await tester.pump(const Duration(milliseconds: 2500));
    expect(ends, [false]);
  });

  for (final cause in [
    'visibility',
    'ticker mode',
    'offstage',
    'opacity',
    'app',
  ]) {
    testWidgets('pauses without catching up after $cause', (tester) async {
      final c = WaveController();
      Widget page({bool hidden = false}) => Opacity(
        opacity: hidden && cause == 'opacity' ? 0 : 1,
        child: scene(
          controller: c,
          visible: !hidden || cause != 'visibility',
          enabled: !hidden || cause != 'ticker mode',
          offstage: hidden && cause == 'offstage',
        ),
      );
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      c.play();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      if (cause == 'app') {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
      }
      await tester.pumpWidget(page(hidden: true));
      final frozen = c.progress;
      expect(c.isAnimating, isFalse);
      await tester.pump(const Duration(seconds: 6));
      expect(c.progress, frozen);
      if (cause == 'app') {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      }
      await tester.pumpWidget(page());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(c.progress, closeTo(frozen + .1 / 3.62, .001));
      c.reset();
    });
  }

  testWidgets('a translated layer pauses without rebuilding its child', (
    tester,
  ) async {
    final controller = WaveController();
    final view = scene(controller: controller);
    Widget translated(double x) =>
        Transform.translate(offset: Offset(x, 0), child: view);
    await tester.pumpWidget(translated(0));
    await tester.pumpAndSettle();
    controller.play();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.isAnimating, isTrue);
    await tester.pumpWidget(translated(2000));
    expect(controller.isAnimating, isFalse);
    await tester.pumpWidget(translated(0));
    expect(controller.isAnimating, isTrue);
    controller.reset();
  });

  testWidgets('scrolling the entire box outside a viewport suspends it', (
    tester,
  ) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final c = WaveController();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SingleChildScrollView(
          controller: scroll,
          child: Column(
            children: [
              scene(controller: c),
              const SizedBox(height: 1100),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    c.play();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    scroll.jumpTo(600);
    await tester.pump();
    expect(c.isAnimating, isFalse);
    scroll.jumpTo(0);
    await tester.pump();
    expect(c.isAnimating, isTrue);
    c.reset();
  });

  testWidgets(
    'manual and system reduced motion both give a short linear fade',
    (tester) async {
      for (final mode in [WaveMotion.always, WaveMotion.system]) {
        final c = WaveController();
        var count = 0;
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(disableAnimations: mode == WaveMotion.system),
            child: scene(
              controller: c,
              motion: mode,
              captureImage: (_, _, _) {
                count += 1;
                throw StateError('No picture is needed for a fade');
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        c.play();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(c.progress, .5);
        await tester.pump(const Duration(milliseconds: 150));
        expect(c.progress, 1);
        expect(count, 0);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  testWidgets('held frames are still, release continues towards the target', (
    tester,
  ) async {
    final c = WaveController();
    await tester.pumpWidget(scene(controller: c, scrub: .24, revealed: true));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(c.progress, .24);
    expect(c.isAnimating, isFalse);
    await tester.pumpWidget(scene(controller: c, revealed: true));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(c.progress, greaterThan(.24));
    await tester.pump(const Duration(seconds: 3));
    expect(c.progress, 1);
  });

  testWidgets('a tap hits only the visible face, sharp overlay stays live', (
    tester,
  ) async {
    final c = WaveController();
    final actions = <String>[];
    Widget button(String label) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => actions.add(label),
      child: const SizedBox.expand(),
    );
    await tester.pumpWidget(
      scene(
        controller: c,
        child: button('first'),
        next: button('second'),
        overlay: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            width: 280,
            height: 56,
            child: WaveSource(child: button('overlay')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DistortionWave));
    c.play();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 630));
    await tester.tap(find.byType(WaveSource));
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.byType(DistortionWave));
    expect(actions, ['first', 'overlay', 'second']);
    await tester.pumpAndSettle();
  });

  testWidgets(
    'touch and mouse aim produce the same pixels as an explicit rect and focus',
    (tester) async {
      final c = WaveController();
      final boundary = GlobalKey();
      const rect = Rect.fromLTWH(20, 308, 280, 56);
      const aim = Offset(254, 334);
      Future<List<int>> render({ui.PointerDeviceKind? pointer}) async {
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: scene(
              controller: c,
              overlay: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: WaveSource(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: c.play,
                      child: const SizedBox(width: 280, height: 56),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (pointer != null) {
          await tester.tapAt(
            tester.getTopLeft(find.byType(DistortionWave)) + aim,
            kind: pointer,
          );
        } else {
          c.play(source: rect, focus: aim);
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
        final bytes = await tester.runAsync(() async {
          final box =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await box.toImage();
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          return data!.buffer.asUint8List();
        });
        c.reset();
        await tester.pumpWidget(const SizedBox.shrink());
        return bytes!;
      }

      final expected = await render();
      expect(await render(pointer: ui.PointerDeviceKind.touch), expected);
      expect(await render(pointer: ui.PointerDeviceKind.mouse), expected);
    },
  );

  testWidgets(
    'one full 120 Hz timeline uses two captures and no further layouts',
    (tester) async {
      var captures = 0;
      var layouts = 0;
      final c = WaveController();
      await tester.pumpWidget(
        scene(
          controller: c,
          captureImage: (second, size, ratio) {
            captures++;
            final recorder = ui.PictureRecorder();
            ui.Canvas(recorder).drawColor(
              Color(second ? 0xff00ceb8 : 0xff18202f),
              ui.BlendMode.src,
            );
            final picture = recorder.endRecording();
            final image = picture.toImageSync(64, 64);
            picture.dispose();
            return image;
          },
          child: LayoutBuilder(
            builder: (context, constraints) {
              layouts++;
              return const SizedBox.expand();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      c.play();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(captures, 2);
      final count = layouts;
      // 432 steps = 3.6 s. Distribute rounding instead of accumulating drift.
      // This drives the timeline. Real frame costs need the device benchmark.
      var us = 0;
      for (var i = 1; i <= 432; i++) {
        final next = (i * 1e6 / 120).round();
        await tester.pump(Duration(microseconds: next - us));
        us = next;
        expect(c.progress, closeTo((20000 + us) / 3620000, .00001));
      }
      expect(c.isAnimating, isFalse);
      expect(captures, 2);
      expect(layouts, count);
      c.reset();
    },
  );

  testWidgets('hold strength follows a press and adapts only on that wave', (
    tester,
  ) async {
    final controller = WaveController();
    final measured = <double>[];
    await tester.pumpWidget(
      scene(
        controller: controller,
        pressure: true,
        onLaunch: measured.add,
        overlay: WaveSource(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: controller.play,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final ms in [110, 310, 310, 30]) {
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(WaveSource)),
      );
      await gesture.up(timeStamp: Duration(milliseconds: ms));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      controller.reset();
    }
    expect(measured.first, closeTo(.5, .001));
    expect(measured[1], greaterThan(.9));
    expect(measured[2], lessThan(measured[1]));
    expect(measured[3], lessThan(.1));
  });

  testWidgets('an explicit firm press lengthens only the gather', (
    tester,
  ) async {
    final controller = WaveController();
    final values = <double>[];
    await tester.pumpWidget(
      scene(controller: controller, onLaunch: values.add),
    );
    await tester.pumpAndSettle();
    controller.play(pressure: 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(values, isEmpty);
    await tester.pump(const Duration(milliseconds: 110));
    expect(values, [1]);
    expect(controller.progress, closeTo(.51 / 3.62, .0001));
    await tester.pump(const Duration(milliseconds: 3110));
    expect(controller.progress, 1);
  });

  testWidgets('a held post-clearance frame exposes the second face to input', (
    tester,
  ) async {
    final tapped = <bool>[];
    Widget face(bool second) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => tapped.add(second),
      child: Semantics(
        label: second ? 'Result' : 'Review',
        child: const SizedBox.expand(),
      ),
    );
    await tester.pumpWidget(
      scene(scrub: .46, child: face(false), next: face(true)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DistortionWave));
    expect(tapped, [true]);
    expect(find.semantics.byLabel('Result'), findsOne);
    expect(find.semantics.byLabel('Review'), findsNothing);
  });

  testWidgets('scrubbing notifies a listening ancestor safely after build', (
    tester,
  ) async {
    final controller = WaveController();
    Widget page(double at) => ListenableBuilder(
      listenable: controller,
      builder: (context, child) => scene(controller: controller, scrub: at),
    );
    await tester.pumpWidget(page(.2));
    await tester.pumpWidget(page(.7));
    await tester.pumpAndSettle();
    expect(controller.progress, .7);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a platform-only layer falls back to a usable 300 ms fade', (
    tester,
  ) async {
    final controller = WaveController();
    await tester.pumpWidget(
      scene(controller: controller, child: const _PlatformBox()),
    );
    await tester.pumpAndSettle();
    controller.play();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(controller.progress, closeTo(.5, .001));
    await tester.pump(const Duration(milliseconds: 150));
    expect(controller.progress, 1);
  });

  for (final mode in WaveLive.values) {
    testWidgets('snapshot reuse and explicit refresh with ${mode.name}', (
      tester,
    ) async {
      final controller = WaveController();
      var count = 0;
      ui.Image capture(bool second, Size size, double ratio) {
        count++;
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder);
        final pic = recorder.endRecording();
        final image = pic.toImageSync(32, 32);
        pic.dispose();
        return image;
      }

      Widget page(Color color) => scene(
        controller: controller,
        captureImage: capture,
        live: mode,
        prewarm: false,
        recapture: false,
        child: RepaintBoundary(child: ColoredBox(color: color)),
      );
      await tester.pumpWidget(page(const Color(0xff000000)));
      await tester.pumpAndSettle();
      expect(count, 0);
      final ready = controller.prepare();
      await tester.pumpAndSettle();
      await ready;
      expect(count, 2);
      controller.play();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      final initial = count;
      await tester.pump(const Duration(milliseconds: 100));
      expect(count, initial + (mode == WaveLive.animations ? 2 : 0));
      final prior = count;
      await tester.pumpWidget(page(const Color(0xff2193ce)));
      expect(count, prior + (mode == WaveLive.frozen ? 0 : 2));
      controller.reset();
    });
  }
}

// A test layer that declares the same rasterization limitation as a
// platform view. No native plugin or platform channel is needed.
class _PlatformBox extends LeafRenderObjectWidget {
  const _PlatformBox();

  @override
  RenderObject createRenderObject(BuildContext context) => _ExternalBox();
}

class _ExternalBox extends RenderBox {
  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void performLayout() => size = constraints.biggest;

  @override
  void paint(PaintingContext context, Offset offset) =>
      context.addLayer(_ExternalLayer());
}

class _ExternalLayer extends OffsetLayer {
  @override
  bool supportsRasterization() => false;
}
