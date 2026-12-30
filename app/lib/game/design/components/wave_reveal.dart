import 'dart:async';
import 'dart:ui' show FragmentProgram;

import 'package:flutter/widgets.dart';
import 'package:flutter_distortion_waves/flutter_distortion_waves.dart';

import '../colors.dart';
import '../motion.dart';
import '../space.dart';

/// One pass of teal light from the left edge, behind a headline. It is
/// light only: it bends nothing, takes no touch and says nothing to a
/// screen reader, and the text above it stays plain Flutter text.
///
/// The pass starts when [play] is true and the shader is ready. When either
/// comes later than [Motion.waveWait] after the first frame, nothing plays:
/// the reader is already at the number. With Reduce Motion nothing plays.
///
/// The only file of the game that imports the wave package.
class WaveReveal extends StatefulWidget {
  const WaveReveal({super.key, required this.play, this.at, this.onDone});

  /// True once the moment is known to be worth the pass.
  final bool play;

  /// The gallery and the goldens: the pass held at this part of its time,
  /// from 0 to 1.
  final double? at;

  /// The pass ran to its end.
  final VoidCallback? onDone;

  /// How long one pass takes.
  static Duration get time => _style.duration;

  /// Loads the shader before a screen needs it, so that the screen's first
  /// frame does not wait for it. Safe to call again.
  static Future<void> warm() async {
    try {
      await FragmentProgram.fromAsset(
        'packages/flutter_distortion_waves/shaders/wave.frag',
      );
    } on Exception {
      // No shader on this device: the pass does not play.
    }
  }

  @override
  State<WaveReveal> createState() => _WaveRevealState();
}

const _breeze = WavePalette(
  colors: [Ink.accent, Ink.ice, Ink.accent, Ink.accentBright],
  ahead: Ink.ice,
  behind: Ink.accent,
);

/// The study's Monday pass (labs/waves/docs/where.md, number 1): a side
/// sweep with no lens, no blur and no rim, over in 684 ms.
const _style = WaveStyle(
  type: WaveType.horizontal,
  palette: _breeze,
  anticipation: 0.06,
  travel: 1.04,
  pull: 0,
  amplitude: 0,
  aberration: 0.08,
  blur: 0,
  gatherGlow: 0,
  gatherDots: 0,
  lead: 68,
  tail: 168,
  swell: 9,
  strength: 0.46,
  linger: 0,
  rimWidth: 6,
  rimStrength: 0,
  verticalFade: 0.24,
  rimFade: 0.47,
  hairlineOpacity: 0.5,
  hairlineLinger: 0,
  hairlineFade: 0.52,
  particleCount: 20,
  particleLife: 0.58,
  particleSize: 3.2,
  particleSpread: 0.87,
);

class _WaveRevealState extends State<WaveReveal> {
  final _wave = WaveController();
  Timer? _late;
  bool _ready = false, _over = false;

  @override
  void initState() {
    super.initState();
    if (widget.at != null) return;
    _late = Timer(Motion.waveWait, () => _over = true);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await _wave.prepare();
      _ready = true;
      _start();
    });
  }

  @override
  void didUpdateWidget(WaveReveal old) {
    super.didUpdateWidget(old);
    if (widget.play && !old.play) _start();
  }

  void _start() {
    if (!mounted || _over || !_ready || !widget.play) return;
    _over = true;
    _wave.play();
  }

  @override
  void dispose() {
    _late?.cancel();
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: ExcludeSemantics(
        child: DistortionWave(
          controller: _wave,
          style: _style,
          scale: Sizes.waveScale,
          source: Sizes.waveFrom,
          appearance: WaveAppearance.dark,
          capture: false,
          scrub: widget.at,
          onFinish: (_) => widget.onDone?.call(),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}
