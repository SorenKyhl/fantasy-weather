import 'bar_values.dart';

export 'bar_values.dart' show BarMetric, DraftRoster, cityId;

enum DuelAid { plain, arc, weather }

/// Optional look-study data. DuelBar.points always remains the city's score.
/// A team bar highlights the city's share. A city bar can light the latest
/// positive change. An unchanged or falling score never earns a bright cap.
class DuelSegment {
  const DuelSegment.team({
    required double leftTotal,
    required double rightTotal,
  }) : _mode = 'team',
       _left = leftTotal,
       _right = rightTotal;

  const DuelSegment.day({required double leftDelta, required double rightDelta})
    : _mode = 'day',
      _left = leftDelta,
      _right = rightDelta;

  final String _mode;
  final double _left, _right;

  Map<String, Object> toMap() => {
    'mode': _mode,
    'left': _left,
    'right': _right,
  };
}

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
