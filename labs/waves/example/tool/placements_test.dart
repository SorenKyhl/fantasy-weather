// Run explicitly, outside the default test suite. See ../docs/where.md.
// The only inputs are existing PNGs. No game code or assets ship in the package.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:distortion_waves/distortion_waves.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waves_example/study.dart';

const _ice = Color(0xff7fe3f5);
const _rain = Color(0xff5b9dff);
const _snow = WavePalette(
  colors: [_ice, _rain, _ice],
  ahead: _ice,
  behind: _rain,
);
const _heat = WavePalette(
  colors: [Color(0xffff8e6b), Color(0xffffc53d), Color(0xffff8e6b)],
  ahead: Color(0xffffc53d),
  behind: Color(0xffff8e6b),
);

class _Placement {
  const _Placement(
    this.name,
    this.image,
    this.region,
    this.ms,
    this.wave, {
    this.previous,
  });

  final String name, image;
  final Rect region;
  final int ms;
  final Study wave;
  // An empty path reveals a card from navy instead of a previous screenshot.
  final String? previous;
  Size get size =>
      image.startsWith('ux/') ? const Size(390, 844) : const Size(440, 956);
}

const _tabs = 'media/screens/three-tabs';
const _design = 'media/screens/design-system';
const _onboarding = 'ux/onboarding';
// Region in screen coordinates, emitter local to the region, in logical pixels.
const _studies = [
  _Placement(
    '01-monday',
    '$_tabs/24-monday-result.png',
    Rect.fromLTWH(0, 72, 440, 212),
    176,
    monday,
  ),
  _Placement(
    '02-character',
    '$_onboarding/S3-you-character.png',
    Rect.fromLTWH(129, 226, 132, 132),
    82,
    Study(
      Rect.fromLTWH(56, 56, 20, 20),
      lens: true,
      corner: 66,
      strength: .6,
      particles: 0,
      speed: 1.55,
      scale: .49,
    ),
    previous: '$_onboarding/O4-you.png',
  ),
  _Placement(
    '03-landing',
    '$_onboarding/O7-this-week.png',
    Rect.fromLTWH(0, 418, 390, 246),
    150,
    Study(
      Rect.fromLTWH(163, 0, 64, 64),
      palette: _snow,
      scale: .82,
      strength: .38,
      particles: 23,
    ),
  ),
  _Placement(
    '04-buffalo',
    '$_design/after-07-city-mine.png',
    Rect.fromLTWH(20, 768, 400, 98),
    86,
    Study(
      Rect.fromLTWH(245, 29, 26, 28),
      palette: _snow,
      strength: .51,
      particles: 0,
      speed: 1.1,
      scale: .53,
    ),
  ),
  _Placement(
    '05-code',
    '$_onboarding/S6-join-with-a-code.png',
    Rect.fromLTWH(16, 406, 358, 76),
    247,
    Study(
      Rect.fromLTWH(20, 17, 42, 42),
      type: WaveType.horizontal,
      lens: true,
      corner: 20,
      strength: .52,
      particles: 0,
      scale: .56,
    ),
    previous: '',
  ),
  _Placement(
    '06-saved',
    '$_tabs/14-my-cities-best-saved.png',
    Rect.fromLTWH(310, 48, 130, 70),
    95,
    Study(
      Rect.fromLTWH(50, 27, 18, 18),
      strength: .54,
      speed: 1.25,
      particles: 0,
      scale: .36,
      swell: 4,
    ),
  ),
  _Placement(
    '07-list-tabs',
    '$_design/after-20-league.png',
    Rect.fromLTWH(0, 48, 440, 820),
    177,
    Study(
      Rect.fromLTWH(342, 785, 48, 48),
      palette: _snow,
      strength: .37,
      particles: 0,
      scale: 1,
    ),
  ),
  _Placement(
    '08-globe',
    '$_tabs/06-globe-temp.png',
    Rect.fromLTWH(0, 70, 440, 782),
    205,
    Study(
      Rect.fromLTWH(151, 748, 58, 34),
      palette: _heat,
      strength: .44,
      scale: 1.2,
      particles: 17,
    ),
  ),
];

class _Mock extends StatelessWidget {
  const _Mock(this.study, this.after, this.before, this.progress);

  final _Placement study;
  final ui.Image after;
  final ui.Image? before;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final box = study.region;
    Widget scene(ui.Image image) => RawImage(image: image, fit: BoxFit.fill);
    Widget crop(ui.Image image, Rect area) => Stack(
      children: [
        Positioned(
          left: -area.left,
          top: -area.top,
          width: study.size.width,
          height: study.size.height,
          child: scene(image),
        ),
      ],
    );
    const camera = Rect.fromLTWH(221, 318, 48, 48);
    return Stack(
      fit: StackFit.expand,
      children: [
        scene(progress == 0 && before != null ? before! : after),
        Positioned.fromRect(
          rect: box,
          child: study.wave.layer(
            progress: progress,
            from: before == null ? null : crop(before!, box),
            to: study.wave.lens ? crop(after, box) : null,
          ),
        ),
        if (before != null)
          Positioned.fromRect(
            rect: camera,
            child: ClipOval(child: crop(after, camera)),
          ),
      ],
    );
  }
}

void main() {
  const root = String.fromEnvironment('WAVES_STUDY');
  const movie = String.fromEnvironment('WAVES_SEQUENCE');
  if (root.isEmpty) {
    throw StateError('Set WAVES_STUDY as described in ../docs/where.md');
  }
  final output = Directory('$root/media/waves/placements')
    ..createSync(recursive: true);
  Future<ui.Image> read(String path) async {
    final codec = await ui.instantiateImageCodec(
      await File('$root/$path').readAsBytes(),
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  for (final s in _studies) {
    if (movie.isNotEmpty && movie != 'all' && movie != s.name) continue;
    testWidgets(s.name, (tester) async {
      final key = GlobalKey();
      const dpr = 2.0;
      tester.view.devicePixelRatio = dpr;
      tester.view.physicalSize = s.size * dpr;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final after = (await tester.runAsync(() => read(s.image)))!;
      final before = (s.previous ?? '').isEmpty
          ? null
          : await tester.runAsync(() => read(s.previous!));
      final duration = s.wave.style.duration.inMicroseconds / 1000;
      final count = movie.isEmpty ? 1 : (duration * .06).ceil() + 1;
      for (var i = 0; i < count; i++) {
        final ms = movie.isEmpty ? s.ms.toDouble() : i * 1000 / 60;
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: RepaintBoundary(
              key: key,
              child: _Mock(s, after, before, (ms / duration).clamp(0, 1)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final file = movie.isEmpty
            ? '${s.name}.png'
            : '${s.name}/${i.toString().padLeft(3, '0')}.png';
        await tester.runAsync(() async {
          final frame = await boundary.toImage(pixelRatio: dpr);
          final encoded = await frame.toByteData(
            format: ui.ImageByteFormat.png,
          );
          frame.dispose();
          final target = File('${output.path}/$file');
          await target.parent.create(recursive: true);
          await target.writeAsBytes(encoded!.buffer.asUint8List());
        });
      }
      await tester.pumpWidget(const SizedBox.shrink());
      before?.dispose();
      after.dispose();
    });
  }
}
