import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../game/design/design.dart';
import '../globe/cast.dart';
import 'feel_blocks.dart';
import 'feel_fx.dart';
import 'feel_look.dart';
import 'feel_rewards.dart';
import 'feel_scenes_a.dart';
import 'feel_scenes_b.dart';
import 'feel_sound.dart';

/// The twelve big moments of the way in and of the first week, and the
/// four reward moments.
enum FeelMoment {
  launch(
    'First launch',
    'The mascot drops onto the screen and the game wakes up around it.',
    2700,
    [FeelImpact(850, shake: 7)],
    [
      FeelCue(480, sfx: Sfx.whoosh),
      FeelCue(
        850,
        sfx: Sfx.land,
        haptic: Haptic.confirm,
        cast: 'enter',
        still: true,
      ),
      FeelCue(1000, sfx: Sfx.pop, rate: 0.9),
      FeelCue(1080, sfx: Sfx.pop),
      FeelCue(1160, sfx: Sfx.pop, rate: 1.12),
      FeelCue(1300, sfx: Sfx.tick, haptic: Haptic.select),
      FeelCue(1380, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.12),
      FeelCue(1460, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.26),
    ],
  ),
  signIn(
    'Signing in',
    'The button answers the finger, and the mascot jumps when you are in.',
    2300,
    [FeelImpact(900, hold: 50, flash: 0.25, shake: 0)],
    [
      FeelCue(300, sfx: Sfx.tap, haptic: Haptic.select),
      FeelCue(420, sfx: Sfx.press, haptic: Haptic.confirm),
      FeelCue(900, sfx: Sfx.point, haptic: Haptic.success, still: true),
      FeelCue(1000, sfx: Sfx.tick),
      FeelCue(1250, sfx: Sfx.pop, haptic: Haptic.rest),
      FeelCue(1560, sfx: Sfx.whoosh),
    ],
  ),
  character(
    'Choosing a character',
    'The character you tap jumps onto the stand and the old one hops off.',
    2500,
    [
      FeelImpact(620, hold: 50, flash: 0, shake: 3),
      FeelImpact(1620, hold: 50, flash: 0, shake: 3),
    ],
    [
      FeelCue(300, sfx: Sfx.tap, haptic: Haptic.select),
      FeelCue(
        620,
        sfx: Sfx.land,
        haptic: Haptic.confirm,
        cast: 'picked',
        still: true,
        rate: 1.2,
      ),
      FeelCue(1300, sfx: Sfx.tap, haptic: Haptic.select),
      FeelCue(
        1620,
        sfx: Sfx.land,
        haptic: Haptic.confirm,
        cast: 'picked',
        rate: 1.3,
      ),
    ],
  ),
  league(
    'Creating a league',
    'The league’s name is stamped onto the screen, then the invite code '
        'clicks in letter by letter.',
    2700,
    [FeelImpact(560, hold: 90, flash: 0.6, shake: 9)],
    [
      FeelCue(150, sfx: Sfx.tap, haptic: Haptic.select),
      FeelCue(270, sfx: Sfx.press, haptic: Haptic.confirm),
      FeelCue(
        560,
        sfx: Sfx.stamp,
        haptic: Haptic.confirm,
        cast: 'stamp',
        still: true,
      ),
      FeelCue(580, haptic: Haptic.success),
      FeelCue(1000, sfx: Sfx.tick, haptic: Haptic.select),
      FeelCue(1070, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.06),
      FeelCue(1140, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.12),
      FeelCue(1210, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.19),
      FeelCue(1280, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.26),
      FeelCue(1350, sfx: Sfx.point, haptic: Haptic.rest, rate: 1.1),
      FeelCue(1700, sfx: Sfx.pop),
    ],
  ),
  friend(
    'A friend joins',
    'A friend’s character pops into its seat, and when the last one sits '
        'the start button lights up.',
    3400,
    [FeelImpact(2540, hold: 60, flash: 0.3, shake: 4)],
    [
      FeelCue(600, sfx: Sfx.join, haptic: Haptic.rest, cast: 'arrive'),
      FeelCue(760, sfx: Sfx.tick),
      FeelCue(
        1500,
        sfx: Sfx.join,
        haptic: Haptic.rest,
        cast: 'arrive',
        rate: 1.12,
      ),
      FeelCue(1660, sfx: Sfx.tick, rate: 1.12),
      FeelCue(
        2400,
        sfx: Sfx.join,
        haptic: Haptic.rest,
        cast: 'arrive',
        rate: 1.26,
      ),
      FeelCue(2540, sfx: Sfx.turn, haptic: Haptic.success, still: true),
    ],
  ),
  turn(
    'Your turn',
    'The screen wakes up and a banner slams in: it is your turn to pick.',
    2500,
    [FeelImpact(720, hold: 60, flash: 0.35, shake: 5)],
    [
      FeelCue(480, sfx: Sfx.whoosh),
      FeelCue(
        720,
        sfx: Sfx.turn,
        haptic: Haptic.success,
        cast: 'yourTurn',
        still: true,
      ),
      FeelCue(740, haptic: Haptic.confirm),
      FeelCue(1150, sfx: Sfx.pop),
    ],
  ),
  pick(
    'Picking a city',
    'The city’s toy drops into your team with weight, and the mascot '
        'cheers as much as the pick is good.',
    2000,
    [FeelImpact(700, shake: 6, flash: 0.3)],
    [
      FeelCue(200, sfx: Sfx.tap, haptic: Haptic.select),
      FeelCue(330, sfx: Sfx.press, haptic: Haptic.confirm),
      FeelCue(380, sfx: Sfx.whoosh, rate: 1.3),
      FeelCue(
        700,
        sfx: Sfx.land,
        haptic: Haptic.confirm,
        cast: 'drop',
        still: true,
      ),
      FeelCue(860, sfx: Sfx.tick, haptic: Haptic.select),
      FeelCue(1000, sfx: Sfx.sparkle, cast: 'pickGreat'),
    ],
  ),
  lastPick(
    'The last pick',
    'The eighth toy lands, all eight jump in a wave, and the draft is '
        'done with confetti.',
    3200,
    [
      FeelImpact(700, shake: 6, flash: 0.3),
      FeelImpact(1500, hold: 90, flash: 0.7, shake: 8),
    ],
    [
      FeelCue(200, sfx: Sfx.tap, haptic: Haptic.select),
      FeelCue(330, sfx: Sfx.press, haptic: Haptic.confirm),
      FeelCue(380, sfx: Sfx.whoosh, rate: 1.3),
      FeelCue(700, sfx: Sfx.land, haptic: Haptic.confirm, cast: 'drop'),
      FeelCue(900, sfx: Sfx.tick, rate: 0.9),
      FeelCue(960, sfx: Sfx.tick),
      FeelCue(1020, sfx: Sfx.tick, rate: 1.06),
      FeelCue(1080, sfx: Sfx.tick, rate: 1.12),
      FeelCue(1140, sfx: Sfx.tick, rate: 1.19),
      FeelCue(1200, sfx: Sfx.tick, rate: 1.26),
      FeelCue(1260, sfx: Sfx.tick, rate: 1.33),
      FeelCue(1320, sfx: Sfx.tick, rate: 1.41),
      FeelCue(
        1500,
        sfx: Sfx.fanfare,
        haptic: Haptic.success,
        cast: 'cheerBig',
        still: true,
      ),
      FeelCue(1520, haptic: Haptic.confirm),
      FeelCue(1700, sfx: Sfx.sparkle),
    ],
  ),
  eight(
    'You have 8 cities',
    'Your eight toys drop onto the shelf one by one while the count '
        'climbs to 8.',
    3400,
    [
      FeelImpact(800, hold: 60, flash: 0.25, shake: 5),
      FeelImpact(1880, hold: 90, flash: 0.6, shake: 7),
    ],
    [
      FeelCue(300, sfx: Sfx.whoosh),
      FeelCue(800, sfx: Sfx.land, haptic: Haptic.confirm, cast: 'cheerBig'),
      FeelCue(1110, sfx: Sfx.tick, haptic: Haptic.select, rate: 0.9),
      FeelCue(1220, sfx: Sfx.tick, haptic: Haptic.select),
      FeelCue(1330, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.06),
      FeelCue(1440, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.12),
      FeelCue(1550, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.19),
      FeelCue(1660, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.26),
      FeelCue(1770, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.33),
      FeelCue(1880, sfx: Sfx.fanfare, haptic: Haptic.success, still: true),
      FeelCue(1900, haptic: Haptic.confirm),
      FeelCue(2100, sfx: Sfx.sparkle),
      FeelCue(2500, sfx: Sfx.pop),
    ],
  ),
  seven(
    'Choosing your 7',
    'The two cities you tap trade places: one hops into the lineup, the '
        'other slumps onto the bench.',
    2300,
    [FeelImpact(1100, hold: 60, flash: 0.2, shake: 4)],
    [
      FeelCue(300, sfx: Sfx.tap, haptic: Haptic.select),
      FeelCue(700, sfx: Sfx.tap, haptic: Haptic.select),
      FeelCue(770, sfx: Sfx.whoosh, rate: 1.3),
      FeelCue(
        1100,
        sfx: Sfx.land,
        haptic: Haptic.confirm,
        cast: 'sitOut',
        still: true,
      ),
      FeelCue(1500, sfx: Sfx.point, haptic: Haptic.success, rate: 1.1),
    ],
  ),
  point(
    'The first point',
    'Points fly from the city that earned them into your score, and the '
        'score jumps.',
    2700,
    [FeelImpact(1000, hold: 50, flash: 0, shake: 3)],
    [
      FeelCue(500, sfx: Sfx.pop, haptic: Haptic.select, cast: 'fillPulse'),
      FeelCue(1000, sfx: Sfx.point, haptic: Haptic.confirm, still: true),
      FeelCue(1060, sfx: Sfx.tick),
      FeelCue(1120, sfx: Sfx.tick, rate: 1.12),
      FeelCue(1180, sfx: Sfx.tick, rate: 1.26),
      FeelCue(1500, sfx: Sfx.pop, haptic: Haptic.select, rate: 1.12),
      FeelCue(1950, sfx: Sfx.point, haptic: Haptic.rest, rate: 1.19),
    ],
  ),
  win(
    'Winning a week',
    'The scores race up, hold for a beat, then “You won” slams in with a '
        'crown and confetti.',
    3600,
    [FeelImpact(1400, hold: 100, flash: 0.85, shake: 10)],
    [
      FeelCue(250, sfx: Sfx.tick, rate: 0.8),
      FeelCue(370, sfx: Sfx.tick, rate: 0.9),
      FeelCue(490, sfx: Sfx.tick),
      FeelCue(600, sfx: Sfx.tick, rate: 1.06),
      FeelCue(700, sfx: Sfx.tick, rate: 1.12),
      FeelCue(790, sfx: Sfx.tick, rate: 1.19),
      FeelCue(870, sfx: Sfx.tick, rate: 1.26),
      FeelCue(940, sfx: Sfx.tick, rate: 1.33),
      FeelCue(1000, sfx: Sfx.tick, rate: 1.41),
      FeelCue(1050, sfx: Sfx.tick, rate: 1.5),
      FeelCue(1100, haptic: Haptic.rest),
      FeelCue(
        1400,
        sfx: Sfx.fanfare,
        haptic: Haptic.success,
        cast: 'win',
        still: true,
      ),
      FeelCue(1420, sfx: Sfx.stamp, haptic: Haptic.confirm),
      FeelCue(1750, sfx: Sfx.land, haptic: Haptic.rest, rate: 1.4),
      FeelCue(1800, sfx: Sfx.sparkle),
      FeelCue(2600, sfx: Sfx.pop),
    ],
  ),
  trophy(
    'A week’s trophy',
    'The screen dims, a stand lights up, and the week’s trophy jumps out '
        'and lands on it in a burst of gold.',
    3200,
    [FeelImpact(1120, hold: 80, flash: 0.6, shake: 7)],
    [
      FeelCue(250, sfx: Sfx.tick, haptic: Haptic.select, rate: 0.9),
      FeelCue(400, sfx: Sfx.tick, haptic: Haptic.select),
      FeelCue(550, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.12),
      FeelCue(640, sfx: Sfx.whoosh, cast: 'revealWeek'),
      FeelCue(1120, sfx: Sfx.land, haptic: Haptic.success, still: true),
      FeelCue(1140, sfx: Sfx.point, haptic: Haptic.confirm, rate: 0.9),
      FeelCue(1320, sfx: Sfx.sparkle),
      FeelCue(1500, sfx: Sfx.pop, haptic: Haptic.rest, rate: 1.12),
      FeelCue(2300, sfx: Sfx.pop),
    ],
  ),
  season(
    'Winning the season',
    'Your eight cities jump in turn, the lights go down, and the season '
        'trophy drops into the one bright spot with confetti from both '
        'sides.',
    4600,
    [FeelImpact(2100, hold: 120, flash: 0.9, shake: 12)],
    [
      FeelCue(300, sfx: Sfx.tick, haptic: Haptic.select, rate: 0.8),
      FeelCue(410, sfx: Sfx.tick, haptic: Haptic.select, rate: 0.9),
      FeelCue(520, sfx: Sfx.tick, haptic: Haptic.select),
      FeelCue(630, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.06),
      FeelCue(740, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.12),
      FeelCue(850, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.19),
      FeelCue(960, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.26),
      FeelCue(1070, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.33),
      FeelCue(
        1250,
        sfx: Sfx.whoosh,
        haptic: Haptic.rest,
        cast: 'revealSeason',
        rate: 0.7,
      ),
      FeelCue(1700, sfx: Sfx.whoosh, rate: 1.2),
      FeelCue(2100, sfx: Sfx.fanfare, haptic: Haptic.success, still: true),
      FeelCue(2120, sfx: Sfx.stamp, haptic: Haptic.confirm),
      FeelCue(2300, sfx: Sfx.sparkle),
      FeelCue(2500, sfx: Sfx.sparkle, haptic: Haptic.rest, rate: 1.2),
      FeelCue(2660, sfx: Sfx.land, haptic: Haptic.confirm, rate: 1.2),
      FeelCue(3400, sfx: Sfx.land, haptic: Haptic.rest, rate: 1.4),
      FeelCue(3950, sfx: Sfx.pop),
    ],
  ),
  badges(
    'Earning a badge',
    'A small plate drops in at the top with the badge you earned, then '
        'the badge slides down to your shelf. The game goes on.',
    4200,
    [
      FeelImpact(525, hold: 30, flash: 0.2, shake: 2.5),
      FeelImpact(1785, hold: 30, flash: 0.2, shake: 2.5),
      FeelImpact(3268, hold: 30, flash: 0.2, shake: 2.5),
    ],
    [
      FeelCue(150, sfx: Sfx.whoosh, cast: 'revealSnow', rate: 1.4),
      FeelCue(525, sfx: Sfx.pop, haptic: Haptic.select),
      FeelCue(1410, sfx: Sfx.tick),
      FeelCue(1450, sfx: Sfx.whoosh, cast: 'revealUpset', rate: 1.4),
      FeelCue(1785, sfx: Sfx.pop, haptic: Haptic.select, rate: 1.12),
      FeelCue(2710, sfx: Sfx.tick, rate: 1.12),
      FeelCue(2750, sfx: Sfx.whoosh, cast: 'revealLineup', rate: 1.4),
      FeelCue(
        3268,
        sfx: Sfx.pop,
        haptic: Haptic.select,
        rate: 1.26,
        still: true,
      ),
      FeelCue(4010, sfx: Sfx.tick, haptic: Haptic.rest, rate: 1.26),
    ],
  ),
  ticket(
    'The invite ticket',
    'A ticket flies in and lands, the invite code prints onto it letter '
        'by letter, and when you share it the ticket flies off to your '
        'friend.',
    4400,
    [FeelImpact(750, hold: 60, flash: 0.4, shake: 5)],
    [
      FeelCue(300, sfx: Sfx.whoosh, cast: 'showInvite'),
      FeelCue(750, sfx: Sfx.stamp, haptic: Haptic.confirm, still: true),
      FeelCue(1200, sfx: Sfx.tick, haptic: Haptic.select),
      FeelCue(1290, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.06),
      FeelCue(1380, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.12),
      FeelCue(1470, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.19),
      FeelCue(1560, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.26),
      FeelCue(1650, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.33),
      FeelCue(2150, sfx: Sfx.pop),
      FeelCue(2700, sfx: Sfx.tap, haptic: Haptic.select),
      FeelCue(2850, sfx: Sfx.press, haptic: Haptic.confirm),
      FeelCue(3100, sfx: Sfx.whoosh, rate: 1.2),
      FeelCue(3330, sfx: Sfx.pop, haptic: Haptic.rest, rate: 1.12),
    ],
  );

