import 'dart:ui' show Size;

import 'haptics.dart';
import 'space.dart';

/// Where an actor of the cast stands on the stage: the centre of its feet
/// as fractions of the screen, and its height in points.
typedef Stand = ({double x, double y, double height});

/// The authored takes of the cast that the screens ask for, by their names
/// in the motion catalog (assets/cast/motion-catalog.json), with what each
/// one feels like and where its actor stands. The globe's display clock
/// owns the motion: the screens only ask, and hear each contact.
abstract final class Cues {
  static const enter = 'enter';
  static const yourTurn = 'yourTurn';
  static const drop = 'drop';
  static const cheerBig = 'cheerBig';
  static const lineUp = 'lineUp';
  static const sitOut = 'sitOut';
  static const backIn = 'backIn';
  static const stamp = 'stamp';

  /// The mascot's answer to a pick, by how strong the pick is.
  static String pick(String strength) => switch (strength) {
    'great' => 'pickGreat',
    'good' => 'pickGood',
    _ => 'pickSmall',
  };

  /// "bearAvatar" arrives as `arriveBear`, and is chosen as `pickedBear`.
  static String arrive(String model) => 'arrive${_word(model)}';
  static String picked(String model) => 'picked${_word(model)}';

  static String _word(String model) {
    final word = model.replaceAll('Avatar', '');
    return word[0].toUpperCase() + word.substring(1);
  }

  /// A city toy at rest: its own signature idle where the cast has one
  /// ("cityBuffalo" has `idleBuffalo`), else the idle that every toy has.
  /// Null when [catalog], the names of the takes in the build, has neither.
  static String? idle(String model, Set<String> catalog) {
    final own = 'idle${model.replaceFirst('city', '')}';
    return catalog.contains(own)
        ? own
        : catalog.contains(_idle)
        ? _idle
        : null;
  }

  static const _idle = 'idleWobble';

  /// How long a toy takes to drop and settle: its idle starts then.
  static const dropFor = Duration(milliseconds: 600);

  /// The puff of snow under a toy that drops.
  static const puff = (prop: 'snowPuff', cue: 'puffBurst');

  /// The stamp in the mascot's hand.
  static const stampProp = (prop: 'stamp', cue: 'stampStrike');

  /// What the phone's motor says when a take makes its contact. A heavier
  /// word for the two big ones.
  static Haptic feel(String cue) => switch (cue) {
    stamp || cheerBig => Haptic.impact,
    'pickGreat' => Haptic.confirm,
    lineUp => Haptic.select,
    // A character that the person chose lands in its circle.
    _ when cue.startsWith('picked') => Haptic.confirm,
    _ => Haptic.rest,
  };

  /// A gauge that fills by one point: 0.2 in of snow, and so on.
  static String fill(String gauge) => switch (gauge) {
    'snowGauge' => 'fillPulseSnow',
    'rainGauge' => 'fillPulseRain',
    'coldGauge' => 'fillPulseCold',
    _ => 'fillPulseHeat',
  };

  /// The mascot in each weather, and at rest between two of them.
  static const weatherSnow = 'weatherSnow';
  static const weatherRain = 'weatherRain';
  static const weatherHeat = 'weatherHeat';
  static const weatherCold = 'weatherCold';
  static const breath = 'idleBreath';

  // Where the actors stand, by the width of the screen in points, so that
  // a take's reach (confetti, a puff, a jump) stays on a narrow phone. The
  // numbers are the cast's own fit.

  /// Alone in the middle of the stage.
  static Stand centre(double width) =>
      (x: 0.5, y: 0.62, height: Sizes.take(width));

  /// The mascot beside a toy that drops.
  static Stand answer(double width) =>
      (x: 0.31, y: 0.62, height: _most(150, 0.32 * width));

  /// The toy that drops, and the toy that comes back in.
  static Stand toy(double width) =>
      (x: 0.76, y: 0.6, height: _most(120, 0.26 * width));

  /// The toy that sits out, on the left of the one that comes back.
  static Stand bench(double width) =>
      (x: 0.31, y: 0.62, height: _most(150, 0.38 * width));

  // How far over its foot an actor reaches in its take, as a multiple of
  // its height: the stamp at the top of its lift, a toy at the start of
  // its fall, a character that arrives. The cast's own numbers.
  static const _stampReach = 1.72, _dropReach = 2.68, _centreReach = 1.34;

  /// The highest point that the actors of a moment reach, in points from
  /// the top of a screen of [size]: a headline must end over it.
  static double stampTop(Size size) =>
      centre(size.width).y * size.height -
      _stampReach * centre(size.width).height;
  static double dropTop(Size size) =>
      toy(size.width).y * size.height - _dropReach * toy(size.width).height;
  static double centreTop(Size size) =>
      centre(size.width).y * size.height -
      _centreReach * centre(size.width).height;

  /// The room between a headline and the actors under it.
  static const headGap = 8.0;

  static double _most(double most, double fit) =>
      fit.floorToDouble() < most ? fit.floorToDouble() : most;

  /// How wide each of the eight toys of a line may be.
  static double linePitch(double width) =>
      (width - Space.s16) / 8 < Sizes.lineToy
      ? (width - Space.s16) / 8
      : Sizes.lineToy;

  /// How long a stage holds the screen at most, by the kind of moment. A
  /// pick and a turn must never make a person wait: the long ones are the
  /// league's stamp and the last pick only.
  static const turnFor = Duration(milliseconds: 480);

  /// A pick: the toy drops at once, and the mascot answers after the
  /// toy's contact. A small or a good pick is back on the page in under a
  /// second. A great pick is the reward, and may run longer.
  static Duration pickFor(String strength) => strength == 'great'
      ? const Duration(milliseconds: 1400)
      : const Duration(milliseconds: 900);

  /// How long after the toy starts to drop the mascot starts its answer,
  /// from the cast's own clock of the pick.
  static Duration answerAfter(String strength) => switch (strength) {
    'great' => const Duration(milliseconds: 80),
    'good' => const Duration(milliseconds: 215),
    _ => const Duration(milliseconds: 305),
  };
  static const shortFor = Duration(milliseconds: 520);
  static const stampFor = Duration(milliseconds: 1100);

  /// Two changes of the lineup closer than this play as one: the last.
  static const lineupApart = Duration(seconds: 2);

  /// The toys of a line come in one after the other, this far apart.
  static const stagger = Duration(milliseconds: 60);
}

/// The takes that play in place on a page now, outside a staged moment:
/// the mascot of the draft's end, the line of the eight toys. A part
/// that places one says so here, and takes it back when it leaves. The
/// director gives a contact its haptic only when it is of a take that
/// plays now.
abstract final class Takes {
  static final _now = <String, String>{};

  static final _heard = <String, void Function()>{};

  /// The take [cue] starts to play in [slot]. [onHit] hears its contact,
  /// on the frame that shows it: for what the page shows with the haptic.
  static void enter(String slot, String cue, {void Function()? onHit}) {
    _now[slot] = cue;
    if (onHit == null) {
      _heard.remove(slot);
    } else {
      _heard[slot] = onHit;
    }
  }

  /// The part that played [cue] in [slot] left.
  static void leave(String slot, String cue) {
    if (_now[slot] != cue) return;
    _now.remove(slot);
    _heard.remove(slot);
  }

  /// The take in [slot] made its contact: its page hears it.
  static void hit(String slot) => _heard[slot]?.call();

  static bool plays(String slot, String cue) => _now[slot] == cue;

  /// For a test: nothing plays.
  static void reset() {
    _now.clear();
    _heard.clear();
  }
}
