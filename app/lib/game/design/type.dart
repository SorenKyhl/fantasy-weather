import 'package:flutter/widgets.dart';

import 'colors.dart';

/// The type scale. Nunito for names, labels, tabs and buttons; Inter for
/// scores and measurements (the `num` styles). Sizes and line heights are
/// the Paper boards' computed values. No screen builds a [TextStyle].
abstract final class Txt {
  /// A name in a list.
  static const body = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 15,
    height: 20 / 15,
    fontVariations: [FontVariation.weight(800)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A group title.
  static const bodyBlack = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 15,
    height: 20 / 15,
    fontVariations: [FontVariation.weight(900)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A paragraph in a card.
  static const bodySoft = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 14,
    height: 20 / 14,
    fontVariations: [FontVariation.weight(700)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A button.
  static const button = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 16,
    height: 20 / 16,
    fontVariations: [FontVariation.weight(900)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A second line under a name.
  static const caption = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 12,
    height: 16 / 12,
    fontVariations: [FontVariation.weight(700)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Today among the day letters.
  static const captionBlack = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 12,
    height: 16 / 12,
    fontVariations: [FontVariation.weight(900)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A legend entry, a label on the globe, a day letter.
  static const captionBold = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 12,
    height: 16 / 12,
    fontVariations: [FontVariation.weight(800)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A picked city in the draft strip.
  static const chip = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 13,
    height: 16 / 13,
    fontVariations: [FontVariation.weight(900)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A city name on its card.
  static const cityTitle = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 28,
    height: 32 / 28,
    fontVariations: [FontVariation.weight(900)],
    letterSpacing: -0.01 * 28,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// The sentence of the app's guess.
  static const guess = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 18,
    height: 26 / 18,
    fontVariations: [FontVariation.weight(800)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// The chance to win.
  static const guessBlack = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 18,
    height: 26 / 18,
    fontVariations: [FontVariation.weight(900)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A league name, a card heading.
  static const heading = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 18,
    height: 24 / 18,
    fontVariations: [FontVariation.weight(900)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// "to" between two scores.
  static const joiner = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 22,
    height: 40 / 22,
    fontVariations: [FontVariation.weight(800)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// One sentence that explains.
  static const lead = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 17,
    height: 24 / 17,
    fontVariations: [FontVariation.weight(800)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// One sentence, heaviest.
  static const leadBlack = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 17,
    height: 24 / 17,
    fontVariations: [FontVariation.weight(900)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// "You" over my score.
  static const linkBlack = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 13,
    height: 18 / 13,
    fontVariations: [FontVariation.weight(900)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// The lead beside my score: "+2.3".
  static const numLead = TextStyle(
    fontFamily: 'Inter',
    fontSize: 13,
    height: 18 / 13,
    fontVariations: [FontVariation.weight(800)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A text link.
  static const link = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 13,
    height: 18 / 13,
    fontVariations: [FontVariation.weight(800)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// The league mark.
  static const mark = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 12,
    height: 14 / 12,
    fontVariations: [FontVariation.weight(900)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A measurement readout for review.
  static const mono = TextStyle(
    fontFamily: 'Inter',
    fontSize: 11,
    height: 15 / 11,
    fontVariations: [FontVariation.weight(600)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// "Saved".
  static const note = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 13,
    height: 16 / 13,
    fontVariations: [FontVariation.weight(800)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// The best city's points.
  static const numBest = TextStyle(
    fontFamily: 'Inter',
    fontSize: 18,
    height: 24 / 18,
    fontVariations: [FontVariation.weight(900)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// An amount beside a bar.
  static const numCallout = TextStyle(
    fontFamily: 'Inter',
    fontSize: 13,
    height: 16 / 13,
    fontVariations: [FontVariation.weight(900)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A measurement in a cell.
  static const numCell = TextStyle(
    fontFamily: 'Inter',
    fontSize: 17,
    height: 22 / 17,
    fontVariations: [FontVariation.weight(800)],
    letterSpacing: -0.02 * 17,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A city's points on its card.
  static const numCity = TextStyle(
    fontFamily: 'Inter',
    fontSize: 40,
    height: 44 / 40,
    fontVariations: [FontVariation.weight(900)],
    letterSpacing: -0.03 * 40,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// The lower score of another game.
  static const numGame = TextStyle(
    fontFamily: 'Inter',
    fontSize: 14,
    height: 18 / 14,
    fontVariations: [FontVariation.weight(700)],
    letterSpacing: -0.02 * 14,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// The higher score of another game.
  static const numGameWin = TextStyle(
    fontFamily: 'Inter',
    fontSize: 14,
    height: 18 / 14,
    fontVariations: [FontVariation.weight(900)],
    letterSpacing: -0.02 * 14,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A guess in My cities.
  static const numGuess = TextStyle(
    fontFamily: 'Inter',
    fontSize: 16,
    height: 22 / 16,
    fontVariations: [FontVariation.weight(800)],
    letterSpacing: -0.02 * 16,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A guess at the top of a sheet.
  static const numHero = TextStyle(
    fontFamily: 'Inter',
    fontSize: 30,
    height: 34 / 30,
    fontVariations: [FontVariation.weight(900)],
    letterSpacing: -0.02 * 30,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A score inside a sentence.
  static const numInline = TextStyle(
    fontFamily: 'Inter',
    fontSize: 15,
    height: 20 / 15,
    fontVariations: [FontVariation.weight(900)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A final inside the guess.
  static const numInlineLarge = TextStyle(
    fontFamily: 'Inter',
    fontSize: 18,
    height: 26 / 18,
    fontVariations: [FontVariation.weight(900)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Points in a label on the globe.
  static const numLabel = TextStyle(
    fontFamily: 'Inter',
    fontSize: 12,
    height: 16 / 12,
    fontVariations: [FontVariation.weight(800)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A place in the table.
  static const numPlace = TextStyle(
    fontFamily: 'Inter',
    fontSize: 13,
    height: 18 / 13,
    fontVariations: [FontVariation.weight(700)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// The result's scores.
  static const numResult = TextStyle(
    fontFamily: 'Inter',
    fontSize: 34,
    height: 40 / 34,
    fontVariations: [FontVariation.weight(900)],
    letterSpacing: -0.03 * 34,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// The lower points of a row.
  static const numRow = TextStyle(
    fontFamily: 'Inter',
    fontSize: 17,
    height: 22 / 17,
    fontVariations: [FontVariation.weight(700)],
    letterSpacing: -0.02 * 17,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// The higher points of a row.
  static const numRowWin = TextStyle(
    fontFamily: 'Inter',
    fontSize: 17,
    height: 22 / 17,
    fontVariations: [FontVariation.weight(900)],
    letterSpacing: -0.02 * 17,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A team score.
  static const numScore = TextStyle(
    fontFamily: 'Inter',
    fontSize: 26,
    height: 30 / 26,
    fontVariations: [FontVariation.weight(900)],
    letterSpacing: -0.02 * 26,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A guess in the swap sheet.
  static const numSwap = TextStyle(
    fontFamily: 'Inter',
    fontSize: 15,
    height: 22 / 15,
    fontVariations: [FontVariation.weight(800)],
    letterSpacing: -0.02 * 15,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A record in the table.
  static const numTable = TextStyle(
    fontFamily: 'Inter',
    fontSize: 14,
    height: 18 / 14,
    fontVariations: [FontVariation.weight(700)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Points in the table.
  static const numTableBold = TextStyle(
    fontFamily: 'Inter',
    fontSize: 14,
    height: 18 / 14,
    fontVariations: [FontVariation.weight(800)],
    letterSpacing: -0.02 * 14,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// The number of an open pick.
  static const numTiny = TextStyle(
    fontFamily: 'Inter',
    fontSize: 11,
    height: 14 / 11,
    fontVariations: [FontVariation.weight(800)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// The title of a page above a tab.
  static const pageTitle = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 20,
    height: 26 / 20,
    fontVariations: [FontVariation.weight(900)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// "You won."
  static const result = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 72,
    height: 76 / 72,
    fontVariations: [FontVariation.weight(900)],
    letterSpacing: -0.03 * 72,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A name in a tall row.
  static const row = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 16,
    height: 22 / 16,
    fontVariations: [FontVariation.weight(800)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// The title of a tab.
  static const screenTitle = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 26,
    height: 32 / 26,
    fontVariations: [FontVariation.weight(900)],
    letterSpacing: -0.01 * 26,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// The headline of a first-run screen: capitals, slanted.
  static const headline = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 40,
    height: 42 / 40,
    fontStyle: FontStyle.italic,
    fontVariations: [FontVariation.weight(900)],
    letterSpacing: -0.02 * 40,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A scoring rule on one line: "0.2 in = 1 point".
  static const rule = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 30,
    height: 36 / 30,
    fontVariations: [FontVariation.weight(900)],
    letterSpacing: -0.01 * 30,
    color: Ink.text,
    decoration: TextDecoration.none,
  );

  /// The amount on a rule card: "0.2 in". And an invite code.
  static const amount = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 28,
    height: 32 / 28,
    fontVariations: [FontVariation.weight(900)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A city name in the swap sheet.
  static const sheetTitle = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 26,
    height: 28 / 26,
    fontVariations: [FontVariation.weight(900)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Small text: a banner, a name beside a score.
  static const small = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 14,
    height: 18 / 14,
    fontVariations: [FontVariation.weight(800)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Small text, heaviest: "You", the chosen weather.
  static const smallBlack = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 14,
    height: 18 / 14,
    fontVariations: [FontVariation.weight(900)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A tab label.
  static const tab = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 11,
    height: 14 / 11,
    fontVariations: [FontVariation.weight(800)],
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A place tag and a column label, in capitals.
  static const tag = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 10,
    height: 14 / 10,
    fontVariations: [FontVariation.weight(900)],
    letterSpacing: 0.08 * 10,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// A large tag and a pill in capitals.
  static const tagLarge = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 11,
    height: 14 / 11,
    fontVariations: [FontVariation.weight(900)],
    letterSpacing: 0.08 * 11,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// The YOU tag.
  static const tagTiny = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 10,
    height: 14 / 10,
    fontVariations: [FontVariation.weight(900)],
    letterSpacing: 0.06 * 10,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// "Your turn".
  static const turn = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 28,
    height: 34 / 28,
    fontVariations: [FontVariation.weight(900)],
    letterSpacing: -0.01 * 28,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Another team's turn in the draft.
  static const turnQuiet = TextStyle(
    fontFamily: 'Nunito',
    fontSize: 20,
    height: 34 / 20,
    fontVariations: [FontVariation.weight(900)],
    letterSpacing: -0.01 * 20,
    color: Ink.text,
    decoration: TextDecoration.none,
    leadingDistribution: TextLeadingDistribution.even,
  );
}

extension Tint on TextStyle {
  /// The same style in another colour role.
  TextStyle tint(Color color) => copyWith(color: color);

  /// The same style with every digit one width, for a number that changes.
  TextStyle get tabular =>
      copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
}