  const FeelMoment(
    this.title,
    this.effect,
    this.length,
    this.impacts,
    this.cues,
  );

  final String title;

  /// What a person sees, in one plain sentence.
  final String effect;

  /// Milliseconds on the scene's clock, without the hitstops.
  final int length;
  final List<FeelImpact> impacts;
  final List<FeelCue> cues;

  /// The mascot's 3D takes that the lab plays over the live globe: the
  /// seconds from a take's start to its contact, and its whole length, as
  /// the motion catalog (assets/cast/motion-catalog.json) gives them.
  static const takes = {
    'enter': (hit: 0.35, seconds: 1.2),
    'pickGreat': (hit: 0.44, seconds: 1.25),
    'cheerBig': (hit: 0.7, seconds: 1.0),
  };

  /// The cue of the mascot's 3D take, in the moments of the play table
  /// where the mascot stands free over the globe. Null in every other
  /// moment and look: there the picture of the mascot plays. Winning a
  /// week is not here: its mascot stands in front of an opaque sheet and
  /// under a shade, and the globe draws its model below all of Flutter.
  FeelCue? mascotTake(FeelLook look) =>
      look.layout == FeelLayout.table &&
          (this == launch || this == pick || this == lastPick)
      ? cues.firstWhere((cue) => takes.containsKey(cue.cast))
      : null;

