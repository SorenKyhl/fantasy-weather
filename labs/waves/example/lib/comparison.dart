import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:distortion_waves/distortion_waves.dart';
import 'package:flutter/services.dart';

import 'presets.dart';
import 'result.dart';

/// Fixed geometry for recording both renderers with identical input pixels.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  runApp(
    const CupertinoApp(
      debugShowCheckedModeBanner: false,
      theme: CupertinoThemeData(brightness: Brightness.dark),
      home: _Comparison(),
    ),
  );
}

class _Comparison extends StatefulWidget {
  const _Comparison();

  @override
  State<_Comparison> createState() => _ComparisonState();
}

class _ComparisonState extends State<_Comparison> {
  static const size = Size(336, 400);
  static const stops = [0.0, .1, .17, .20, .28, .40, .55, .75, 1.0];
  final controller = WaveController();
  double? held = 0;
  WaveType direction = WaveType.vertical;
  bool flat = false;
  bool shown = false;

  void _hold(double position, {bool input = false}) {
    setState(() {
      held = position;
      flat = input;
      shown = position >= .5;
    });
  }

  void _play() {
    setState(() {
      held = null;
      flat = false;
      shown = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) controller.play();
    });
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: canvas,
    child: Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: size.width,
          height: 632,
          child: Column(
            children: [
              SizedBox(
                height: 72,
                child: Center(
                  child: CupertinoSlidingSegmentedControl<WaveType>(
                    groupValue: direction,
                    backgroundColor: navy,
                    thumbColor: stroke,
                    children: {
                      for (final item in WaveType.values)
                        item: SizedBox(
                          height: 44,
                          width: 110,
                          child: Center(
                            child: Text(switch (item) {
                              WaveType.vertical => 'Vertical',
                              WaveType.horizontal => 'Horizontal',
                              WaveType.center => 'Center',
                            }, style: type(15)),
                          ),
                        ),
                    },
                    onValueChanged: (value) {
                      if (value == null) return;
                      direction = value;
                      _hold(0);
                    },
                  ),
                ),
              ),
              SizedBox.fromSize(
                size: size,
                child: DistortionWave(
                  style: WaveStyle(type: direction),
                  source: launchRect(direction, size),
                  appearance: WaveAppearance.dark,
                  cornerRadius: flat ? 0 : 32,
                  controller: controller,
                  scrub: held,
                  revealed: shown,
                  reducedMotion: WaveMotion.never,
                  revealedContent: const ResultFace(
                    done: true,
                    staticButton: true,
                  ),
                  child: const ResultFace(done: false, staticButton: true),
                ),
              ),
              const SizedBox(height: 8),
              for (var row = 0; row < 2; row++)
                SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      for (var i = 5 * row; i < 5 * row + 5; i++)
                        Expanded(
                          child: CupertinoButton(
                            padding: EdgeInsets.zero,
                            onPressed: i == 9 ? _play : () => _hold(stops[i]),
                            child: Text(
                              i == 9 ? 'Play' : '${(100 * stops[i]).round()}%',
                              style: type(
                                14,
                                color: i == 9 || held == stops[i]
                                    ? bright
                                    : soft,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final state in [0.0, 1.0])
                    CupertinoButton(
                      padding: EdgeInsets.zero,
                      onPressed: () => _hold(state, input: true),
                      child: Text(
                        state == 0 ? 'Input A' : 'Input B',
                        style: type(15),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
