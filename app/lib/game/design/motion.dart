import 'package:flutter/widgets.dart';

/// Durations, curves and the sheet's spring.
abstract final class Motion {
  /// A layer or a page that fades in or out.
  static const quick = Duration(milliseconds: 160);

  /// The city card with Reduce Motion: a fade, no slide.
  static const reducedFade = Duration(milliseconds: 180);

  /// The fill of the weather switch.
  static const fill = Duration(milliseconds: 180);

  /// Labels on the globe: out when the camera moves, in when it rests.
  static const labelsOut = Duration(milliseconds: 120);
  static const labelsIn = Duration(milliseconds: 220);

  /// A list that waits for another team.
  static const dim = Duration(milliseconds: 120);

  /// One other team's turn in the sample draft.
  static const draftTurn = Duration(milliseconds: 280);

  /// Another week on This week: the scores count, the rows cross-fade, and
  /// the globe's bars move in the same time.
  static const week = Duration(milliseconds: 300);

  static const ease = Curves.easeOut;

  /// [quick] and the like, or no time at all with Reduce Motion.
  static Duration unless(bool reduced, Duration time) =>
      reduced ? Duration.zero : time;

  /// The settle of a released sheet.
  static final settle = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 320,
    ratio: 0.92,
  );
}
