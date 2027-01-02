import 'package:flutter/widgets.dart';

import '../../../globe/cast.dart';
import '../design.dart';

/// The person's own picture, large: their [photo], or their character
/// alive in its circle. With the globe's cast the character is the 3D
/// bust, which shows through a round window in the page and plays its
/// "chosen" take each time the person chooses another one. The circle's
/// ring answers the take's contact. Where there is no globe it is the
/// character's picture, as an [AvatarDot].
class LiveAvatar extends StatefulWidget {
  const LiveAvatar(
    this.model, {
    super.key,
    this.size = Sizes.mascotSmall,
    this.photo,
    this.id,
    this.onTap,
  }) : assert(
         onTap == null || id != null,
         'A picture that can be tapped has a name',
       );

  final CastModel model;
  final double size;

  /// The person's own photo, in place of the character.
  final ImageProvider? photo;

  /// The control's name in the record, where the picture can be tapped.
  final String? id;
  final VoidCallback? onTap;

  @override
  State<LiveAvatar> createState() => _LiveAvatarState();
}

class _LiveAvatarState extends State<LiveAvatar>
    with SingleTickerProviderStateMixin {
  late final _ring = AnimationController(vsync: this, duration: Motion.grow);
  int _chosen = 0;

  @override
  void didUpdateWidget(LiveAvatar old) {
    super.didUpdateWidget(old);
    if (old.model != widget.model) _chosen++;
  }

  @override
  void dispose() {
    _ring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size, id = widget.id;
    if (widget.photo != null) {
      return AvatarDot(
        widget.model,
        size: size,
        photo: widget.photo,
        id: widget.id,
        onTap: widget.onTap,
      );
    }
    final picture = SizedBox.square(
      dimension: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          LiveModel(
            widget.model,
            slot: 'avatar',
            size: size * _bust,
            cue: Cues.picked(widget.model.name),
            play: _chosen,
            window: true,
            onHit: () => _ring.forward(from: 0),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Ink.well,
              ),
              child: ClipOval(child: CastArt(widget.model, size: size)),
            ),
          ),
          // The ring is the page's own, over the model: it takes the
          // accent for a moment when the character lands.
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _ring,
              builder: (context, _) {
                final lit = _ring.isAnimating
                    ? 1 - Motion.ease.transform(_ring.value)
                    : 0.0;
                return Transform.scale(
                  scale: 1 + 0.05 * lit,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        width: 3,
                        color: Color.lerp(Ink.line, Ink.accent, lit)!,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
    return Semantics(
      button: widget.onTap != null,
      label: AvatarDot.nameOf(widget.model),
      excludeSemantics: true,
      child: widget.onTap == null
          ? picture
          : Tap(
              id: id!,
              data: {'character': widget.model.name},
              onTap: widget.onTap,
              child: picture,
            ),
    );
  }

  // The bust's height against the circle's: its shoulders fill the foot
  // of the circle, and its head stays inside.
  static const _bust = 0.86;
}