  /// True where direction C has its own scene of this moment. Its other
  /// moments play in the list layout.
  bool get inBlocks => this == launch || this == pick || this == lastPick;

  Widget build(MomentFrame frame) => switch (this) {
    launch when frame.look.layout == FeelLayout.blocks => blocksLaunch(frame),
    pick when frame.look.layout == FeelLayout.blocks => blocksPick(
      frame,
      last: false,
    ),
    lastPick when frame.look.layout == FeelLayout.blocks => blocksPick(
      frame,
      last: true,
    ),
    launch => sceneLaunch(frame),
    signIn => sceneSignIn(frame),
    character => sceneCharacter(frame),
    league => sceneLeague(frame),
    friend => sceneFriend(frame),
    turn => sceneTurn(frame),
    pick => scenePick(frame, last: false),
    lastPick => scenePick(frame, last: true),
    eight => sceneEight(frame),
    seven => sceneSeven(frame),
    point => scenePoint(frame),
    win => sceneWin(frame),
    trophy => sceneTrophy(frame),
    season => sceneSeason(frame),
    badges => sceneBadges(frame),
    ticket => sceneTicket(frame),
  };
}

/// One frame of a moment: the scene's clock and what a scene draws with.
@immutable
class MomentFrame {
  const MomentFrame({
    required this.ms,
    required this.look,
    required this.size,
    required this.inset,
    this.live = false,
    this.feet,
  });

