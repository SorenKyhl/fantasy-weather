enum DraftRoster { mine, opponent }

/// Names and states from public/cities.js. Locations are the matching
/// stations in public/data/weather-weekly.json, the web game's map source.
class City {
  const City(this.name, this.state, this.latitude, this.longitude)
    : roster = DraftRoster.mine;

  const City.opponent(this.name, this.state, this.latitude, this.longitude)
    : roster = DraftRoster.opponent;

  final DraftRoster roster;

  final String name, state;
  final double latitude, longitude;

  Map<String, Object> toMap() => {
    'name': name,
    'roster': roster.name,
    'state': state,
    'latitude': latitude,
    'longitude': longitude,
  };
}

const myDraft = <City>[
  City('Buffalo', 'NY', 42.9489, -78.7367),
  City('Seattle', 'WA', 47.4447, -122.3144),
  City('Phoenix', 'AZ', 33.4278, -112.0036),
  City('San Antonio', 'TX', 29.5442, -98.4839),
  City('Miami', 'FL', 25.7881, -80.3169),
  City('Denver', 'CO', 39.8467, -104.6561),
  City('Chicago', 'IL', 41.9603, -87.9317),
  City('New Orleans', 'LA', 29.9975, -90.2778),
];

const opponentDraft = <City>[
  City.opponent('Portland', 'OR', 45.5958, -122.6092),
  City.opponent('Orlando', 'FL', 28.4183, -81.3242),
  City.opponent('Cleveland', 'OH', 41.4133, -81.86),
  City.opponent('Reno', 'NV', 39.5078, -119.7683),
  City.opponent('Kansas City', 'MO', 39.2975, -94.7308),
  City.opponent('Sioux Falls', 'SD', 43.5878, -96.7294),
  City.opponent('Bangor', 'ME', 44.7978, -68.8186),
  City.opponent('Los Angeles', 'CA', 33.9381, -118.3867),
];

/// The index is the platform view's stable identity, including on the far side.
const sampleDraft = <City>[...myDraft, ...opponentDraft];

class CityAnchor {
  const CityAnchor(this.index, this.x, this.y, this.visible);
  final int index;
  final double x, y;
  final bool visible;

  static CityAnchor? parse(Object? data) {
    if (data case {
      'index': int index,
      'x': num x,
      'y': num y,
      'visible': bool visible,
    }) {
      if (index >= 0 &&
          index < sampleDraft.length &&
          x.isFinite &&
          y.isFinite) {
        return CityAnchor(index, x.toDouble(), y.toDouble(), visible);
      }
    }
    return null;
  }
}
