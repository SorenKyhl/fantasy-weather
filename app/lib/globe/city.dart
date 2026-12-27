/// Names and states from public/cities.js. Locations are the matching
/// stations in public/data/weather-weekly.json, the web game's map source.
class City {
  const City(this.name, this.state, this.latitude, this.longitude);

  final String name, state;
  final double latitude, longitude;

  Map<String, Object> toMap() => {
    'name': name,
    'state': state,
    'latitude': latitude,
    'longitude': longitude,
  };
}

const sampleDraft = <City>[
  City('Buffalo', 'NY', 42.9489, -78.7367),
  City('Seattle', 'WA', 47.4447, -122.3144),
  City('Phoenix', 'AZ', 33.4278, -112.0036),
  City('San Antonio', 'TX', 29.5442, -98.4839),
  City('Miami', 'FL', 25.7881, -80.3169),
  City('Denver', 'CO', 39.8467, -104.6561),
  City('Chicago', 'IL', 41.9603, -87.9317),
  City('New Orleans', 'LA', 29.9975, -90.2778),
];