  /// True while the globe draws the 3D mascot under this scene. The scene
  /// then paints no ground, no still globe and no picture of the mascot:
  /// nothing opaque may lie over the model.
  final bool live;

  /// The key of the place where the mascot stands, for [live].
  final Key? feet;

  /// The moment's mascot at rest: its picture, or with [live] the empty
  /// place whose foot the 3D model stands on.
  Widget mascot(double size) => live
      ? SizedBox.square(key: feet, dimension: size)
      : CastArt(CastModel.mascot, size: size);

  /// Milliseconds on the scene's clock. It stands still in a hitstop.
  final double ms;
  final FeelLook look;
  final Size size;
  final EdgeInsets inset;

  double get w => size.width;
  double get h => size.height;

  /// 0 to 1 from [from] over [length], to a firm stop.
  double at(double from, [double length = 320, Curve? curve]) =>
      Fx.ease(ms, from, from + length, curve);

  /// 0 to 1 from [from] over [length], at one speed.
  double line(double from, double length) => Fx.span(ms, from, from + length);

  /// [child] comes up into its place and fades in.
  Widget rise(double from, Widget child, {double by = 18}) {
    final t = at(from);
    return Opacity(
      opacity: t,
      child: Transform.translate(offset: Offset(0, by * (1 - t)), child: child),
    );
  }

