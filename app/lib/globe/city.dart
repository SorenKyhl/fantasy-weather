enum DraftRoster { mine, opponent, none }

/// The stable city_id used by the scorer and the backend, e.g. st-louis.
String cityId(String name) =>
    name.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-');

/// Names, state codes and station coordinates follow backend/data/cities.json.
/// Keep globe order independent of pool order to preserve the sample teams.
class City {
  const City(this.name, this.state, this.latitude, this.longitude)
    : roster = DraftRoster.mine;

  const City.opponent(this.name, this.state, this.latitude, this.longitude)
    : roster = DraftRoster.opponent;

  const City.neutral(this.name, this.state, this.latitude, this.longitude)
    : roster = DraftRoster.none;

  final DraftRoster roster;
  String get id => cityId(name);

  final String name, state;
  final double latitude, longitude;

  Map<String, Object> toMap() => {
    'id': id,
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

/// Keep the original platform indices. The remaining stations follow the
/// catalog order. tool/city-bars.test.mjs checks all 72 against the scorer.
const globeCities = <City>[
  ...sampleDraft,
  City.neutral('Boston', 'MA', 42.3606, -71.0097),
  City.neutral('Minneapolis', 'MN', 44.8853, -93.2314),
  City.neutral('Salt Lake City', 'UT', 40.7706, -111.965),
  City.neutral('Atlanta', 'GA', 33.6297, -84.4422),
  City.neutral('Fargo', 'ND', 46.9242, -96.812),
  City.neutral('Las Vegas', 'NV', 36.0719, -115.1633),
  City.neutral('Pittsburgh', 'PA', 40.4847, -80.2144),
  City.neutral('San Francisco', 'CA', 37.6197, -122.3656),
  City.neutral('Detroit', 'MI', 42.2311, -83.3311),
  City.neutral('Nashville', 'TN', 36.1106, -86.6881),
  City.neutral('Boise', 'ID', 43.5669, -116.2406),
  City.neutral('Albuquerque', 'NM', 35.0419, -106.6156),
  City.neutral('New York', 'NY', 40.7789, -73.9692),
  City.neutral('Raleigh', 'NC', 35.8922, -78.7819),
  City.neutral('Houston', 'TX', 29.9844, -95.3608),
  City.neutral('Billings', 'MT', 45.8072, -108.5461),
  City.neutral('Omaha', 'NE', 41.3119, -95.9019),
  City.neutral('Spokane', 'WA', 47.6217, -117.5281),
  City.neutral('Tampa', 'FL', 27.9633, -82.54),
  City.neutral('El Paso', 'TX', 31.8122, -106.3775),
  City.neutral('Milwaukee', 'WI', 42.955, -87.9044),
  City.neutral('Philadelphia', 'PA', 39.8733, -75.2269),
  City.neutral('Dallas', 'TX', 32.8975, -97.0219),
  City.neutral('San Diego', 'CA', 32.7336, -117.1831),
  City.neutral('Burlington', 'VT', 44.4683, -73.15),
  City.neutral('Cheyenne', 'WY', 41.1519, -104.8061),
  City.neutral('Charleston', 'SC', 32.8994, -80.0408),
  City.neutral('St. Louis', 'MO', 38.7525, -90.3733),
  City.neutral('Syracuse', 'NY', 43.1111, -76.1039),
  City.neutral('Rochester', 'NY', 43.1172, -77.6753),
  City.neutral('Erie', 'PA', 42.0803, -80.1822),
  City.neutral('Duluth', 'MN', 46.8369, -92.2097),
  City.neutral('Indianapolis', 'IN', 39.7075, -86.2803),
  City.neutral('Columbus', 'OH', 39.9906, -82.8769),
  City.neutral('Washington', 'DC', 38.8472, -77.0344),
  City.neutral('Caribou', 'ME', 46.8706, -68.0172),
  City.neutral('Charlotte', 'NC', 35.2225, -80.9544),
  City.neutral('Memphis', 'TN', 35.0564, -89.9864),
  City.neutral('Jacksonville', 'FL', 30.4847, -81.7019),
  City.neutral('Mobile', 'AL', 30.6794, -88.24),
  City.neutral('Austin', 'TX', 30.3208, -97.7603),
  City.neutral('Oklahoma City', 'OK', 35.3883, -97.6003),
  City.neutral('Tucson', 'AZ', 32.1317, -110.9564),
  City.neutral('Sacramento', 'CA', 38.5067, -121.4961),
  City.neutral('Anchorage', 'AK', 61.1692, -150.0278),
  City.neutral('Fairbanks', 'AK', 64.8031, -147.8761),
  City.neutral('Juneau', 'AK', 58.3539, -134.5561),
  City.neutral('Honolulu', 'HI', 21.3239, -157.9394),
  City.neutral('Savannah', 'GA', 32.1314, -81.2022),
  City.neutral('Richmond', 'VA', 37.5117, -77.3233),
  City.neutral('Birmingham', 'AL', 33.5656, -86.745),
  City.neutral('Tulsa', 'OK', 36.1986, -95.8783),
  City.neutral('Madison', 'WI', 43.1406, -89.3453),
  City.neutral('Des Moines', 'IA', 41.5339, -93.6531),
  City.neutral('Louisville', 'KY', 38.1775, -85.7308),
  City.neutral('Cincinnati', 'OH', 39.0444, -84.6725),
];

final Map<String, int> globeCityIndex = Map.unmodifiable({
  for (final (index, city) in globeCities.indexed) city.id: index,
});

class CityAnchor {
  const CityAnchor(this.index, this.x, this.y, this.visible);
  final int index;
  City get city => globeCities[index];
  String get id => city.id;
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
          index < globeCities.length &&
          (data['id'] == null
              ? index < sampleDraft.length
              : data['id'] == globeCities[index].id) &&
          x.isFinite &&
          y.isFinite) {
        return CityAnchor(index, x.toDouble(), y.toDouble(), visible);
      }
    }
    return null;
  }
}
