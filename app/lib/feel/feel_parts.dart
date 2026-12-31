import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';

import '../game/design/design.dart';
import 'feel_fx.dart';
import 'feel_look.dart';
import 'feel_sound.dart';

/// Which of a screen's actions a button is.
enum FeelRank { first, second, reward }

/// The lab's button. It has a depth that its look decides, it goes down
/// under a finger at once, and it comes back past its place. Down gives
/// a tick and a soft click. Up, with the finger still on it, gives the
/// firm tap, the pop, and the action.
class FeelButton extends StatefulWidget {
  const FeelButton(
    this.text, {
    super.key,
    required this.look,
    required this.onTap,
    this.rank = FeelRank.first,
    this.height = 58,
    this.wide = true,
    this.down,
  });

  final String text;
  final FeelLook look;

  /// Null turns the button off: it stays down and dim.
  final VoidCallback? onTap;
  final FeelRank rank;
  final double height;
  final bool wide;

  /// A moment may hold the button down itself, 0 to 1, to show a press
  /// that no finger makes.
  final double? down;

  @override
  State<FeelButton> createState() => _FeelButtonState();
}

class _FeelButtonState extends State<FeelButton>
    with SingleTickerProviderStateMixin {
  // Down in 70 ms, back in 260 ms past its place: a press is at once, and
  // the release is the part with a character.
  late final _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 70),
    reverseDuration: const Duration(milliseconds: 260),
  );
  bool _inside = false;
  Offset _from = Offset.zero;

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent event) {
    if (widget.onTap == null) return;
    _inside = true;
    _from = event.position;
    Haptics.play(Haptic.select);
    FeelSound.play(Sfx.tap);
    _press.forward();
  }

  void _up(PointerUpEvent event) {
    if (!_inside) return;
    _inside = false;
    _press.reverse();
    final box = context.findRenderObject()! as RenderBox;
    if (!box.size.contains(box.globalToLocal(event.position))) return;
    Haptics.play(Haptic.confirm);
    FeelSound.play(Sfx.press);
    widget.onTap?.call();
  }

  void _cancel() {
    _inside = false;
    _press.reverse();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: _down,
    onPointerUp: _up,
    // A finger that moves is a drag of the list, not a press.
    onPointerMove: (event) {
      if (_inside && (event.position - _from).distance > 12) _cancel();
    },
    onPointerCancel: (_) => _cancel(),
    child: AnimatedBuilder(
      animation: _press,
      builder: (context, _) {
        final forward =
            _press.status == AnimationStatus.forward ||
            _press.status == AnimationStatus.completed;
        final own = forward
            ? Curves.easeOut.transform(_press.value)
            // The way back goes past the rest place, then settles.
            : 1 - Fx.overshoot.transform(1 - _press.value);
        return _ButtonFace(
          widget: widget,
          down: widget.onTap == null ? 1 : (widget.down ?? own),
        );
      },
    ),
  );
}

class _ButtonFace extends StatelessWidget {
  const _ButtonFace({required this.widget, required this.down});

  final FeelButton widget;
  final double down;

