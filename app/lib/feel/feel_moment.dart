import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../game/design/design.dart';
import '../globe/cast.dart';
import '../globe/city.dart';
import 'feel_big.dart';
import 'feel_blocks.dart';
import 'feel_duel.dart';
import 'feel_fx.dart';
import 'feel_look.dart';
import 'feel_poster.dart';
import 'feel_rewards.dart';
import 'feel_scenes_a.dart';
import 'feel_scenes_b.dart';
import 'feel_screens.dart';
import 'feel_sound.dart';
import 'feel_title.dart';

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
  titleLaunch(
    'First launch with the title',
    'The snow gauge drops into the snow, a cap of snow lands on it, and '
        'the name locks on. Then the first launch plays.',
    4250,
    [
      FeelImpact(380, hold: 80, flash: 0.6, shake: 8),
      FeelImpact(2400, shake: 7),
    ],
    [
      FeelCue(40, sfx: Sfx.whoosh, rate: 0.9),
      FeelCue(380, sfx: Sfx.land, haptic: Haptic.confirm, cast: 'titleBeat'),
      // The cap of snow lands at 640 with no sound.
      FeelCue(780, sfx: Sfx.pop, haptic: Haptic.select, rate: 0.9),
      FeelCue(900, sfx: Sfx.stamp, haptic: Haptic.confirm, rate: 1.12),
      FeelCue(1020, sfx: Sfx.sparkle),
      FeelCue(1500, sfx: Sfx.whoosh, rate: 1.25),
      // The first launch, 1550 later than by itself.
      FeelCue(2030, sfx: Sfx.whoosh),
      FeelCue(
        2400,
        sfx: Sfx.land,
        haptic: Haptic.confirm,
        cast: 'enter',
        still: true,
      ),
      FeelCue(2550, sfx: Sfx.pop, rate: 0.9),
      FeelCue(2630, sfx: Sfx.pop),
      FeelCue(2710, sfx: Sfx.pop, rate: 1.12),
      FeelCue(2850, sfx: Sfx.tick, haptic: Haptic.select),
      FeelCue(2930, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.12),
      FeelCue(3010, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.26),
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
  bigScore(
    'A city scores big',
    'Snow builds over one of your cities and dumps on its toy. The points '
        'slam out, fly to your score as gold chips, and you take the lead.',
    3300,
    _bigImpacts,
    _bigCues,
  ),
  bigRain(
    'A city scores big: rain',
    'The same, with a burst of rain over New Orleans.',
    3300,
    _bigImpacts,
    _bigCues,
  ),
  bigHeat(
    'A city scores big: heat',
    'The same, with heat that comes up round Chicago.',
    3300,
    _bigImpacts,
    _bigCues,
  ),
  bigCold(
    'A city scores big: cold',
    'The same, with a snap of cold over Chicago.',
    3300,
    _bigImpacts,
    _bigCues,
  ),
  duelOpen(
    'The week’s matchup opens',
    'The two managers face off, the names slam in, VS hits, the scorebar '
        'grows from the middle, and the two sevens deal in.',
    3200,
    [FeelImpact(700, hold: 100, flash: 0.85, shake: 10)],
    [
      FeelCue(0, sfx: Sfx.whoosh),
      FeelCue(380, sfx: Sfx.pop, haptic: Haptic.select, rate: 0.9),
      FeelCue(480, sfx: Sfx.pop, haptic: Haptic.select, rate: 1.12),
      FeelCue(
        700,
        sfx: Sfx.stamp,
        haptic: Haptic.success,
        cast: 'duelStare',
        still: true,
      ),
      FeelCue(720, sfx: Sfx.land),
      FeelCue(1150, sfx: Sfx.whoosh, rate: 1.3),
      FeelCue(1300, sfx: Sfx.pop),
      FeelCue(1600, sfx: Sfx.tick, haptic: Haptic.select),
      FeelCue(1720, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.06),
      FeelCue(1840, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.12),
      FeelCue(1960, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.19),
      FeelCue(2080, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.26),
      FeelCue(2200, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.33),
      FeelCue(2320, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.41),
      FeelCue(2440, sfx: Sfx.point, haptic: Haptic.rest),
    ],
  ),
  duelResult(
    'The week’s result',
    'The places pay out and the two scores race. The last place decides, '
        'your side floods the screen, and the two managers shake hands.',
    4800,
    [
      FeelImpact(450, hold: 40, shake: 3),
      FeelImpact(2250, hold: 120, flash: 0.9, shake: 12),
      FeelImpact(3830, hold: 50, flash: 0.2, shake: 4),
    ],
    [
      ..._duelRace,
      FeelCue(
        2250,
        sfx: Sfx.fanfare,
        haptic: Haptic.success,
        cast: 'duelFlex',
        still: true,
      ),
      FeelCue(2270, sfx: Sfx.stamp, haptic: Haptic.confirm),
      FeelCue(2420, sfx: Sfx.sparkle),
      FeelCue(3000, sfx: Sfx.stamp, haptic: Haptic.confirm, rate: 0.9),
      FeelCue(3830, sfx: Sfx.join, haptic: Haptic.confirm, cast: 'duelShake'),
      FeelCue(4050, sfx: Sfx.pop),
    ],
  ),
  duelLoss(
    'The week’s result: a loss',
    'The same race, and the last place goes to them. A soft landing, a '
        'handshake, and the way to next week.',
    4800,
    [
      FeelImpact(450, hold: 40, shake: 3),
      FeelImpact(2250, hold: 60, flash: 0.2, shake: 4),
      FeelImpact(3830, hold: 50, flash: 0.2, shake: 4),
    ],
    [
      ..._duelRace,
      // No hard sound for a loss: one low, soft landing.
      FeelCue(
        2250,
        sfx: Sfx.land,
        haptic: Haptic.rest,
        rate: 0.8,
        cast: 'duelSlump',
        still: true,
      ),
      FeelCue(3000, sfx: Sfx.pop, haptic: Haptic.select, rate: 0.9),
      FeelCue(3830, sfx: Sfx.join, haptic: Haptic.confirm, cast: 'duelShake'),
      FeelCue(4050, sfx: Sfx.pop),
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

  /// The 3D takes that the lab plays over the live globe: the seconds
  /// from a take's start to its contact, and its whole length, as the
  /// motion catalog (assets/cast/motion-catalog.json) gives them.
  static const takes = {
    'enter': (hit: 0.35, seconds: 1.2),
    'pickGreat': (hit: 0.44, seconds: 1.25),
    'cheerBig': (hit: 0.7, seconds: 1.0),
    'win': (hit: 0.9, seconds: 1.4),
    'revealWeek': (hit: 0.48, seconds: 1.05),
    'revealSeason': (hit: 0.85, seconds: 1.55),
    'revealSnow': (hit: 0.375, seconds: 0.9),
    'revealUpset': (hit: 0.335, seconds: 0.85),
    'revealLineup': (hit: 311 / 600, seconds: 1.05),
    'showInvite': (hit: 0.45, seconds: 0.9),
    // A city's toy: it drops, it hops in a line, it scores, it idles.
    'drop': (hit: 0.22, seconds: 0.6),
    'lineUp': (hit: 0.14, seconds: 0.3),
    'idleWobble': (hit: 0.0, seconds: 2.0),
    'idleBuffalo': (hit: 0.0, seconds: 2.4),
    'idleSeattle': (hit: 0.0, seconds: 2.5),
    'idlePortland': (hit: 0.0, seconds: 2.5),
    'idleBoston': (hit: 0.0, seconds: 2.15),
    'idleDenver': (hit: 0.0, seconds: 2.4),
    'scoredDenver': (hit: 0.39, seconds: 1.05),
    // A city scores big: the weather comes down on its toy.
    // The title: the gauge, its cap and the name are one take.
    'titleBeat': (hit: 0.38, seconds: 1.5),
    'bigSnowCity': (hit: 0.475, seconds: 1.65),
    'bigRainCity': (hit: 0.49, seconds: 1.55),
    'bigHeatCity': (hit: 0.46, seconds: 1.8),
    'bigColdCity': (hit: 0.475, seconds: 1.75),
    // The duel: each is one beat of the two avatars on one clock.
    'duelStareBear': (hit: 0.41, seconds: 1.2),
    'duelFlexBear': (hit: 0.55, seconds: 1.65),
    'duelSlumpBear': (hit: 0.55, seconds: 1.65),
    'duelShakeBear': (hit: 0.48, seconds: 1.5),
    'idleNewOrleans': (hit: 0.0, seconds: 2.1),
    'idleChicago': (hit: 0.0, seconds: 2.0),
  };

  /// The result of the week: the stare as the places start to pay, the
  /// end of the week (the hit), and the handshake.
  static List<FeelActor> _duelCast(String end) => _duelCasts[end] ??= [
    FeelActor(
      FeelMomentView.match,
      CastModel.bearAvatar,
      'duelStareBear',
      450,
      grow: true,
      rival: CastModel.yetiAvatar,
      after: [
        FeelEncore(end, 2250, wait: true),
        const FeelEncore('duelShakeBear', 3830, wait: true),
      ],
    ),
  ];
  static final _duelCasts = <String, List<FeelActor>>{};

  /// The weather of a big score. Null in every other moment.
  BigWeather? get weather => switch (this) {
    bigScore => BigWeather.snow,
    bigRain => BigWeather.rain,
    bigHeat => BigWeather.heat,
    bigCold => BigWeather.cold,
    _ => null,
  };

  /// A big score: the city's toy stands on the stage and idles, the
  /// weather's take comes down on it (the hit, from the globe's contact),
  /// and it idles again. The catalog gives the take its weather.
  static final _bigCast = {
    for (final weather in BigWeather.values)
      weather: [
        FeelActor(
          FeelMomentView.hero,
          CastModel.forCity(cityId(weather.city))!,
          weather.idle,
          330,
          grow: true,
          wait: false,
          after: [
            FeelEncore(weather.take, 1300, wait: true),
            FeelEncore(weather.idle, 2330),
          ],
        ),
      ],
  };

  /// The cast slot of the city at [index] of the sample team.
  static String citySlot(int index) => 'feelCity$index';

  /// The 3D model of the city at [index] of the sample team.
  static CastModel cityModel(int index) =>
      CastModel.forCity(cityId(FeelSample.mine[index]))!;

  /// The idle of a city's toy: its own where the catalog has one, and
  /// the one of all toys.
  static String _idle(int index) =>
      switch ('idle${FeelSample.mine[index].replaceAll(' ', '')}') {
        final own when takes.containsKey(own) => own,
        _ => 'idleWobble',
      };

  /// The pick: the fourth city drops into the team, then it idles. The
  /// mascot leaves when its cheer is over, as its picture does.
  static final _pickCast = [
    FeelActor(
      citySlot(3),
      cityModel(3),
      'drop',
      700,
      grow: true,
      after: [FeelEncore(_idle(3), 1150)],
    ),
    const FeelActor(
      FeelMomentView.slot,
      CastModel.mascot,
      'pickGreat',
      1000,
      grow: true,
      leave: 1960,
    ),
  ];

  /// The last pick: the eighth city drops, hops as the last of the wave,
  /// scores with its own take in the fanfare, and idles.
  static final _lastCast = [
    FeelActor(
      citySlot(7),
      cityModel(7),
      'drop',
      700,
      grow: true,
      after: [
        const FeelEncore('lineUp', 1320),
        const FeelEncore('scoredDenver', 1700),
        FeelEncore(_idle(7), 2450),
      ],
    ),
    const FeelActor(
      FeelMomentView.slot,
      CastModel.mascot,
      'cheerBig',
      1500,
      grow: true,
    ),
  ];

  /// The scene's time at which each toy of "You have 8 cities" lands: the
  /// count's own rhythm. The wave after the last one is 60 ms from city
  /// to city (lane cast), and then each toy idles.
  static int eightDrop(int index) => 1110 + 110 * index;
  static const eightWave = 2140;
  static final _eightCast = [
    // The mascot lands on the sheet, and jumps again so that it lands
    // with the eighth toy.
    const FeelActor(
      FeelMomentView.slot,
      CastModel.mascot,
      'cheerBig',
      800,
      grow: true,
      after: [FeelEncore('cheerBig', 1880)],
    ),
    for (var i = 0; i < 8; i++)
      FeelActor(
        citySlot(i),
        cityModel(i),
        'drop',
        eightDrop(i),
        grow: true,
        after: [
          FeelEncore('lineUp', eightWave + 60 * i),
          FeelEncore(_idle(i), 2800),
        ],
      ),
  ];

  /// The 3D models of this moment over the live globe, in the play table.
  /// Empty in every other moment and look: there the pictures play. Each
  /// model has its own slot, and each stands where no opaque part of the
  /// scene lies: the globe draws its models below all of Flutter.
  List<FeelActor> cast(FeelLook look) => !_casts(look)
      ? const []
      : switch (this) {
          launch => const [
            FeelActor(FeelMomentView.slot, CastModel.mascot, 'enter', 850),
          ],
          titleLaunch => const [
            FeelActor(
              FeelMomentView.title,
              CastModel.snowGauge,
              'titleBeat',
              380,
              grow: true,
              leave: 1750,
            ),
            FeelActor(FeelMomentView.slot, CastModel.mascot, 'enter', 2400),
          ],
          duelOpen => const [
            FeelActor(
              FeelMomentView.match,
              CastModel.bearAvatar,
              'duelStareBear',
              700,
              grow: true,
              rival: CastModel.yetiAvatar,
            ),
          ],
          duelResult => _duelCast('duelFlexBear'),
          duelLoss => _duelCast('duelSlumpBear'),
          pick => _pickCast,
          lastPick => _lastCast,
          eight => _eightCast,
          win => const [
            FeelActor(
              FeelMomentView.slot,
              CastModel.mascot,
              'win',
              1400,
              grow: true,
            ),
          ],
          trophy => const [
            FeelActor(
              FeelMomentView.trophy,
              CastModel.weekTrophy,
              'revealWeek',
              1120,
              grow: true,
            ),
          ],
          season => const [
            FeelActor(
              FeelMomentView.trophy,
              CastModel.seasonTrophy,
              'revealSeason',
              2100,
              grow: true,
            ),
            FeelActor(FeelMomentView.slot, CastModel.mascot, 'enter', 3400),
          ],
          badges => const [
            FeelActor(
              'feelBadge0',
              CastModel.snowBadge,
              'revealSnow',
              525,
              grow: true,
            ),
            FeelActor(
              'feelBadge1',
              CastModel.upsetBadge,
              'revealUpset',
              1785,
              grow: true,
            ),
            FeelActor(
              'feelBadge2',
              CastModel.lineupBadge,
              'revealLineup',
              3268,
              grow: true,
            ),
          ],
          ticket => const [
            FeelActor(
              FeelMomentView.ticket,
              CastModel.inviteTicket,
              'showInvite',
              750,
              grow: true,
              leave: 3450,
            ),
          ],
          bigScore || bigRain || bigHeat || bigCold => _bigCast[weather]!,
          _ => const [],
        };

  /// True where the look plays this moment's 3D models: the play table in
  /// every moment, and the poster in its own scenes.
  bool _casts(FeelLook look) =>
      look.layout == FeelLayout.table ||
      (look.layout == FeelLayout.poster && inPoster);

  /// True where direction D has its own scene of this moment.
  bool get inPoster =>
      inBlocks ||
      weather != null ||
      this == titleLaunch ||
      this == duelOpen ||
      this == duelResult ||
      this == duelLoss;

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
    launch when frame.look.layout == FeelLayout.poster => posterLaunch(frame),
    pick when frame.look.layout == FeelLayout.poster => posterPick(
      frame,
      last: false,
    ),
    lastPick when frame.look.layout == FeelLayout.poster => posterPick(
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
    titleLaunch => sceneTitleLaunch(frame),
    duelOpen => sceneDuelOpen(frame),
    duelResult => sceneDuelResult(frame, DuelEnd.win),
    duelLoss => sceneDuelResult(frame, DuelEnd.loss),
    point => scenePoint(frame),
    bigScore || bigRain || bigHeat || bigCold => sceneBigScore(frame, weather!),
    win => sceneWin(frame),
    trophy => sceneTrophy(frame),
    season => sceneSeason(frame),
    badges => sceneBadges(frame),
    ticket => sceneTicket(frame),
  };
}

/// The race of a result: the stare, six places that pay in rising ticks,
/// a beat of silence, and the last place that winds up to the end.
const _duelRace = [
  FeelCue(450, sfx: Sfx.press, haptic: Haptic.select, cast: 'duelStare'),
  FeelCue(500, sfx: Sfx.tick, haptic: Haptic.select),
  FeelCue(670, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.06),
  FeelCue(840, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.12),
  FeelCue(1010, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.19),
  FeelCue(1180, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.26),
  FeelCue(1350, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.33),
  FeelCue(1950, sfx: Sfx.whoosh, rate: 0.8),
  FeelCue(2010, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.26),
  FeelCue(2090, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.41),
  FeelCue(2170, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.58),
];

/// A big score: the place lights (150), the toy goes to the stage (260),
/// the weather builds in rising ticks, what comes down starts (820), the
/// hit at 1300 from the take's contact, and six chips land from 1950, the
/// fourth with the lead.
const _bigImpacts = [
  FeelImpact(1300, hold: 100, flash: 0.8, shake: 10),
  FeelImpact(2130, hold: 60, flash: 0.3, shake: 5),
];
const _bigCues = [
  FeelCue(150, sfx: Sfx.pop, haptic: Haptic.select),
  FeelCue(260, sfx: Sfx.whoosh, rate: 1.3),
  FeelCue(540, sfx: Sfx.tick, rate: 0.8),
  FeelCue(700, sfx: Sfx.tick, rate: 0.9),
  FeelCue(820, sfx: Sfx.whoosh, rate: 0.8),
  FeelCue(940, sfx: Sfx.tick, haptic: Haptic.select),
  FeelCue(1050, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.12),
  FeelCue(1140, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.26),
  FeelCue(1210, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.41),
  FeelCue(
    1300,
    sfx: Sfx.land,
    haptic: Haptic.success,
    cast: 'bigCity',
    still: true,
  ),
  FeelCue(1320, sfx: Sfx.stamp, haptic: Haptic.confirm),
  FeelCue(1400, sfx: Sfx.sparkle),
  FeelCue(1950, sfx: Sfx.tick, haptic: Haptic.select),
  FeelCue(2010, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.12),
  FeelCue(2070, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.26),
  FeelCue(2130, sfx: Sfx.turn, haptic: Haptic.success),
  FeelCue(2190, sfx: Sfx.tick, haptic: Haptic.select, rate: 1.41),
  FeelCue(2250, sfx: Sfx.point, haptic: Haptic.rest, rate: 1.19),
  FeelCue(2450, sfx: Sfx.sparkle, rate: 1.2),
];

/// One frame of a moment: the scene's clock and what a scene draws with.
@immutable
class MomentFrame {
  const MomentFrame({
    required this.ms,
    required this.look,
    required this.size,
    required this.inset,
    this.live = false,
    this.spots,
  });

  /// True while the globe draws this moment's 3D models under the scene.
  /// The scene then paints no ground, no still globe and no picture of a
  /// model: nothing opaque may lie over a model.
  final bool live;

  /// The key of each model's place by its slot, for [live].
  final Map<String, GlobalKey>? spots;

  /// The empty place of the 3D model in [slot]: the model stands with
  /// its feet on the middle of the lower edge, [lift] above it, and is as
  /// tall as the place. The model goes where the scene moves the place.
  Widget spot(String slot, double size, {double lift = 0}) =>
      FeelSpot(key: spots?[slot], size: size, lift: lift);

  /// The same frame [by] milliseconds earlier on the clock: a scene that
  /// plays after another one.
  MomentFrame shift(double by) => MomentFrame(
    ms: ms - by,
    look: look,
    size: size,
    inset: inset,
    live: live,
    spots: spots,
  );

  /// True where the globe draws the 3D model of [slot].
  bool has(String slot) => live && (spots?.containsKey(slot) ?? false);

  /// The moment's mascot at rest: its picture, or with [live] the empty
  /// place whose foot the 3D model stands on, a little above what lies
  /// under its feet.
  Widget mascot(double size) => live
      ? spot(FeelMomentView.slot, size, lift: 12)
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

/// A contact that a scene waits for: of the first take of [actor] (take
/// 0) or of a later one, at the scene's time [hit].
typedef _Contact = ({FeelActor actor, int take, int hit, String cue});

/// One 3D model of a moment over the live globe.
@immutable
class FeelActor {
  const FeelActor(
    this.slot,
    this.model,
    this.cue,
    this.hit, {
    this.grow = false,
    this.leave,
    this.after = const [],
    this.rival,
    this.wait = true,
  });

  /// The avatar on the right of a rivalry: the model is then the left of
  /// a pair on one anchor and one clock, and each take is a beat of it
  /// (`duelStare…`, `duelFlex…`, `duelSlump…`, `duelShake…`).
  final CastModel? rival;

  /// True where the scene waits for the contact of the first take. A take
  /// with no contact, as an idle, has none to wait for.
  final bool wait;

  /// The later takes of the same model, in its slot, in their order.
  final List<FeelEncore> after;

  /// The cast slot: one for each model of a moment.
  final String slot;
  final CastModel model;

  /// The take of the motion catalog. Its length is in [FeelMoment.takes].
  final String cue;

  /// The scene's time of the take's contact, in milliseconds. The take
  /// starts its own lead before that, and the scene waits just before it
  /// for the globe's contact call.
  final int hit;

  /// True where the take's first frame shows the model at its place: it
  /// then comes in over three frames from a third of its size. A take
  /// that starts off the screen needs none.
  final bool grow;

  /// The scene's time at which the model has left. It gets small over
  /// its last three frames. Null stays to the end.
  final int? leave;
}

/// A later take of a model that is on the globe. The scene waits for its
/// contact only where it is marked.
@immutable
class FeelEncore {
  const FeelEncore(this.cue, this.at, {this.wait = false});

  /// True where the scene waits for this take's contact, as it does for
  /// a model's first take: the hit at [at] then comes from the globe.
  final bool wait;

  /// The take of the motion catalog.
  final String cue;

  /// The scene's time of the take's contact, or of its start where it has
  /// no contact, in milliseconds.
  final int at;
}

/// The place of a 3D model in a scene. See [MomentFrame.spot].
class FeelSpot extends SizedBox {
  const FeelSpot({super.key, required double size, this.lift = 0})
    : super.square(dimension: size);

  /// How far the feet stand above the lower edge, in the place's points.
  final double lift;
}

/// Plays one moment: one clock for the scene, the cues from the same
/// clock, the hitstop, the impact frame and the shake around it. With
/// [reduced] the scene's last frame fades in, and the one cue that is
/// marked still plays.
///
/// With the globe's [cast], in a moment that has 3D models (see
/// [FeelMoment.cast]), the globe draws them under the scene. Each take
/// starts on the elapsed display time that puts its contact on the
/// moment's hit, and the scene waits just before that hit for the globe's
/// own contact call (`castHit`): the impact frame, the shake, the dust,
/// the sound and the haptic of the hit come from that call, never from
/// this clock. A model goes where the scene moves its place, and it never
/// comes or goes in one frame. With no cast, or with [reduced], nothing
/// changes: the pictures, and every cue on the clock.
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

  /// The cast slots of the lab: no screen of the game uses them. The
  /// mascot, a trophy, the ticket. A badge has "feelBadge" and its number,
  /// a city "feelCity" and its number ([FeelMoment.citySlot]).
  static const slot = 'feelMascot';
  static const trophy = 'feelTrophy';
  static const ticket = 'feelTicket';

  /// The city's toy on the stage of a big score.
  static const hero = 'feelHero';

  /// The title: the snow gauge and the name.
  static const title = 'feelTitle';

  /// The two managers of a duel: one pair on one anchor.
  static const match = 'feelMatch';

  /// How long a model takes to come in or to go, in milliseconds: three
  /// frames at 60 a second.
  static const blend = 50.0;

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

  // The 3D models. [_on] are on the globe, each with the anchor that the
  // globe has and the time it came. [_gone] have left. [_met] counts the
  // contacts that came, in the order of [_actors]. [_shift] is how much
  // later than planned the last one came. [_calm] are the hits whose
  // contact came under Reduce Motion.
  final _spots = <String, GlobalKey>{};
  final _on = <FeelActor, (CastAnchor, double)>{};
  final _gone = <FeelActor>{};
  final _calm = <int>{};
  // How many of an actor's later takes have started, and the contacts
  // that came before their turn.
  final _encores = <FeelActor, int>{};
  final _early = <_Contact>{};
  // When each take began, in elapsed time, and how much later than its
  // lead the globe's last contact came: the next takes start that much
  // sooner, so a row of takes keeps its rhythm.
  final _began = <(FeelActor, int), double>{};
  double _lag = 0;
  void Function(CastHit hit)? _before;
  bool _failed = false, _watching = false;
  int _met = 0, _run = 0;
  double _shift = 0;
  Offset _shake = Offset.zero;

  /// The moment's 3D models, in the order of their contacts.
  List<FeelActor> get _actors =>
      _failed || widget.cast == null || widget.reduced
      ? const []
      : widget.moment.cast(widget.look);

  /// The contacts that the scene waits for, in their order: the first
  /// take of each model, and each later take that is marked.
  List<_Contact> get _contacts {
    final all = <_Contact>[
      for (final actor in _actors) ...[
        if (actor.wait) (actor: actor, take: 0, hit: actor.hit, cue: actor.cue),
        for (final (i, next) in actor.after.indexed)
          if (next.wait)
            (actor: actor, take: i + 1, hit: next.at, cue: next.cue),
      ],
    ];
    // In the order of their times. Two at one time keep their order.
    return [
      for (final (_, contact)
          in all.indexed.toList()..sort(
            (a, b) => a.$2.hit != b.$2.hit
                ? a.$2.hit.compareTo(b.$2.hit)
                : a.$1.compareTo(b.$1),
          ))
        contact,
    ];
  }

  /// The contact that the scene waits for next.
  _Contact? get _next => switch (_contacts) {
    final all when _met < all.length => all[_met],
    _ => null,
  };

  /// The elapsed time of a scene time as planned: the hitstops before it
  /// hold the scene and not the globe.
  double _plan(int scene) =>
      scene +
      widget.moment.impacts
          .where((impact) => impact.at < scene)
          .fold(0.0, (sum, impact) => sum + impact.hold);

  /// The elapsed time at which a take starts as planned.
  double _from(FeelActor actor) =>
      _plan(actor.hit) - FeelMoment.takes[actor.cue]!.hit * 1000;

  /// The elapsed time since the play began.
  double get _elapsed =>
      _clock.value * _clock.duration!.inMilliseconds.toDouble();

  /// The elapsed time of the plan: [_elapsed] less the time the scene
  /// waited for contacts. The takes start and the models leave on it.
  double get _now => _elapsed - _shift;

  void _hook(GlobeCast? cast) {
    if (cast == null) return;
    _before = cast.onHit;
    cast.onHit = _onHit;
    // The models load before their takes start.
    for (final model in {for (final actor in _actors) actor.model}) {
      unawaited(cast.prepare(model).catchError((Object _) {}));
    }
  }

  void _unhook(GlobeCast? cast) {
    if (cast == null) return;
    if (cast.onHit == _onHit) cast.onHit = _before;
    _before = null;
    _clear(cast);
  }

  /// Takes every model of the lab off the globe. The same call is safe
  /// for a slot with no model.
  void _clear(GlobeCast cast) {
    final slots = {
      FeelMomentView.slot,
      for (final actor in widget.moment.cast(widget.look)) actor.slot,
    };
    for (final slot in slots) {
      unawaited(cast.clear(slot: slot).catchError((Object _) {}));
    }
    _on.clear();
  }

  /// The globe's contact. The scene goes on from its hit in this call, so
  /// the sound and the haptic of the hit play here, and the impact frame
  /// on the next frame.
  void _onHit(CastHit hit) {
    final actor = _next;
    bool isOf(_Contact contact) =>
        _on.containsKey(contact.actor) &&
        (_encores[contact.actor] ?? 0) == contact.take &&
        hit.slot == contact.actor.slot &&
        hit.cue == contact.cue &&
        hit.index == 0;
    if (actor == null || !isOf(actor)) {
      // The contact of a later model, before its turn: it counts when
      // its turn comes.
      final later = _contacts.skip(_met + 1).where(isOf).firstOrNull;
      if (later != null) {
        if (hit.reduced) _calm.add(later.hit);
        _learn(later);
        _early.add(later);
      } else {
        _before?.call(hit);
      }
      return;
    }
    if (hit.reduced) _calm.add(actor.hit);
    _learn(actor);
    _meet(_elapsed);
    _cues();
  }

  /// The contact of [actor] came now: how late is the globe?
  void _learn(_Contact actor) {
    final began = _began[(actor.actor, actor.take)];
    if (began == null) return;
    final lead = FeelMoment.takes[actor.cue]!.hit * 1000;
    _lag = (_elapsed - began - lead).clamp(0, 90);
  }

  /// The take that [actor] plays now.
  String _cueOf(FeelActor actor) => switch (_encores[actor] ?? 0) {
    0 => actor.cue,
    final count => actor.after[count - 1].cue,
  };

  /// The contact of the next actor is at [elapsed]: the scene goes on
  /// from its hit there, early or late.
  void _meet(double elapsed) {
    _shift = elapsed - _plan(_next!.hit);
    _met++;
  }

  /// Where the model of [actor] stands now: the foot of its place in
  /// shares of the screen, as LiveMascot gives it, and the height of the
  /// place. Null with no place.
  CastAnchor? _measure(FeelActor actor) {
    final spot = _spots[actor.slot]?.currentContext;
    final box = spot?.findRenderObject();
    if (spot == null || box is! RenderBox || !box.hasSize) return null;
    final screen = MediaQuery.sizeOf(context);
    final top = box.localToGlobal(box.size.topCenter(Offset.zero));
    final foot = box.localToGlobal(box.size.bottomCenter(Offset.zero));
    final height = foot.dy - top.dy;
    if (screen.isEmpty || box.size.height <= 0) return null;
    final scale = height / box.size.height;
    // The model does not take the shake of the scene.
    final at =
        foot - (_shake + Offset(0, (spot.widget as FeelSpot).lift)) * scale;
    // It comes in and it goes over three frames, from its feet.
    var size = height;
    if (_on[actor] case (_, final since) when actor.grow) {
      size *= 0.34 + 0.66 * Fx.span(_now, since, since + FeelMomentView.blend);
    } else if (actor.grow && !_on.containsKey(actor)) {
      size *= 0.34;
    }
    if (actor.leave case final leave?) {
      final end = _plan(leave);
      size *= 1 - 0.8 * Fx.span(_now, end - FeelMomentView.blend, end);
    }
    return CastAnchor.globe(
      x: (at.dx / screen.width).clamp(0, 1),
      y: (at.dy / screen.height).clamp(0, 1),
      height: size.clamp(8, 1600),
    );
  }

  Future<void> _place(GlobeCast cast, FeelActor actor, CastAnchor anchor) =>
      switch (actor.rival) {
        final rival? => cast.placeRivalry(
          slot: actor.slot,
          left: actor.model,
          right: rival,
          beat: _beat(_cueOf(actor)),
          anchor: anchor,
        ),
        null => cast.place(
          slot: actor.slot,
          model: actor.model,
          clip: CastClip.cheer,
          cue: _cueOf(actor),
          anchor: anchor,
        ),
      };

  /// The beat of a rivalry that the take [cue] of its left avatar is.
  static RivalryBeat _beat(String cue) => RivalryBeat.values.firstWhere(
    (beat) => cue.toLowerCase().startsWith('duel${beat.name}'),
  );

  /// No model: every picture plays, on the clock.
  void _fail() {
    if (!mounted || _failed) return;
    setState(() => _failed = true);
    if (widget.cast case final cast?) _clear(cast);
  }

  /// Starts each take and ends it, on elapsed time: the globe's clock
  /// does not stand still in a hitstop.
  void _direct() {
    final cast = widget.cast;
    if (cast == null) return;
    final now = _now;
    for (final actor in _actors) {
      if (_gone.contains(actor)) continue;
      if (!_on.containsKey(actor)) {
        if (now < _from(actor) - _lag) continue;
        final anchor = _measure(actor);
        if (anchor == null) return _fail();
        _on[actor] = (anchor, now);
        _began[(actor, 0)] = _elapsed;
        unawaited(
          _place(cast, actor, anchor).catchError((Object _) => _fail()),
        );
      } else if (actor.leave case final leave? when now >= _plan(leave)) {
        _on.remove(actor);
        _gone.add(actor);
        unawaited(cast.clear(slot: actor.slot).catchError((Object _) {}));
      } else {
        // Its next take, in the same slot and place: the lead of the take
        // before its time, as for the first.
        final done = _encores[actor] ?? 0;
        if (done < actor.after.length) {
          final next = actor.after[done];
          final lead = FeelMoment.takes[next.cue]!.hit * 1000;
          if (now >= _plan(next.at) - lead - (lead > 0 ? _lag : 0)) {
            _encores[actor] = done + 1;
            _began[(actor, done + 1)] = _elapsed;
            // A play starts a take in a slot, also the same one again. A
            // placement after it only moves the model.
            unawaited(
              switch (actor.rival) {
                final rival? => cast.playRivalry(
                  slot: actor.slot,
                  left: actor.model,
                  right: rival,
                  beat: _beat(next.cue),
                ),
                null => cast.play(
                  CastClip.cheer,
                  slot: actor.slot,
                  cue: next.cue,
                ),
              }.catchError((Object _) {}),
            );
          }
        }
      }
    }
    // A contact that came before its turn.
    while (_early.remove(_next)) {
      _meet(_elapsed);
    }
    // The moment cannot hang: with no contact from the globe (a call that
    // did not come, a model that could not show) the scene goes on by
    // itself, [FeelMomentView.patience] after the planned time.
    if (_next case final actor?
        when (_on.containsKey(actor.actor) || _gone.contains(actor.actor)) &&
            now >= _plan(actor.hit) + FeelMomentView.patience) {
      _meet(_shift + _plan(actor.hit) + FeelMomentView.patience);
    }
    _watch();
  }

  /// After each frame, a model whose place moved goes with it: the same
  /// placement again keeps the take's clock.
  void _watch() {
    if (_watching || _on.isEmpty) return;
    _watching = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _watching = false;
      final cast = widget.cast;
      if (!mounted || cast == null) return;
      for (final MapEntry(key: actor, value: (was, since))
          in _on.entries.toList()) {
        final anchor = _measure(actor);
        if (anchor == null || _same(anchor, was)) continue;
        _on[actor] = (anchor, since);
        unawaited(_place(cast, actor, anchor).catchError((Object _) {}));
      }
    });
  }

  /// True where two anchors are less than a third of a point apart.
  bool _same(CastAnchor a, CastAnchor b) {
    final screen = MediaQuery.sizeOf(context);
    return ((a.x - b.x) * screen.width).abs() < 0.3 &&
        ((a.y - b.y) * screen.height).abs() < 0.3 &&
        (a.height - b.height).abs() < 0.3;
  }

  /// Before a new play the models of the last one get small over three
  /// frames, and leave.
  Future<void> _dismiss(GlobeCast cast) async {
    final run = ++_run;
    final last = Map.of(_on);
    _on.clear();
    for (final scale in const [0.7, 0.4, 0.15]) {
      for (final MapEntry(key: actor, value: (anchor, _)) in last.entries) {
        unawaited(
          _place(
            cast,
            actor,
            CastAnchor.globe(
              x: anchor.x,
              y: anchor.y,
              height: math.max(8, anchor.height * scale),
            ),
          ).catchError((Object _) {}),
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 16));
      if (!mounted || run != _run) return;
    }
    for (final actor in last.keys) {
      unawaited(cast.clear(slot: actor.slot).catchError((Object _) {}));
    }
    _begin();
  }

  void _time(bool on) {
    if (on == _timed) return;
    _timed = on;
    final binding = SchedulerBinding.instance;
    on
        ? binding.addTimingsCallback(_timings.addAll)
        : binding.removeTimingsCallback(_timings.addAll);
  }

  Duration get _length => Duration(
    milliseconds: widget.reduced
        ? Motion.reducedFade.inMilliseconds
        // The scene may wait for the globe's contact of each 3D take.
        : _real + _contacts.length * FeelMomentView.patience,
  );

  int get _real =>
      widget.moment.length +
      widget.moment.impacts.fold(0, (sum, impact) => sum + impact.hold);

  @override
  void initState() {
    super.initState();
    _clock = AnimationController(vsync: this, duration: _length)
      ..addListener(_cues);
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
      if (!_clock.isAnimating) _clock.duration = _length;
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
    if (widget.cast case final cast? when _on.isNotEmpty) {
      _clock.stop();
      unawaited(_dismiss(cast));
    } else {
      _begin();
    }
  }

  void _begin() {
    _run++;
    _fired.clear();
    _timings.clear();
    _on.clear();
    _gone.clear();
    _calm.clear();
    _encores.clear();
    _early.clear();
    _began.clear();
    _met = 0;
    _shift = 0;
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
    var real = _now;
    // The scene waits just before the hit for the globe's contact, and
    // goes on from the hit when the contact comes, early or late.
    if (_next case final actor?) real = math.min(real, _plan(actor.hit) - 1);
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
      if (widget.cast != null && _actors.isEmpty)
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
          live: _actors.isNotEmpty,
          spots: {
            for (final actor in _actors)
              actor.slot: _spots.putIfAbsent(actor.slot, GlobalKey.new),
          },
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
          if (_calm.contains(impact.at)) continue;
          shake += Fx.shake(real, from, power: impact.shake);
          flash = math.max(flash, impact.flash * Fx.flash(real, from));
        }
        _shake = shake;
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
