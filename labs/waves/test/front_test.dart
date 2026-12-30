import 'dart:math' as math;
import 'dart:ui';

import 'package:distortion_waves/distortion_waves.dart';
import 'package:distortion_waves/src/front.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const size = Size(393, 852);
  WaveFront sample(WaveType type) => WaveFront(
    style: WaveStyle(type: type),
    size: size,
    scale: 1,
    source: switch (type) {
      WaveType.vertical => const Rect.fromLTWH(24, 770, 345, 58),
      WaveType.horizontal => const Rect.fromLTWH(0, 306, 40, 240),
      WaveType.center => const Rect.fromLTWH(164.5, 220, 64, 64),
    },
    focus: const Offset(82, 495),
  );

  test(
    'the last spark or edge controls duration, including negative linger',
    () {
      expect(const WaveStyle().duration, const Duration(milliseconds: 3620));
      expect(
        const WaveStyle(type: WaveType.center).duration,
        const Duration(milliseconds: 4180),
      );
      expect(
        const WaveStyle(speed: 2).duration,
        const Duration(milliseconds: 1810),
      );
      expect(const WaveStyle(travel: 10).seconds, 6.5);
      expect(const WaveStyle(particleLife: 9).seconds, 9.5);
      expect(const WaveStyle(linger: 1, rimFade: 7).seconds, 8.5);
    },
  );

  // Numeric observations from the public distortion-waves 0.1.0 waveFront,
  // independently evaluated at 393×852. A constant-speed wipe cannot pass.
  test(
    'vertical pull, opening capsule, lens and wipe follow the reference',
    () {
      final f = sample(WaveType.vertical)..sample(.05);
      expect(f.radius, closeTo(68.297656, .001));
      expect(f.gravity, closeTo(7.158147, .001));
      expect(f.launched, isFalse);
      f.sample(.2);
      expect(f.x, 139.25);
      expect(f.y, 799);
      expect(math.atan2(f.sine, f.cosine), closeTo(-.149348, .00001));
      expect(f.radius, closeTo(463.265223, .002));
      expect(f.spine, closeTo(5.882907, .001));
      expect(f.stretch, closeTo(1.354582, .001));
      expect(f.wipe, closeTo(-187.039398, .002));
      expect(f.fineWipe, closeTo(-309.990971, .002));
      expect(f.cleared, isFalse);
      f.sample(.39);
      expect(f.cleared, isTrue);
      expect(f.energy, closeTo(.393954, .001));
      expect(f.rim, .82);
      f.sample(.2);
      expect(f.radius, closeTo(463.265223, .002));
    },
  );

  test('side control rotates the basis and follows the vertical touch', () {
    final f = sample(WaveType.horizontal)..sample(.2);
    expect(f.x, 20);
    expect(f.y, 460.5);
    expect(math.atan2(f.sine, f.cosine), closeTo(1.700171, .00001));
    expect(f.radius, closeTo(401.950602, .002));
  });

  test('the ring ignores tilt and has a held centre', () {
    final f = sample(WaveType.center)..sample(.2);
    expect(f.x, 196.5);
    expect(f.y, 252);
    expect(f.start, 32);
    expect(f.spine, 0);
    expect(f.stretch, 1);
    expect(f.radius, closeTo(501.616145, .002));
    f.sample(1);
    expect(f.energy + f.gravity + f.glow + f.rim, 0);
  });

  test(
    'zero anticipation, pressure, scale and extreme aspect ratios are finite',
    () {
      expect(autoScale(size), 1);
      expect(autoScale(const Size(10, 10)), .6);
      expect(autoScale(const Size(2000, 4000)), 2.2);
      for (final type in WaveType.values) {
        final f = WaveFront(
          style: WaveStyle(type: type, anticipation: 0),
          scale: 1,
          size: const Size(3, 600),
          pressure: 1,
        );
        expect(f.power, 1.5);
        expect(f.depth, 1.6);
        for (final p in [-1.0, 0.0, .5, 1.0, 2.0]) {
          f.sample(p);
          expect(
            f.radius.isFinite && f.spine.isFinite && f.glow.isFinite,
            isTrue,
          );
        }
      }
    },
  );
}
