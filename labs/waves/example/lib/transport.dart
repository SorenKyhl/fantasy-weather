import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:distortion_waves/distortion_waves.dart';

import 'presets.dart';
import 'result.dart';

class Transport extends StatelessWidget {
  const Transport({
    super.key,
    required this.driver,
    required this.duration,
    required this.onPlay,
    required this.onReturn,
    required this.onSeek,
    required this.playing,
  });

  final WaveController driver;
  final Duration duration;
  final VoidCallback onPlay, onReturn;
  final ValueChanged<double> onSeek;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    Widget control(String name, IconData icon, VoidCallback tap) => Semantics(
      label: name,
      button: true,
      excludeSemantics: true,
      onTap: tap,
      child: CupertinoButton(
        minimumSize: const Size.square(44),
        padding: EdgeInsets.zero,
        onPressed: tap,
        child: Icon(icon, color: paper, size: 21),
      ),
    );
    return Row(
      children: [
        control(
          playing ? 'Pause' : 'Play',
          playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill,
          onPlay,
        ),
        control('Reverse', CupertinoIcons.arrow_uturn_left, onReturn),
        const SizedBox(width: 6),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              String percent(double fraction) =>
                  '${(fraction.clamp(0, 1) * 100).round()}%';
              void scrub(Offset at) => onSeek(
                ((at.dx - 7) / (constraints.maxWidth - 14)).clamp(0, 1),
              );
              return Semantics(
                label: 'Wave progress',
                value: percent(driver.progress),
                increasedValue: percent(driver.progress + .02),
                decreasedValue: percent(driver.progress - .02),
                slider: true,
                onIncrease: () => onSeek((driver.progress + .02).clamp(0, 1)),
                onDecrease: () => onSeek((driver.progress - .02).clamp(0, 1)),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (e) => scrub(e.localPosition),
                  onHorizontalDragUpdate: (e) => scrub(e.localPosition),
                  // A moving playhead must not invalidate the preset gallery.
                  child: RepaintBoundary(
                    child: CustomPaint(
                      size: Size(constraints.maxWidth, 48),
                      painter: _Track(driver),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(width: 14),
        Text(
          '${(duration.inMilliseconds / 1000).toStringAsFixed(2)} s',
          style: type(
            13,
            color: soft,
          ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
        const SizedBox(width: 4),
      ],
    );
  }
}

class _Track extends CustomPainter {
  _Track(this.driver) : super(repaint: driver);
  final WaveController driver;
  final _line = Float32List(4);
  final _pen = Paint()
    ..strokeWidth = 4
    ..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final x = 7 + (size.width - 14) * driver.progress;
    _line[0] = 7;
    _line[1] = _line[3] = y;
    _line[2] = size.width - 7;
    canvas.drawRawPoints(PointMode.lines, _line, _pen..color = stroke);
    _line[2] = x;
    canvas
      ..drawRawPoints(PointMode.lines, _line, _pen..color = teal)
      ..save()
      ..translate(x, y)
      ..drawCircle(Offset.zero, 7, _pen..color = paper)
      ..restore();
  }

  @override
  bool shouldRepaint(_Track oldDelegate) => true;
}
