import 'bar_values.dart';

export 'bar_values.dart' show BarMetric, DraftRoster, cityId;

enum DuelAid { plain, arc, weather }

/// Comparisons use the points for this place, never inches or degrees.
class DuelBar {
  const DuelBar({
    required this.id,
    required this.points,
    required this.metric,
    this.ring,
  });

  final String id;
  final double points;
  final BarMetric metric;
  final DraftRoster? ring;

  Map<String, Object> toMap() => {
    'id': id,
    'points': points,
    'metric': metric.name,
    if (ring != null) 'ring': ring!.name,
  };
}

enum PairState { settled, cleared }

class PairEvent {
  const PairEvent(this.state, this.left, this.right);

  final PairState state;
  final String left, right;

  static PairEvent? parse(Object? value) {
    if (value case {
      'state': String state,
      'left': String a,
      'right': String b,
    }) {
      for (final phase in PairState.values) {
        if (phase.name == state) return PairEvent(phase, a, b);
      }
    }
    return null;
  }
}
