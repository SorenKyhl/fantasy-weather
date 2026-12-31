import 'dart:async';

import 'package:flutter/services.dart';

/// What the phone's motor says for a touch. One word for each meaning, so
/// every tap of one kind feels the same.
enum Haptic {
  /// A tap that chooses or goes somewhere: a tab, a row, a chip, a menu
  /// line, a pill, a city name.
  select,

  /// A sheet that a finger let go comes to a rest height.
  rest,

  /// A change that is confirmed: a swap, "Use it", a pick.
  confirm,

  /// "Saved": the change is in.
  success,

  /// A big moment lands: the league's stamp, the cheer after the last
  /// pick.
  impact,

  /// The tap changed nothing, and a line says why.
  warning,

  /// Another owner speaks for this tap: the globe (a bar, a duel), or the
  /// controller, which knows the outcome. Never the default.
  none,
}

/// The one door to the phone's motor.
abstract final class Haptics {
  static void play(Haptic haptic) {
    final Future<void> sent;
    switch (haptic) {
      case Haptic.select:
        sent = HapticFeedback.selectionClick();
      case Haptic.rest:
        sent = HapticFeedback.lightImpact();
      case Haptic.confirm:
        sent = HapticFeedback.mediumImpact();
      case Haptic.impact:
        sent = HapticFeedback.heavyImpact();
      case Haptic.success:
        sent = HapticFeedback.successNotification();
      case Haptic.warning:
        sent = HapticFeedback.warningNotification();
      case Haptic.none:
        return;
    }
    unawaited(sent);
  }
}