  /// [child] pops in from a little smaller, past its size, and settles.
  Widget pop(double from, Widget child, {double length = 300}) {
    final t = line(from, length);
    return Opacity(
      opacity: math.min(1, t * 5),
      child: Transform.scale(
        scale: 0.7 + 0.3 * Fx.overshoot.transform(t),
        child: child,
      ),
    );
  }

  /// A mark where a finger is: films show the cause of a press.
  Widget finger(double from, double to) {
    final t = math.min(at(from, 120), 1 - at(to, 160));
    return IgnorePointer(
      child: Opacity(
        opacity: t * 0.55,
        child: Transform.scale(
          scale: 1.25 - 0.25 * t,
          child: const DecoratedBox(
            decoration: BoxDecoration(
              color: Color(0xffffffff),
              shape: BoxShape.circle,
            ),
            child: SizedBox(width: 44, height: 44),
          ),
        ),
      ),
    );
  }
}

/// What the frames of one play cost, from the engine's own timings.
@immutable
class FeelFrames {
  const FeelFrames(this.count, this.worst, this.p99, this.slow);

  final int count;

  /// Milliseconds of build and raster together: the worst frame, and the
  /// frame that 99 of 100 beat.
  final double worst, p99;

  /// Frames over 8.3 ms, the budget at 120 Hz.
  final int slow;

