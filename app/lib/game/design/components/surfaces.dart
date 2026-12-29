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
  const Scrim({super.key, required this.onTap, this.deep = false});

  final VoidCallback onTap;

  /// Behind a sheet. Lighter behind a card.
  final bool deep;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Close',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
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

/// The still, dim globe behind My cities and League.
class DimGlobe extends StatelessWidget {
  const DimGlobe({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Ink.deep,
    child: Image(
      image: AssetImage('assets/ui/dim-globe.jpg'),
      fit: BoxFit.cover,
      excludeFromSemantics: true,
    ),
  );
}
