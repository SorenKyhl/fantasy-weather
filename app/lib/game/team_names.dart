import 'backend/session.dart';

/// Names that the app offers before the server's own come, and when the
/// server gives none: a team name from the person's name and a weather
/// word, and names for a league. Plain lists: no network and no wait.
abstract final class NameIdeas {
  static const _teams = [
    '{first}’s Flurries',
    'Hurricane {first}',
    '{last} Pressure',
    'Partly {first}',
    '{first} Front',
    'Polar {last}',
    '{first}’s Squall',
    'Cloudy with {first}',
    '{last} Effect',
    'Tropical {first}',
    '{first} Vortex',
    'Chance of {last}',
  ];

  static const _plain = [
    'Lake Effect Mob',
    'Squall Line',
    'Heat Dome',
    'Dew Point Dynasty',
    'Graupel Gang',
    'Polar Vortex',
  ];

  /// Names for a league.
  static const leagues = [
    'Porch Forecasters',
    'Snow Day Society',
    'The Cold Front',
    'Jet Stream League',
    'Cloud Nine',
    'Storm Chasers',
  ];

  /// The [n]th team name for [person] that fits a row and is not in
  /// [not]. With no name to play on, a plain one.
  static String team(String person, int n, {Iterable<String> not = const []}) {
    final words = person.trim().split(RegExp(r'\s+'))
      ..removeWhere((word) => word.isEmpty);
    final first = words.isEmpty ? '' : words.first;
    final last = words.length > 1 ? words.last : first;
    final all = [
      if (first.isNotEmpty)
        for (final shape in _teams)
          shape.replaceAll('{first}', first).replaceAll('{last}', last),
      ..._plain,
    ].where((name) => name.length <= Session.nameLimit && !not.contains(name));
    final fit = all.isEmpty ? _plain : all.toList();
    return fit[n % fit.length];
  }
}
