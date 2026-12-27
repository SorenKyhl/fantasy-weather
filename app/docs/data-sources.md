# Image and weather provenance

Checked on 27 December 2026. This is an independent, modified visualization for a game. It is unsuitable for navigation, warnings, operational decisions or scoring. The agencies do not endorse it. No API key, paid plan, account, geolocation or cloud project is involved.

## The Earth

| Input | Use and credit |
| --- | --- |
| NASA Earth Observatory [Blue Marble Next Generation base map](https://science.nasa.gov/earth/earth-observatory/blue-marble-next-generation/base-map/) | MODIS August 2004 composite, 21600 × 10800. A fixed season for the land colors. UTC controls illumination year-round. |
| NASA Earth Observatory [Black Marble](https://science.nasa.gov/earth/earth-observatory/earth-at-night/maps/) | 2016 VIIRS grayscale, 3 km. Warm color and emission computed in the shader. Lights are historical. |
| [Elevation and bathymetry maps](https://science.nasa.gov/earth/earth-observatory/blue-marble-next-generation/topography-bathymetry-maps/) | Jesse Allen, NASA Earth Observatory, from GEBCO_08, British Oceanographic Data Centre. Tangent normals and a water mask are derived from elevation, depth and albedo. Relief is exaggerated. |

NASA generally permits reuse of imagery without a separate copyright notice, including texture maps. Give credit and avoid implied endorsements and protected insignia. See [NASA media guidance](https://www.nasa.gov/nasa-brand-center/images-and-media/) and the [Earth Science FAQ](https://science.nasa.gov/earth/faq/). The [GEBCO Grid terms](https://www.gebco.net/data-products/gridded-bathymetry/terms-of-use) permit free adaptation and distribution, including commercial use, with attribution, no misrepresentation and no implication of endorsement. GEBCO data are supplied as is. The four original files are cached by the developer fetch script, with one download per missing asset and a single delayed retry. No imagery service is polled for terrain at runtime. Reference photos and review thumbnails are documented [separately](reference/README.md).

## Weather the app actually requests

Each service advertises no fees or access constraints in WMS GetCapabilities. Follow the links to inspect each layer's abstract, geographic limits and default observation time. These are **observation times**, independent of when a phone downloads a map.

| Layer and service | Coverage, mapping and limitations | App refresh / freshness ceiling |
| --- | --- | --- |
| [NOAA nowCOAST satellite](https://nowcoast.noaa.gov/geoserver/observations/satellite/ows?service=WMS&version=1.3.0&request=GetCapabilities) · global_longwave_imagery_mosaic | NESDIS global longwave IR mosaic, hourly with advertised latency of 2–3 hours. A 4096 × 2048 JPEG. A warm background per latitude and local thermal contrast estimate cloud thickness. Cold land can resemble cloud, warm low cloud can disappear. Fade toward the edge of coverage around ±73°. The small drift, altitude, shadows and subpixel structure are visual approximations. | 60 min / 6 h |
| [NOAA nowCOAST GOES](https://nowcoast.noaa.gov/geoserver/observations/satellite/ows?service=WMS&version=1.3.0&request=GetCapabilities) · goes_longwave_imagery | NOAA/NASA GOES-19 East and GOES-18 West ABI band 14, 11.2 µm, approximately 2 km every 5 minutes. One fixed 4096 × 2048 JPEG from 135° W to 57° W and 11° N to 50° N. This blends into the older global layer before the limits of valid coverage. Newer global data supersede older regional maps. | 10 min / 45 min |
| [NOAA OpenGeo radar](https://opengeo.ncep.noaa.gov/geoserver/conus/conus_bref_qcd/ows?service=WMS&version=1.3.0&request=GetCapabilities) · conus_bref_qcd | Quality-controlled MRMS base reflectivity in the contiguous US. The service typically advances every 2 minutes. Request one 2048 × 1024 transparent PNG from 130° W to 60° W, 20° N to 55° N. Recover approximate intensity from the [legend](https://opengeo.ncep.noaa.gov/geoserver/conus/conus_bref_qcd/ows?service=WMS&version=1.3.0&request=GetLegendGraphic&format=image%2Fpng&width=500&height=30&layer=conus_bref_qcd), suppress weak returns, then shade blue, cyan and amber in the cloud column. Echo strength does not measure rain totals or phase. | 5 min / 25 min |
| [NOAA nowCOAST lightning](https://nowcoast.noaa.gov/geoserver/observations/lightning_detection/ows?service=WMS&version=1.3.0&request=GetCapabilities) · ldn_lightning_strike_density | NCEP Ocean Prediction Center 15-minute strike density. The abstract explicitly identifies this NOAA Level 5 derivative as suitable for public distribution. No raw Vaisala network observations are used. Partial coverage, approximately 25° S to 80° N, from 110° E east across the Pacific and Americas to 0°. A 2048 × 1024 transparent PNG. Sample active cells with higher weight for intense returns. The flash timing is illustrative. | 15 min / 1 h |

The [National Ocean Service disclaimer](https://oceanservice.noaa.gov/disclaimer.html) permits copying public information unless marked otherwise. [NWS data and appropriate-use policy](https://www.weather.gov/disclaimer) allows use of public data without charge. The underlying US government weather material is not subject to US copyright. Do not claim ownership, endorsement, affiliation or official status for this rendering. The public [radar service](https://radar.weather.gov/) explicitly provides OGC access. Recheck partner rights and delivery terms before a large rollout.

**Rate limits.** The inspected service metadata and guidance give no fixed requests-per-second entitlement. NWS adjusts abuse thresholds, asks users to follow source update frequencies and to leave at least a minute between retries. The app asks for metadata once per interval above and requests one map only when the default UTC advances or no usable cache exists. That is at most 46 requests in a steady hour across all four products. The two satellite layers share the same metadata request when checked together, reducing that upper bound by one. On errors the same full interval still applies. Each layer has one request sequence in flight at a time, with persisted check times. A shared cache would be appropriate before production scale.

**Privacy and outages.** Requests are HTTPS GETs with the generic user agent `ImageClient/1.0`. No cookies, redirects, device names, account data, selected cities, coordinates from the camera or project identifiers are sent. Hosts still see the ordinary network source IP. The renderer validates dimensions and decodes on a worker. A failed update keeps the previous frame. A last-known map in the app's temporary directory survives ordinary launches but can be purged. An offline install starts with the four compressed, dated samples in `assets/weather/`. Current, saved and sample states remain separate for each layer.

### Verification

| Observation | Current bundle, 27 Dec 2026 UTC | First simulator pass, 27 Dec 2026 UTC |
| --- | --- | --- |
| Global IR | 19:00:00 | 18:00:00 |
| Regional GOES | 20:03:00 | Added in the second pass |
| Radar | 20:09:57 | 19:36:18 |
| Lightning density | 19:45:00 | 19:15:00 |

At 19:37 UTC the installed simulator app successfully replaced its three original samples. The first layer comparisons used 18:00:00 global IR, 19:17:59 radar and 19:15:00 lightning. In the second pass, the global IR was already more than an hour older than radar. Introducing GOES narrowed that gap to seven minutes over the contiguous US in the bundled example. The first pass remains reproducible with the assets at commit 5f49fe2.

At 20:15 UTC the simulator loaded the four sources independently. The [live layer panel](captures/four-feeds.jpg) shows GOES at 20:13 and radar at 20:09, within four minutes of each other.

All samples came from timestamped GetMap requests. The program uses only published WMS defaults and stores the actual observation time. Public WMS history is short, so the compressed samples keep comparisons reproducible offline.

### Type

The Flutter controls embed [Nunito](https://github.com/google/fonts/tree/main/ofl/nunito) and [Inter](https://github.com/google/fonts/tree/main/ofl/inter) variable fonts. Both use the SIL Open Font License 1.1. The app includes the unmodified font binaries, their license texts and copyright statements in [assets/fonts](../assets/fonts/).

### Options left out

[NASA GIBS](https://data.nasa.gov/dataset/gibs-web-map-tile-service-wmts) remains a possible source of regional satellite detail. The chosen global mosaic avoids combining multiple geostationary projections in the app. [RainViewer](https://www.rainviewer.com/api.html) would expand radar coverage but adds another provider and conditions. [Open-Meteo](https://open-meteo.com/en/terms) is useful for forecasts. This scene shows observations. [Blitzortung](https://www.blitzortung.org/en/cover_your_area.php) is unnecessary with a publicly distributable density product. The app makes no requests to any of these four.
