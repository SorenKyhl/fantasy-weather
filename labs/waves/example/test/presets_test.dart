import 'package:distortion_waves/distortion_waves.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waves_example/presets.dart';

// Use wall-clock times rather than fractions of a changing duration. A timing
// regression must move the wave in the golden. Avoid system fonts and timers.
const frames = <Preset, int>{
  Preset.original: 690,
  Preset.ring: 505,
  Preset.side: 645,
  Preset.snow: 155,
  Preset.rain: 315,
  Preset.temp: 260,
};

void main() {
  const size = Size(216, 270);
  for (final preset in Preset.values) {
    final ms = frames[preset]!;
    testWidgets('${preset.name} at ${ms}ms', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final style = preset.style;
      final key = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: RepaintBoundary(
            key: key,
            child: DistortionWave(
              appearance: WaveAppearance.dark,
              style: style,
              scrub: ms * 1000 / style.duration.inMicroseconds,
              cornerRadius: 20,
              source: launchRect(style.type, size),
              revealedContent: const CustomPaint(painter: _Score(true)),
              child: const CustomPaint(painter: _Score(false)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/${preset.name}-${ms}ms.png'),
      );
    });
  }
}

class _Score extends CustomPainter {
  const _Score(this.complete);
  final bool complete;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint();
    void pill(double y, double width, double height, Color color) {
      final rect = Rect.fromLTWH(20, y, width, height);
      final radius = Radius.circular(height / 2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, radius),
        ink..color = color,
      );
    }

    canvas.drawColor(navy, BlendMode.src);
    const center = Offset(108, 66);
    canvas.drawCircle(center, 32, ink..color = complete ? teal : rain);
    canvas.drawCircle(center, 25, ink..color = navy);
    canvas.drawCircle(center, complete ? 13 : 6, ink..color = ice);
    for (var i = 0; i < 3; i++) {
      final y = 123.0 + 20 * i;
      pill(y, 176, 10, const Color(0xff303b4d));
      pill(
        y,
        (complete ? 132.0 : 76.0) - i * 22,
        10,
        const [ice, teal, rain][i],
      );
    }
    pill(198, 176, 52, complete ? ice : teal);
    pill(218, 78, 12, navy);
  }

  @override
  bool shouldRepaint(_Score oldDelegate) => oldDelegate.complete != complete;
}
