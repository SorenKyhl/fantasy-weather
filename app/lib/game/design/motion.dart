import 'package:flutter/widgets.dart';

/// Durations, curves and the sheet's spring.
abstract final class Motion {
  /// A layer or a page that fades in or out.
  static const quick = Duration(milliseconds: 160);

  /// A page that gives the screen to a moment of the cast, and takes it
  /// back: short, so that neither edge costs a wait.
  static const stage = Duration(milliseconds: 120);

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

  /// A control under a finger: how long it takes to get smaller, and how
  /// small it gets.
  static const press = Duration(milliseconds: 140);
  static const pressed = 0.97;

  /// A popover that grows from its caret, and a banner or a line that
  /// grows into a list.
  static const grow = Duration(milliseconds: 220);

  /// What a popover and a banner start from: almost their full size.
  static const small = 0.94;

  /// How long the wave behind a win may wait for its shader and its word
  /// to play. After that the reader is at the score, and nothing plays.
  static const waveWait = Duration(milliseconds: 160);

  /// The warm-up draw: how long after the app is ready, and how long it
  /// stays (a few frames).
  static const warmAfter = Duration(milliseconds: 1500);
  static const warmFor = Duration(milliseconds: 100);

  /// One beat of a part that glows: up, and down again in the same time.
  static const pulse = Duration(milliseconds: 1400);

  /// False stops motion that never ends. Only a widget test sets it, so
  /// that the test can wait for the screen to be still.
  static bool loops = true;

  /// How long a finger stays down on a day's bar before its value shows.
  static const hold = Duration(milliseconds: 250);

  /// The bars beside the one a finger holds.
  static const aside = 0.35;

  static const ease = Curves.easeOut;

  /// A firm stop for a part that moves across the screen or grows.
  static const arrive = Cubic(0.22, 1, 0.36, 1);

  /// [quick] and the like, or no time at all with Reduce Motion.
  static Duration unless(bool reduced, Duration time) =>
      reduced ? Duration.zero : time;

  /// A popover that opens and closes: quick, and it never goes past its
  /// place.
  static final pop = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 520,
    ratio: 1,
  );

  /// The settle of a released sheet.
  static final settle = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 320,
    ratio: 0.92,
  );
}
