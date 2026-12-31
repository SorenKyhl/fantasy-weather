import 'haptics.dart';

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
    _ => Haptic.rest,
  };

  /// Alone in the middle of the stage.
  static const Stand centre = (x: 0.5, y: 0.62, height: 164);

  /// Two actors side by side: the mascot, and the toy or the second toy.
  static const Stand left = (x: 0.3, y: 0.62, height: 150);
  static const Stand right = (x: 0.7, y: 0.6, height: 120);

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