  @override
  Widget build(BuildContext context) {
    final look = widget.look;
    final off = widget.onTap == null;
    final (face, top, lip, ink) = switch (widget.rank) {
      FeelRank.first => (
        look.accent,
        look.accentTop,
        look.accentLip,
        look.accentInk,
      ),
      FeelRank.second => (
        look.second,
        look.second,
        look.secondLip,
        look.depth == FeelDepth.sticker ? look.outline : look.ink,
      ),
      FeelRank.reward => (
        look.reward,
        look.reward,
        look.rewardLip,
        const Color(0xff2a1c00),
      ),
    };
    final radius = BorderRadius.circular(look.radius);
    final label = Text(
      widget.text,
      maxLines: 1,
      style: FeelType.button(look).copyWith(color: ink),
    );
    final Widget body;
    switch (look.depth) {
      case FeelDepth.slab:
        // A slab on a lip. The slab goes down into the lip, and its
        // shadow on the ground gets shorter with it.
        final travel = look.travel * down;
        body = Stack(
          children: [
            Positioned.fill(
              top: look.travel,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: lip,
                  borderRadius: radius,
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0x66000000),
                      blurRadius: 14 - 8 * down,
                      offset: Offset(0, 8 - 5 * down),
                    ),
                  ],
                ),
              ),
            ),
            Positioned.fill(
              top: travel,
              bottom: look.travel - travel,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [top, face],
                    stops: const [0, 0.55],
                  ),
                ),
                // The light on the slab's top edge.
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    border: const Border(
                      top: BorderSide(color: Color(0x73ffffff), width: 2),
                    ),
                  ),
                  child: Center(child: label),
                ),
              ),
            ),
          ],
        );
      case FeelDepth.glow:
        // Glass that lights up: the glow grows and the part gets a
        // little smaller.
        body = Transform.scale(
          scale: 1 - 0.04 * down,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: widget.rank == FeelRank.second
                  ? null
                  : LinearGradient(colors: [top, face]),
              color: widget.rank == FeelRank.second ? face : null,
              border: Border.all(
                color: widget.rank == FeelRank.second
                    ? look.outline
                    : const Color(0x8cffffff),
              ),
              boxShadow: [
                if (widget.rank != FeelRank.second)
                  BoxShadow(
                    color: lip.withValues(alpha: 0.45 + 0.35 * down),
                    blurRadius: 22 + 14 * down,
                  ),
              ],
            ),
            child: Center(child: label),
          ),
        );
      case FeelDepth.sticker:
        // A sticker over its hard shadow: the press puts it on the
        // shadow.
        final travel = look.travel * down;
        body = Stack(
          children: [
            Positioned.fill(
              top: look.travel,
              child: DecoratedBox(
                decoration: BoxDecoration(color: lip, borderRadius: radius),
              ),
            ),
            Positioned.fill(
              top: travel,
              bottom: look.travel - travel,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: face,
                  borderRadius: radius,
                  border: Border.all(color: look.outline, width: 2.5),
                ),
                child: Center(child: label),
              ),
            ),
          ],
        );
    }
    return Opacity(
      opacity: off ? 0.45 : 1,
      child: SizedBox(
        height: widget.height,
        // Narrow, the button is as wide as its words and some room.
        width: widget.wide
            ? double.infinity
            : (TextPainter(
                    text: TextSpan(text: widget.text, style: label.style),
                    textDirection: TextDirection.ltr,
                    textScaler: MediaQuery.textScalerOf(context),
                  )..layout()).width +
                  36,
        child: body,
      ),
    );
  }
}

/// The lab's surface. Raised, it is a plate that things stand on. As a
/// [well] it is set into the surface under it and holds what is told:
/// a list, a count, a place for a toy.
class FeelPanel extends StatelessWidget {
  const FeelPanel({
    super.key,
    required this.look,
    required this.child,
    this.well = false,
    this.padding = const EdgeInsets.all(14),
    this.radius,
    this.tint,
    this.sheet = false,
  });

  final FeelLook look;
  final Widget child;
  final bool well;
  final EdgeInsets padding;
  final double? radius;

  /// A colour in place of the look's plate: a picked row, a weather type.
  final Color? tint;

  /// The foot of a screen: round only at its top, on the look's ground.
  final bool sheet;

  @override
  Widget build(BuildContext context) {
    final r = Radius.circular(radius ?? look.radius);
    final corners = sheet
        ? BorderRadius.vertical(top: Radius.circular(look.radius + 10))
        : BorderRadius.all(r);
    final fill =
        tint ?? (sheet ? look.ground : (well ? look.well : look.plate));
    final inside = Padding(padding: padding, child: child);
    switch (look.depth) {
      case FeelDepth.slab:
        return DecoratedBox(
          decoration: BoxDecoration(
            color: well ? fill : look.plateLip,
            borderRadius: corners,
            boxShadow: well || sheet
                ? null
                : const [
                    BoxShadow(
                      color: Color(0x59000000),
                      blurRadius: 12,
                      offset: Offset(0, 6),
                    ),
                  ],
          ),
          child: well
              // A tray: shade under its top edge, and a thin light line
              // round it.
              ? DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: corners,
                    border: Border.all(color: const Color(0x12ffffff)),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x73000000), Color(0x00000000)],
                      stops: [0, 0.16],
                    ),
                  ),
                  child: inside,
                )
              // A plate: its face over a 4-point lip, light on its top.
              : Padding(
                  padding: EdgeInsets.only(bottom: sheet ? 0 : 4),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: fill,
                      borderRadius: corners,
                      border: const Border(
                        top: BorderSide(color: Color(0x24ffffff), width: 2),
                      ),
                    ),
                    child: inside,
                  ),
                ),
        );
      case FeelDepth.glow:
        return ClipRRect(
          borderRadius: corners,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: corners,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color.alphaBlend(const Color(0x14ffffff), fill),
                    fill,
                  ],
                  stops: const [0, 0.4],
                ),
                border: Border.all(
                  color: well ? const Color(0x1fffffff) : look.outline,
                ),
              ),
              child: inside,
            ),
          ),
        );
      case FeelDepth.sticker:
        return Padding(
          padding: EdgeInsets.only(bottom: well || sheet ? 0 : 5),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: fill,
              borderRadius: corners,
              border: Border.all(color: look.outline, width: 2.5),
              boxShadow: well || sheet
                  ? null
                  : [
                      BoxShadow(
                        color: look.outline,
                        offset: const Offset(0, 5),
                      ),
                    ],
            ),
            child: inside,
          ),
        );
    }
  }
}