  String get line =>
      '$count frames, worst ${worst.toStringAsFixed(1)} ms, '
      'p99 ${p99.toStringAsFixed(1)} ms, $slow over 8.3 ms';
}

/// Plays one moment: one clock for the scene, the cues from the same
/// clock, the hitstop, the impact frame and the shake around it. With
/// [reduced] the scene's last frame fades in, and the one cue that is
/// marked still plays.
///
/// With the globe's [cast], in a moment that has a 3D take of the mascot
/// (see [FeelMoment.mascotTake]), the globe draws the mascot under the
/// scene. The take starts on the elapsed display time that puts its
/// contact on the moment's hit, and the scene waits just before that hit
/// for the globe's own contact call (`castHit`): the impact frame, the
/// shake, the dust, the sound and the haptic of the hit come from that
/// call, never from this clock. With no cast, or with [reduced], nothing
/// changes: the picture of the mascot, and every cue on the clock.
class FeelMomentView extends StatefulWidget {
  const FeelMomentView({
    super.key,
    required this.moment,
    required this.look,
    this.reduced = false,
    this.wait = const Duration(milliseconds: 700),
    this.onFrames,
    this.mark = false,
    this.cast,
  });

  /// The live globe's cast, where the globe lies under the lab.
  final GlobeCast? cast;

  /// How long a scene waits for the globe's contact after its planned
  /// time, in milliseconds, before it goes on by itself.
  static const patience = 120;

  /// The cast slot of the lab's mascot: no screen of the game uses it.
  static const slot = 'feelMascot';

  /// For a film: a small white mark at the left edge until the first
  /// play starts. The sound track of the film is set by it.
  final bool mark;

  final FeelMoment moment;
  final FeelLook look;
  final bool reduced;

  /// The still before the first play.
  final Duration wait;

  /// The frame cost of each play, when it ends.
  final ValueChanged<FeelFrames>? onFrames;

  @override
  State<FeelMomentView> createState() => FeelMomentViewState();
}

