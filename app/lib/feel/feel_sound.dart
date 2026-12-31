import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import '../game/design/haptics.dart';

/// The lab's sound set: thirteen short synthesised sounds (see
/// lib/game/feel/tool/build_sfx.py). Each has its own loudness, so one
/// master level sets the whole game.
enum Sfx {
  /// A control goes down under a finger.
  tap(0.22),

  /// A big button fires.
  press(0.4),

  /// A small part appears.
  pop(0.35),

  /// One step of a counter.
  tick(0.28),

  /// A part flies in.
  whoosh(0.3),

  /// A toy lands with weight.
  land(0.6),

  /// A heavy lock-in: a league is made, a lineup is locked.
  stamp(0.65),

  /// A point is scored.
  point(0.5),

  /// A friend arrives.
  join(0.5),

  /// "Your turn".
  turn(0.55),

  /// Glitter after a reward.
  sparkle(0.3),

  /// A win.
  fanfare(0.6),

  /// A tap that is refused.
  error(0.32);

  const Sfx(this.level);

  /// The loudness of this sound next to the others, 0 to 1.
  final double level;
}

/// The one door to the lab's sounds. Off is silent everywhere. The phone's
/// silent switch also mutes it: the sounds play as "ambient" audio, which
/// follows the switch and never stops the person's music.
abstract final class FeelSound {
  /// The person's switch. The lab's menu sets it.
  static final on = ValueNotifier(true);

  /// The master level under every sound's own level.
  static const master = 0.8;

  /// Each sound that played and when, for a film's sound track.
  static final played = <(Duration, Sfx, double)>[];
  static final _clock = Stopwatch();

  static final _players = <AudioPlayer>[];
  static int _next = 0;
  static bool _ready = false;
  static bool _broken = false;

  /// True after the lab opened once: the players exist. With the lab
  /// closed nothing loads a player, so no sound can play.
  static bool get warmed => _ready;

  /// Starts a new list of [played] at time zero.
  static void mark() {
    played.clear();
    _clock
      ..reset()
      ..start();
  }

  /// Loads the players once. Safe to call again.
  static Future<void> warm() async {
    if (_ready || _broken) return;
    _ready = true;
    try {
      await AudioPlayer.global.setAudioContext(
        AudioContextConfig(
          respectSilence: true,
          focus: AudioContextConfigFocus.mixWithOthers,
        ).build(),
      );
      for (var i = 0; i < 6; i++) {
        final player = AudioPlayer();
        await player.setReleaseMode(ReleaseMode.stop);
        _players.add(player);
      }
      await AudioCache.instance.loadAll([
        for (final sfx in Sfx.values) 'ui/sfx/${sfx.name}.wav',
      ]);
    } on Object {
      // No audio here (a widget test, or a platform with no player).
      _broken = true;
    }
  }

  /// Plays [sfx]. [rate] changes its pitch: 1.06 is about a semitone up.
  static void play(Sfx sfx, {double rate = 1}) {
    if (_clock.isRunning) played.add((_clock.elapsed, sfx, rate));
    if (!on.value || _broken || _players.isEmpty) return;
    final player = _players[_next++ % _players.length];
    unawaited(_start(player, sfx, rate));
  }

  static Future<void> _start(AudioPlayer player, Sfx sfx, double rate) async {
    try {
      await player.stop();
      await player.setPlaybackRate(rate);
      await player.play(
        AssetSource('ui/sfx/${sfx.name}.wav'),
        volume: sfx.level * master,
      );
    } on Object {
      _broken = true;
    }
  }
}

/// One instant of a moment: what the ear and the hand get at [at]
/// milliseconds. The eye's part is drawn by the moment itself, from the
/// same clock, so the three layers land together.
@immutable
class FeelCue {
  const FeelCue(
    this.at, {
    this.sfx,
    this.haptic,
    this.rate = 1,
    this.cast,
    this.still = false,
  });

  /// Milliseconds on the moment's clock.
  final int at;

  /// The cast clip whose hit this instant is, as "enter" or "drop". In
  /// the app the globe sends that hit on its render frame (`castHit`, see
  /// GlobeCast.onHit), and this cue plays from that call. The lab has no
  /// 3D clip, so its own clock stands in.
  final String? cast;

  /// The one cue that still plays with Reduce Motion, on the still.
  final bool still;
  final Sfx? sfx;
  final Haptic? haptic;
  final double rate;

  /// Plays this cue now.
  void fire() {
    if (sfx case final sfx?) FeelSound.play(sfx, rate: rate);
    if (haptic case final haptic?) Haptics.play(haptic);
  }
}