/// A headline in capitals, one line for each entry, the last in the
/// accent. The toy box sets it on a dark edge, the glass gives it a glow,
/// the sticker an outline.
class FeelTitle extends StatelessWidget {
  const FeelTitle(
    this.lines, {
    super.key,
    required this.look,
    this.size = 40,
    this.center = false,
    this.gold = false,
    this.color,
  });

  final List<String> lines;

  /// One colour for every line, where a moment sets each line by itself.
  final Color? color;
  final FeelLook look;
  final double size;
  final bool center;

  /// The last line in the reward colour, for a win.
  final bool gold;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: center
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start,
    children: [
      for (final (i, line) in lines.indexed)
        _line(
          line.toUpperCase(),
          color ??
              (i == lines.length - 1
                  ? (gold ? look.reward : look.accentTop)
                  : look.ink),
        ),
    ],
  );

  Widget _line(String text, Color color) {
    final style = FeelType.title(look, size).copyWith(color: color);
    final align = center ? TextAlign.center : TextAlign.start;
    switch (look.depth) {
      case FeelDepth.slab:
        // The same word a little lower, in the dark: an edge with a
        // thickness.
        final edge = size * 0.075;
        return Stack(
          children: [
            Transform.translate(
              offset: Offset(0, edge),
              child: Text(
                text,
                textAlign: align,
                style: style.copyWith(color: const Color(0xb3050a14)),
              ),
            ),
            Text(text, textAlign: align, style: style),
          ],
        );
      case FeelDepth.glow:
        return Text(
          text,
          textAlign: align,
          style: style.copyWith(
            shadows: [
              Shadow(color: color.withValues(alpha: 0.55), blurRadius: 22),
            ],
          ),
        );
      case FeelDepth.sticker:
        return Stack(
          children: [
            Transform.translate(
              offset: Offset(0, size * 0.09),
              child: Text(
                text,
                textAlign: align,
                style: style.copyWith(
                  foreground: Paint()
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = size * 0.16
                    ..strokeJoin = StrokeJoin.round
                    ..color = look.outline,
                ),
              ),
            ),
            Text(
              text,
              textAlign: align,
              style: style.copyWith(
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = size * 0.16
                  ..strokeJoin = StrokeJoin.round
                  ..color = look.outline,
              ),
            ),
            Text(text, textAlign: align, style: style),
          ],
        );
    }
  }
}

/// A word in capitals on a small fill: a weather type, a count, "YOU".
class FeelTag extends StatelessWidget {
  const FeelTag(this.text, {super.key, required this.look, this.color});

  final String text;
  final FeelLook look;

  /// The fill. Without one, the tag takes its weather's colour.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final fill = color ?? FeelWeather.of(text);
    final glow = look.depth == FeelDepth.glow;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: glow ? fill.withValues(alpha: 0.16) : fill,
        borderRadius: BorderRadius.circular(7),
        border: switch (look.depth) {
          FeelDepth.slab => Border(
            bottom: BorderSide(
              color: Color.lerp(fill, const Color(0xff000000), 0.35)!,
              width: 2,
            ),
          ),
          FeelDepth.glow => Border.all(color: fill.withValues(alpha: 0.7)),
          FeelDepth.sticker => Border.all(color: look.outline, width: 2),
        },
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
        child: Text(
          text,
          style: FeelType.tag(look)
              .copyWith(color: glow ? fill : const Color(0xff07101c)),
        ),
      ),
    );
  }
}