class FeelMomentViewState extends State<FeelMomentView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock;
  final _fired = <FeelCue>{};
  final _timings = <FrameTiming>[];
  Timer? _start;
  bool _timed = false;

  // The 3D mascot. [_hitAt] is the elapsed time of the globe's contact,
  // or of the fallback. [_calm] is a contact under Reduce Motion.
  final _feet = GlobalKey();
  void Function(CastHit hit)? _before;
  CastAnchor? _anchor;
  bool _failed = false, _placed = false, _left = false, _calm = false;
  double? _hitAt;

  FeelCue? get _take => _failed || widget.cast == null || widget.reduced
      ? null
      : widget.moment.mascotTake(widget.look);

  /// The elapsed time of the take's contact as planned: its scene time,
  /// and the hitstops before it, which hold the scene and not the globe.
  double _gate(FeelCue take) =>
      take.at +
      widget.moment.impacts
          .where((impact) => impact.at < take.at)
          .fold(0.0, (sum, impact) => sum + impact.hold);

  /// The elapsed time since the play began.
  double get _elapsed =>
      _clock.value * _clock.duration!.inMilliseconds.toDouble();

  void _hook(GlobeCast? cast) {
    if (cast == null) return;
    _before = cast.onHit;
    cast.onHit = _onHit;
    // The model loads before its take starts.
    unawaited(cast.prepare(CastModel.mascot).catchError((Object _) {}));
  }

  void _unhook(GlobeCast? cast) {
    if (cast == null) return;
    if (cast.onHit == _onHit) cast.onHit = _before;
    _before = null;
    // The same call is safe when no model was placed.
    unawaited(cast.clear(slot: FeelMomentView.slot).catchError((Object _) {}));
  }

  /// The globe's contact. The scene goes on from its hit in this call, so
  /// the sound and the haptic of the hit play here, and the impact frame
  /// on the next frame.
  void _onHit(CastHit hit) {
    final take = _take;
    if (take == null ||
        !_placed ||
        _hitAt != null ||
        hit.slot != FeelMomentView.slot ||
        hit.cue != take.cast ||
        hit.index != 0) {
      _before?.call(hit);
      return;
    }
    _hitAt = _elapsed;
    _calm = hit.reduced;
    _cues();
  }

  /// Where the model stands: the foot of the mascot's place, in shares of
  /// the screen, as LiveMascot gives it. Null with no place.
  CastAnchor? _measure() {
    final box = _feet.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final screen = MediaQuery.sizeOf(context);
    final foot = box.localToGlobal(box.size.bottomCenter(Offset.zero));
    final height = foot.dy - box.localToGlobal(Offset.zero).dy;
    if (screen.isEmpty || height < 8) return null;
    return CastAnchor.globe(
      x: (foot.dx / screen.width).clamp(0, 1),
      // A little above what lies under its feet.
      y: ((foot.dy - 12 * height / box.size.height) / screen.height).clamp(
        0,
        1,
      ),
      height: math.min(height, 1600),
    );
  }

  /// Starts the take and ends it, on elapsed time: the globe's clock
  /// does not stand still in a hitstop.
  void _direct() {
    final take = _take, cast = widget.cast, anchor = _anchor;
    if (take == null || cast == null) return;
    final (:hit, :seconds) = FeelMoment.takes[take.cast]!;
    final gate = _gate(take), start = gate - hit * 1000;
    final now = _elapsed;
    if (!_placed && now >= start) {
      _placed = true;
      if (anchor == null) {
        setState(() => _failed = true);
        return;
      }
      unawaited(
        cast
            .place(
              slot: FeelMomentView.slot,
              clip: CastClip.cheer,
              cue: take.cast,
              anchor: anchor,
            )
            .catchError((Object _) {
              // No model: the picture plays, on the clock.
              if (mounted) setState(() => _failed = true);
            }),
      );
    }
    // The moment cannot hang: with no contact from the globe (a call that
    // did not come, a model that could not show) the scene goes on by
    // itself, [FeelMomentView.patience] after the planned time.
    if (_placed && _hitAt == null && now >= gate + FeelMomentView.patience) {
      _hitAt = gate + FeelMomentView.patience;
    }
    // In the pick the mascot leaves when its cheer is over, as its
    // picture does.
    if (widget.moment == FeelMoment.pick &&
        _placed &&
        !_left &&
        now >= start + seconds * 1000 + 150) {
      _left = true;
      unawaited(
        cast.clear(slot: FeelMomentView.slot).catchError((Object _) {}),
      );
    }
  }

  void _time(bool on) {
    if (on == _timed) return;
    _timed = on;
    final binding = SchedulerBinding.instance;
    on
        ? binding.addTimingsCallback(_timings.addAll)
        : binding.removeTimingsCallback(_timings.addAll);
  }

  int get _real =>
      widget.moment.length +
      widget.moment.impacts.fold(0, (sum, impact) => sum + impact.hold);

  @override
  void initState() {
    super.initState();
    _clock = AnimationController(
      vsync: this,
      duration: Duration(
        milliseconds: widget.reduced
            ? Motion.reducedFade.inMilliseconds
            // With a 3D take the scene may wait for the globe's contact.
            : _real + (_take == null ? 0 : FeelMomentView.patience),
      ),
    )..addListener(_cues);
    _hook(widget.cast);
    _clock.addStatusListener((status) {
      if (status == AnimationStatus.completed) _report();
    });
    unawaited(FeelSound.warm());
    _start = Timer(widget.wait, play);
  }

  @override
  void didUpdateWidget(FeelMomentView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cast != widget.cast) {
      _unhook(oldWidget.cast);
      _hook(widget.cast);
    }
  }

  @override
  void dispose() {
    _unhook(widget.cast);
    _start?.cancel();
    _time(false);
    _clock.dispose();
    super.dispose();
  }

  /// Plays the moment from its start.
  void play() {
    if (!_played) setState(() => _played = true);
    _fired.clear();
    _timings.clear();
    if (_placed && !_left) {
      unawaited(
        widget.cast?.clear(slot: FeelMomentView.slot).catchError((Object _) {}),
      );
    }
    _placed = _left = _calm = false;
    _hitAt = null;
    // The scene's layout does not move: the place is the same all play.
    _anchor = _take == null ? null : _measure();
    FeelSound.mark();
    _time(true);
    unawaited(_clock.forward(from: 0));
  }

  void _report() {
    _time(false);
    if (_timings.isEmpty) return;
    final costs = [
      for (final timing in _timings)
        (timing.buildDuration + timing.rasterDuration).inMicroseconds / 1000,
    ]..sort();
    widget.onFrames?.call(
      FeelFrames(
        costs.length,
        costs.last,
        costs[((costs.length - 1) * 0.99).floor()],
        costs.where((cost) => cost > 8.34).length,
      ),
    );
  }

  /// The real time since the play began, and the scene's time, which
  /// stands still in each hitstop.
  (double, double) get _times {
    var real = _elapsed;
    if (_take case final take?) {
      // The scene waits just before the hit for the globe's contact, and
      // goes on from the hit when the contact comes, early or late.
      final gate = _gate(take);
      real = switch (_hitAt) {
        null => math.min(real, gate - 1),
        final hit => math.max(gate, real - hit + gate),
      };
    }
    real = math.min(real, _real.toDouble());
    var scene = real;
    for (final impact in widget.moment.impacts) {
      scene = Fx.hitstop(scene, impact.at.toDouble(), impact.hold.toDouble());
    }
    return (real, scene);
  }

  void _cues() {
    if (widget.reduced) {
      for (final cue in widget.moment.cues) {
        if (cue.still && _fired.add(cue)) cue.fire();
      }
      return;
    }
    _direct();
    final (_, scene) = _times;
    for (final cue in widget.moment.cues) {
      if (scene >= cue.at && _fired.add(cue)) cue.fire();
    }
  }

  var _played = false;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      // Space, where no live globe shows through the scene.
      if (widget.cast != null && _take == null)
        const ColoredBox(color: Ink.space),
      _stage(),
      if (widget.mark && !_played)
        const Align(
          alignment: Alignment.centerLeft,
          child: ColoredBox(
            color: Color(0xffffffff),
            child: SizedBox(width: 8, height: 8),
          ),
        ),
    ],
  );

  Widget _stage() => LayoutBuilder(
    builder: (context, box) => AnimatedBuilder(
      animation: _clock,
      builder: (context, _) {
        final moment = widget.moment;
        final (real, scene) = _times;
        final frame = MomentFrame(
          ms: widget.reduced ? moment.length.toDouble() : scene,
          look: widget.look,
          size: box.biggest,
          inset: MediaQuery.paddingOf(context),
          live: _take != null,
          feet: _feet,
        );
        if (widget.reduced) {
          // The designed still: the end of the moment, in one fade.
          return Opacity(opacity: _clock.value, child: moment.build(frame));
        }
        var shake = Offset.zero;
        var flash = 0.0;
        var before = 0;
        for (final impact in moment.impacts) {
          // An impact's own real time: the hitstops before it push it on.
          final from = (impact.at + before).toDouble();
          before += impact.hold;
          // The globe's contact came with Reduce Motion: its hit has no
          // impact frame and no shake.
          if (_calm && impact.at == _take?.at) continue;
          shake += Fx.shake(real, from, power: impact.shake);
          flash = math.max(flash, impact.flash * Fx.flash(real, from));
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            Transform.translate(offset: shake, child: moment.build(frame)),
            if (flash > 0)
              IgnorePointer(
                child: ColoredBox(color: Color.fromRGBO(255, 255, 255, flash)),
              ),
          ],
        );
      },
    ),
  );
}
