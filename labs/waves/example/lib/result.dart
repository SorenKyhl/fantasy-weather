import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:distortion_waves/distortion_waves.dart';

import 'presets.dart';

const canvas = Color(0xff0b101a);
const card = Color(0xff212b3c);
const stroke = Color(0xff36435a);
const soft = Color(0xffa5b1c6);
const paper = Color(0xfff5f8ff);
const bright = Color(0xff3be6d2);
const darkInk = Color(0xff0f1522);

TextStyle type(
  double size, {
  Color color = paper,
  FontWeight weight = FontWeight.w600,
  double spacing = 0,
}) => TextStyle(
  fontSize: size,
  fontWeight: weight,
  color: color,
  letterSpacing: spacing,
  height: 1.16,
  decoration: TextDecoration.none,
);

/// Two opaque Flutter widgets with actual type and fine lines so a misplaced
/// lens, fringing or poor texture resolution is easy to spot.
class ResultFace extends StatelessWidget {
  const ResultFace({
    super.key,
    required this.done,
    this.light = false,
    this.direction = WaveType.vertical,
    this.staticButton = false,
  });

  final bool done, light, staticButton;
  final WaveType direction;

  @override
  Widget build(BuildContext context) {
    final ink = light ? darkInk : paper;
    final muted = light ? const Color(0xff53627b) : soft;
    final accent = light ? const Color(0xff007568) : bright;
    final side = direction == WaveType.horizontal;
    final ring = direction == WaveType.center;

    Widget team(String name, String score, Color color) => Expanded(
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              name,
              style: type(15, color: color),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(
            done ? score : '–',
            style: type(19, weight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );

    return ColoredBox(
      color: light ? paper : navy,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final h = size.height;
          final compact = h < 350;
          final inline = compact && !ring && !side;
          final left = side ? 66.0 : 20.0;
          final table = (h * .235).clamp(64.0, 112.0);
          final free = h - table - (side || ring ? 28 : 90);
          final head = ring
              ? h * .245
              : side
              ? free * .3
              : free / 2 - 37;
          return Stack(
            children: [
              if (inline)
                Positioned(
                  left: 20,
                  right: 20,
                  top: 0,
                  height: free,
                  child: Row(
                    children: [
                      _Badge(done: done, light: light, size: 46),
                      const SizedBox(width: 14),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Fisher Hall  ·  Week 4',
                                style: type(13, color: muted),
                              ),
                              Text(
                                done ? 'You won.' : 'Final score',
                                style: type(
                                  26,
                                  color: done ? accent : ink,
                                  weight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (!inline && (!ring || staticButton))
                Positioned(
                  top: head - (compact ? 23 : 32),
                  left: left,
                  right: 20,
                  child: Center(
                    child: _Badge(
                      done: done,
                      light: light,
                      size: compact ? 46 : 64,
                    ),
                  ),
                ),
              if (!inline)
                Positioned(
                  top: head + (compact ? 38 : 45),
                  left: left,
                  right: 20,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      children: [
                        Text(
                          'Fisher Hall  ·  Week 4',
                          style: type(14, color: muted),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          done ? 'You won.' : 'Final score',
                          style: type(
                            compact ? 28 : 36,
                            color: done ? accent : ink,
                            weight: FontWeight.w800,
                            spacing: -1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Positioned(
                left: left,
                right: 20,
                bottom: ring || side ? 28 : 90,
                height: table,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: light ? const Color(0xffe6ecf5) : card,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      children: [
                        team('Lake Effect Mob', '51.0', done ? accent : ink),
                        Container(
                          color: light ? const Color(0xffc8d4e6) : stroke,
                          height: .5,
                        ),
                        team('Dew Point Dynasty', '42.9', muted),
                      ],
                    ),
                  ),
                ),
              ),
              if (staticButton && !side && !ring)
                Positioned.fromRect(
                  rect: launchRect(direction, size),
                  child: ActionPill(done: done),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.done, required this.light, required this.size});
  final bool done, light;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done
            ? teal
            : light
            ? const Color(0xffd2e7f5)
            : const Color(0xff253b52),
        border: Border.all(color: done ? bright : const Color(0x807fe3f5)),
      ),
      child: Icon(
        done ? CupertinoIcons.checkmark_alt : CupertinoIcons.cloud_snow_fill,
        size: size * .57,
        color: done || light ? darkInk : ice,
      ),
    );
  }
}

class ActionPill extends StatelessWidget {
  const ActionPill({super.key, required this.done});
  final bool done;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(999),
      color: teal,
    ),
    child: Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          done ? 'Back to review' : 'Show result',
          style: type(16, color: darkInk, weight: FontWeight.w700),
        ),
      ),
    ),
  );
}

/// The control stays interactive even while the face behind it is a snapshot.
class LiveControl extends StatelessWidget {
  const LiveControl({
    super.key,
    required this.rect,
    required this.direction,
    required this.done,
    required this.light,
    required this.onTap,
  });
  final Rect rect;
  final WaveType direction;
  final bool done, light;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = done ? 'Back to review' : 'Show result';
    return Stack(
      children: [
        Positioned.fromRect(
          rect: rect,
          child: WaveSource(
            child: Semantics(
              label: label,
              button: true,
              excludeSemantics: true,
              onTap: onTap,
              child: CupertinoButton(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                onPressed: onTap,
                child: switch (direction) {
                  WaveType.vertical => ActionPill(done: done),
                  WaveType.horizontal => DecoratedBox(
                    decoration: BoxDecoration(
                      color: teal,
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Center(
                      child: Icon(
                        done
                            ? CupertinoIcons.arrow_left
                            : CupertinoIcons.arrow_right,
                        size: 22,
                        color: darkInk,
                      ),
                    ),
                  ),
                  WaveType.center => _Badge(
                    done: done,
                    light: light,
                    size: rect.shortestSide,
                  ),
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}
