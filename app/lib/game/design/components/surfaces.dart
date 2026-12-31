import 'package:flutter/widgets.dart';

import '../design.dart';

/// Glass over the live globe: a blur of what is behind, under a tint.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.tint,
    required this.child,
    this.corners = BorderRadius.zero,
  });

  final Color tint;
  final BorderRadius corners;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: corners,
    child: BackdropFilter(
      filter: Effects.glass,
      child: ColoredBox(color: tint, child: child),
    ),
  );
}

/// A solid sheet that rises over a screen, round at its top.
class SheetSurface extends StatelessWidget {
  const SheetSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Ink.ground,
      borderRadius: Corners.sheetTop,
    ),
    child: child,
  );
}

/// Dims what is behind a card or a sheet. A tap on it closes that.
class Scrim extends StatelessWidget {
  const Scrim({
    super.key,
    required this.id,
    required this.onTap,
    this.deep = false,
  });

  /// The control's name in the record.
  final String id;

  final VoidCallback onTap;

  /// Behind a sheet. Lighter behind a card.
  final bool deep;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Close',
    child: Tap(
      id: id,
      onTap: onTap,
      child: ColoredBox(color: deep ? Ink.scrimDeep : Ink.scrim),
    ),
  );
}

/// The shade behind the scores, so type stays readable on a bright globe.
/// It takes no touches.
class ScoreShade extends StatelessWidget {
  const ScoreShade({super.key});

  @override
  Widget build(BuildContext context) => const IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: Effects.scoreShade,
          stops: Effects.scoreShadeStops,
        ),
      ),
      child: SizedBox.expand(),
    ),
  );
}

/// The live globe behind My cities and League: dim, with a slight blur.
/// It comes and goes with [shown], and while it shows it takes every touch,
/// so none falls through to the globe.
class GlobeVeil extends StatelessWidget {
  const GlobeVeil({super.key, required this.shown, required this.time});

  final bool shown;
  final Duration time;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: shown ? 1 : 0),
    duration: time,
    curve: Motion.ease,
    builder: (context, t, _) => t <= 0
        ? const SizedBox.shrink()
        : ClipRect(
            child: BackdropFilter(
              filter: Effects.veil,
              child: ColoredBox(
                color: Ink.veil.withValues(alpha: Ink.veil.a * t),
                child: const SizedBox.expand(),
              ),
            ),
          ),
  );
}
