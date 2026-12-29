import '../weather/source.dart';

const satelliteCredit =
    'EOxCloudless https://cloudless.eox.at by EOX IT Services GmbH '
    '(Contains modified Copernicus Sentinel data 2016 & 2017)';
const satelliteLicense =
    'Color and lighting adapted under CC BY 4.0\nhttps://creativecommons.org/licenses/by/4.0/';

/// Each name is also a key in the native Look configuration.
enum Effect {
  clouds('Clouds', layer: WeatherLayer.clouds),
  goes('US satellite', parent: clouds, layer: WeatherLayer.goes),
  radar('US radar', layer: WeatherLayer.radar),
  lightning(recentLightningLabel, layer: WeatherLayer.lightning),
  wind('Surface wind', layer: WeatherLayer.wind),
  cityWeather('City weather'),
  shadows('Cloud shadows', parent: clouds),
  parallax('Cloud parallax', parent: clouds),
  crests('Sunlit cloud edges', parent: clouds),
  fineClouds('Fine cloud structure', parent: clouds),
  drift('Cloud drift', parent: clouds),
  cities('City markers'),
  cityBars('City bars'),
  night('City lights'),
  terrain('Terrain relief'),
  detail('Surface detail'),
  network('Stream satellite detail', parent: detail),
  water('Ocean glint'),
  fresnel('Water Fresnel', parent: water),
  atmosphere('Atmosphere'),
  rayleigh('Rayleigh scattering', parent: atmosphere),
  mie('Mie scattering', parent: atmosphere),
  aerial('Aerial perspective', parent: atmosphere),
  limb('Blue limb glow', parent: atmosphere),
  twilight('Twilight color', parent: atmosphere),
  sunset('Sunset limb', parent: atmosphere),
  tone('ACES tone mapping'),
  bloom('Bloom'),
  stars('Stars'),
  vignette('Vignette'),
  tilt('Horizon tilt'),
  rotation('Idle rotation'),
  inertia('Camera momentum'),
  elastic('Elastic zoom limits'),
  flight('Fly to a point'),
  haptics('Haptics');

  const Effect(this.label, {this.parent, this.layer});
  final String label;
  final WeatherLayer? layer;
  final Effect? parent;

  bool get moves => switch (this) {
    rotation || lightning || wind || drift || flight || inertia => true,
    _ => false,
  };
}

enum RenderQuality {
  automatic('Automatic'),
  full('Full'),
  efficient('Efficient');

  const RenderQuality(this.label);
  final String label;
}

enum ControlPanel { hidden, layers, cities }
