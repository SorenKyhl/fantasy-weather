import 'package:flutter/widgets.dart';
import 'package:flutter_distortion_waves/flutter_distortion_waves.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waves_placement_studies/study.dart';

void main() {
  testWidgets('Monday leaves the action behind it live for the entire sweep', (
    tester,
  ) async {
    final controller = WaveController();
    addTearDown(controller.dispose);
    var taps = 0;
    const action = ValueKey('open');
    const duration = Duration(milliseconds: 684);
    expect(monday.style.duration, duration);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 402,
            height: 212,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  key: action,
                  behavior: HitTestBehavior.opaque,
                  onTap: () => taps++,
                ),
                monday.layer(controller: controller),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final wave = tester.widget<DistortionWave>(find.byType(DistortionWave));
    expect(wave.capture, isFalse);
    expect(wave.reducedMotion, WaveMotion.system);
    controller.play();
    await tester.pump();
    await tester.tap(find.byKey(action));
    await tester.pump(const Duration(milliseconds: 176));
    expect(controller.isAnimating, isTrue);
    await tester.tap(find.byKey(action));
    await tester.pump(const Duration(milliseconds: 508));
    expect(controller.progress, 1);
    expect(controller.isAnimating, isFalse);
    await tester.tap(find.byKey(action));
    expect(taps, 3);
  });
}