/// A toy or a character that stands in the interface: on a small stand
/// with its own shadow, so it is a thing in a place and not a picture on
/// a card.
class FeelStand extends StatelessWidget {
  const FeelStand({
    super.key,
    required this.look,
    required this.child,
    required this.size,
    this.lit = false,
  });

  final FeelLook look;
  final Widget child;
  final double size;

  /// The stand of the chosen one: in the accent.
  final bool lit;

  @override
  Widget build(BuildContext context) {
    final top = lit ? look.accent : look.plate;
    final lip = lit ? look.accentLip : look.plateLip;
    return SizedBox(
      width: size * 1.1,
      height: size * 1.08,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          // The stand: an oval top over an oval lip.
          Positioned(
            bottom: 0,
            child: switch (look.depth) {
              FeelDepth.glow => DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.all(
                    Radius.elliptical(size, size * 0.3),
                  ),
                  gradient: RadialGradient(
                    colors: [
                      look.accent.withValues(alpha: lit ? 0.75 : 0.32),
                      look.accent.withValues(alpha: 0),
                    ],
                  ),
                ),
                child: SizedBox(width: size * 1.1, height: size * 0.34),
              ),
              _ => Stack(
                alignment: Alignment.topCenter,
                children: [
                  Padding(
                    padding: EdgeInsets.only(top: size * 0.07),
                    child: _oval(size, lip, look),
                  ),
                  _oval(size, top, look),
                ],
              ),
            },
          ),
          Positioned(bottom: size * 0.13, child: child),
        ],
      ),
    );
  }

  static Widget _oval(double size, Color color, FeelLook look) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.all(Radius.elliptical(size, size * 0.26)),
      border: look.depth == FeelDepth.sticker
          ? Border.all(color: look.outline, width: 2)
          : null,
    ),
    child: SizedBox(width: size * 0.92, height: size * 0.26),
  );
}

/// Progress as beads in a tray: one bead for each step, lit when it is
/// done. The draft's eight picks, the steps of the way in.
class FeelBeads extends StatelessWidget {
  const FeelBeads({
    super.key,
    required this.look,
    required this.done,
    required this.of,
    this.pulse = 0,
  });

  final FeelLook look;
  final int done, of;

  /// 0 to 1: how much bigger the newest bead is right now.
  final double pulse;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < of; i++)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2.5),
          child: Transform.scale(
            scale: i == done - 1 ? 1 + 0.5 * pulse : 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: i < done ? look.accent : look.well,
                borderRadius: BorderRadius.circular(6),
                border: switch (look.depth) {
                  FeelDepth.sticker => Border.all(
                    color: look.outline,
                    width: 2,
                  ),
                  _ => Border(
                    top: BorderSide(
                      color: i < done
                          ? look.accentTop
                          : const Color(0x59000000),
                      width: 2,
                    ),
                  ),
                },
                boxShadow: look.depth == FeelDepth.glow && i < done
                    ? [BoxShadow(color: look.accent, blurRadius: 8)]
                    : null,
              ),
              child: const SizedBox(width: 18, height: 10),
            ),
          ),
        ),
    ],
  );
}

/// Space, the still globe, and a shade under the words. The lab's stand-in
/// for the live globe, which no lab page moves.
class FeelBackdrop extends StatelessWidget {
  const FeelBackdrop({super.key, this.rise = 0.5, this.scale = 1.5});

  /// Where the globe's centre sits, as a share of the height.
  final double rise;

  /// The globe's width, as a share of the screen's.
  final double scale;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Ink.space,
    child: LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth * scale;
        return Stack(
          children: [
            Positioned(
              left: (box.maxWidth - width) / 2,
              top: box.maxHeight * rise - width / 2,
              width: width,
              height: width,
              child: Image.asset(
                'assets/ui/feel/globe.jpg',
                excludeFromSemantics: true,
              ),
            ),
          ],
        );
      },
    ),
  );
}
