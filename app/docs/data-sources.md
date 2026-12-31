# Image and weather provenance

Paths starting with `media/` refer to the [media folder](captures/README.md#media-folder) at `~/orchestrate/fantasy-weather/media/` on the host Mac.

Sources checked on 27 December 2026. Device observations continued into 28 December UTC. This is an independent, modified visualization for a game. It is unsuitable for navigation, warnings, operational decisions or scoring. The agencies do not endorse it. The public imagery and weather providers require no API key or location permission for these requests. Since 31 December the iOS client uses the game’s Firebase project to receive shared maps.

**Recent lightning** in the Weather panel (`media/globe/lightning/panel.jpg`) explains the 15-minute observation window. With this layer alone enabled, the footer (`media/globe/lightning/footer.jpg`) shows the map source state and UTC time below the name. A flash illustrates activity somewhere in a cell. Both the flash timing and the exact location within that area are simulated.

## The Earth

| Input | Use and credit |
| --- | --- |
| NASA Earth Observatory [Blue Marble Next Generation base map](https://science.nasa.gov/earth/earth-observatory/blue-marble-next-generation/base-map/) | MODIS August 2004 composite, 21600 × 10800. A fixed season for the land colors. UTC controls illumination year-round. |
| NASA Earth Observatory [Black Marble](https://science.nasa.gov/earth/earth-observatory/earth-at-night/maps/) | 2016 VIIRS grayscale, 3 km. Warm color and emission computed in the shader. Lights are historical. |
| [Elevation and bathymetry maps](https://science.nasa.gov/earth/earth-observatory/blue-marble-next-generation/topography-bathymetry-maps/) | Jesse Allen, NASA Earth Observatory, from GEBCO_08, British Oceanographic Data Centre. Tangent normals and a water mask are derived from elevation, depth and albedo. Relief is exaggerated. |

NASA generally permits reuse of imagery without a separate copyright notice, including texture maps. Give credit and avoid implied endorsements and protected insignia. See [NASA media guidance](https://www.nasa.gov/nasa-brand-center/images-and-media/) and the [Earth Science FAQ](https://science.nasa.gov/earth/faq/). The [GEBCO Grid terms](https://www.gebco.net/data-products/gridded-bathymetry/terms-of-use) permit free adaptation and distribution, including commercial use, with attribution, no misrepresentation and no implication of endorsement. GEBCO data are supplied as is. The four original files are cached by the developer fetch script, with one download per missing asset and a single delayed retry. These bundled textures remain available at every zoom. Reference photos and review thumbnails are documented [separately](reference/README.md).

## Zoomed satellite imagery

Checked 28 December 2026 UTC against [GIBS Web Mercator capabilities](https://gibs.earthdata.nasa.gov/wmts/epsg3857/best/1.0.0/WMTSCapabilities.xml), [Worldview layer configuration](https://worldview.earthdata.nasa.gov/config/wv.json) and the [EOX WMTS catalog](https://tiles.maps.eox.at/wmts/1.0.0/WMTSCapabilities.xml). **Layers → Earth** lists the sources, including the credit below. These are historical ground images. Live observations and the UTC sun have separate clocks.

EOxCloudless [https://cloudless.eox.at](https://cloudless.eox.at) by [EOX IT Services GmbH](https://eox.at) (Contains modified Copernicus Sentinel data 2016 & 2017). Color and lighting adapted under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

| Source and app levels | Rights, coverage and treatment |
| --- | --- |
| Blue Marble Next Generation, z6–7 | MODIS composite, publicly distributed by NASA. GIBS serves this 500 m class product through z8. The app uses it between the bundled maps and Sentinel. [NASA Earthdata license guidance](https://forum.earthdata.nasa.gov/viewtopic.php?t=6540) gives CC0 as the default for NASA-led mission data without a separate restriction. No people, marks or endorsements are included. |
| [Sentinel-2 cloudless 2016](https://cloudless.eox.at/license-non-commercial), z8–11 | The catalog identifies `s2cloudless_3857` as 2016. The [provider FAQ](https://cloudless.eox.at/documentation/faq) specifically permits commercial mobile basemaps on the free 2016 endpoint under CC BY 4.0. At z11 a texel spans about 60 m in San Francisco. Imagery from 2018 onward requires a paid license for commercial use. The app pins the 2016 identifier, rejects redirects and separates its disk cache keys by vintage. |
| [ASTER GDEM V003](https://doi.org/10.5067/ASTER/ASTGTM.003), z6–10 | ASTER GDEM is a product of METI and NASA. NASA/METI/AIST/Japan Spacesystems and US/Japan ASTER Science Team, 2019, NASA EOSDIS LP DAAC. Worldview identifies the GIBS color index as V003 (C1711961296-LPCLOUD). The [V003 policy](https://www.fisheries.noaa.gov/inport/item/59575) allows reuse, sale and redistribution. The earlier V002 redistribution limits do not apply. [Elevation intervals](https://gibs.earthdata.nasa.gov/colormaps/v1.3/ASTER_GDEM_Color_Index.xml) give quantized heights for a Sobel slope estimate. The zero class is a shoreline approximation. Empty tiles preserve the parent. Supplied as is. |
| [Black Marble](https://science.nasa.gov/earth/earth-observatory/earth-at-night/maps/), z6–8 | NASA Earth Observatory, 2016 Suomi NPP VIIRS annual composite. Same NASA reuse terms as the base. The finest public image used here is about 500 m. The shader interprets brightness, suppresses the blue background, then modulates the emission by land reflectance. Individual lights, streets and power conditions cannot be inferred. |

**Attribution and use.** The [credit requirements](https://cloudless.eox.at/documentation/license) allow an information panel in a compact app. In exported images and recordings keep the attribution directly on the media. The streamed capture mode embeds it and the comparison plates repeat it after cropping. Avoid publishing uncredited screenshots of the streamed map. The app offers no raw data export. No account, paid service or key is required.

**Other candidates.** We tested the [NASA and USGS Global WELD annual V031](https://doi.org/10.5067/MEaSUREs/GWELD/GWELDYR.031) 30 m product first. [Landsat rights](https://www.usgs.gov/faqs/are-landsat-data-cloud-still-considered-be-within-public-domain) allow commercial reuse. GIBS serves it up to z12. The 2000 annual mosaic has striped gaps over Tokyo, and earlier epochs have coverage gaps around the US coasts. The 2016 mosaic removed the Tokyo stripes and resolved both US test sites. Residual clouds and seasonal color differences still occur. Single-day MODIS and VIIRS corrected reflectance top out at GIBS z9 and contain old clouds. The public domain [USGS National Map](https://www.usgs.gov/faqs/what-are-terms-uselicensing-map-services-and-data-national-map) sample has flight-strip joins over San Francisco Bay and lacks worldwide coverage.

**Traffic.** The [GIBS download guidance](https://nasa-gibs.github.io/gibs-api-docs/map-library-usage/) sets ceilings of 50 Mbps sustained and 500 concurrent threads for bulk work. [EOX](https://cloudless.eox.at/documentation/faq) specifies fair use with no numeric allowance or uptime guarantee. The prototype shares six jobs including cache hits. Each GIBS request reserves 50 ms in a single start queue and each EOX request reserves 100 ms. New images must be at most 256 KiB and decode to 256 × 256. An 80 MiB least-recently-used cache stores compressed originals in the app sandbox. Unavailable pages retry after 90 s. Connectivity, 429 and server errors also suspend the affected host for at least a minute, respecting longer numeric Retry-After values. There is no background world download. Revisit delivery capacity with EOX before a public launch.

**Privacy.** Requests identify the layer, fixed imagery date where needed, level, row and column. The service can infer the part of the globe on screen and sees the source IP. There is no device location, selected city name, identifier, account, cookie or project detail. The ephemeral tile client sets `ImageClient/1.0` and rejects redirects. Turn off satellite detail to use bundled maps alone. The [lens notes](sharpness.md) cover the renderer and evidence.

## Weather at the bar

Checked 29 December 2026. The [NOAA Aviation Weather Center API](https://aviationweather.gov/data/api/) provides US airport METARs and special reports as JSON. [NWS reuse terms](https://www.weather.gov/disclaimer) permit reuse of US government information in the public domain. The game interprets the reports, uses no agency marks and implies no endorsement. Airport conditions can differ from another part of the city.

[The client](../lib/weather/station.dart) makes one HTTPS GET to `/api/data/metar` with `format=json` and the same 16 public airport codes in a fixed order. It sends the generic user agent `ImageClient/1.0`, with no redirects, credentials, roster order, selection or device location. The API asks clients to space requests, sets a ceiling of 100 per minute and generally limits results to 400. This prototype tries once per ten foreground minutes at most, persists the last attempt across launches and caps a response at 128 KiB. It requires no account or payment. Recheck delivery capacity before public distribution.

The [NWS code key](https://www.weather.gov/media/wrh/mesowest/metar_decode_key.pdf) distinguishes present weather and intensity. Rain and drizzle drive the wet effect. Snow and snow grains drive the flakes. A leading minus, no sign or a plus maps to light, moderate or heavy. Thunder can occur with either. Fog, blowing snow alone, vicinity reports, recent conditions and remarks do not make fresh precipitation. The renderer also accepts a positive recent lightning density cell within 25 km for up to 30 minutes. The map cannot identify a particular bolt. With Surface wind enabled a GFS forecast within six hours of its valid time supplies direction and speed. Otherwise the airport wind drives the slant.

[The native layer](../ios/Runner/CityWeatherSources.swift) expires each airport independently at 90 minutes of real UTC age. A network failure preserves unexpired reports. No matching data means no local effect. An empty response clears the airport reports. Neither a lighting preset, weekly scores nor the global sample images can turn on a storm. Only the explicitly labeled [Storm replay](city-weather.md) and the test routes use the three fixed observations.

## Weather the app actually requests

On iOS the [map delivery path](weather-delivery.md) starts with the public Firestore collection `weather_maps`. The server fetches these maps once for all clients. The app downloads each new picture, verifies its size and digest, then decodes it. Radar arrives as a one-channel PNG containing the shader’s intensities. The original NOAA formats below still apply to server input and the direct fallback. Airport reports and high-resolution Earth tiles keep their separate paths.\n\nEach of the four image services advertises no fees or access constraints in WMS GetCapabilities. Follow the links to inspect each layer's abstract, geographic limits and default observation time. These are **observation times**, independent of when a phone downloads a map.

Clouds are an infrared estimate. The renderer recovers structure inside fronts from the measured brightness field and adds [procedural detail](captures/look/#07--cloud-detail) below the image resolution. Cell shapes, shell altitudes, self-shadowing and drift are visual approximations. No extra requests are needed while zooming.

| Layer and service | Coverage, mapping and limitations | Server check / freshness ceiling |
| --- | --- | --- |
| [NOAA nowCOAST satellite](https://nowcoast.noaa.gov/geoserver/observations/satellite/ows?service=WMS&version=1.3.0&request=GetCapabilities) · global_longwave_imagery_mosaic | NESDIS global longwave IR mosaic, hourly with advertised latency of 2–3 hours. A 4096 × 2048 JPEG. A warm background per latitude and local thermal contrast estimate cloud thickness. Cold land can resemble cloud, warm low cloud can disappear. Fade toward the edge of coverage around ±73°. The small drift, altitude, shadows and subpixel structure are visual approximations. | 60 min / 6 h |
| [NOAA nowCOAST GOES](https://nowcoast.noaa.gov/geoserver/observations/satellite/ows?service=WMS&version=1.3.0&request=GetCapabilities) · goes_longwave_imagery | NOAA/NASA GOES-19 East and GOES-18 West ABI band 14, 11.2 µm, approximately 2 km every 5 minutes. One fixed 4096 × 2048 JPEG from 135° W to 57° W and 11° N to 50° N. This blends into the older global layer before the limits of valid coverage. Newer global data supersede older regional maps. | 10 min / 45 min |
| [NOAA OpenGeo radar](https://opengeo.ncep.noaa.gov/geoserver/conus/conus_bref_qcd/ows?service=WMS&version=1.3.0&request=GetCapabilities) · conus_bref_qcd | Quality-controlled MRMS base reflectivity in the contiguous US. The service typically advances every 2 minutes. Request one 2048 × 1024 transparent PNG from 130° W to 60° W, 20° N to 55° N. Recover approximate intensity from the [legend](https://opengeo.ncep.noaa.gov/geoserver/conus/conus_bref_qcd/ows?service=WMS&version=1.3.0&request=GetLegendGraphic&format=image%2Fpng&width=500&height=30&layer=conus_bref_qcd), suppress weak returns, then shade blue, cyan and amber in the cloud column. Echo strength does not measure rain totals or phase. | 5 min / 25 min |
| [Recent lightning · NOAA nowCOAST](https://nowcoast.noaa.gov/geoserver/observations/lightning_detection/ows?service=WMS&version=1.3.0&request=GetCapabilities) · ldn_lightning_strike_density | **NOAA’s 15-minute density map shows active areas. Flash times are simulated.** The time on screen identifies the observation window. The abstract explicitly identifies this NOAA Level 5 derivative as suitable for public distribution. No raw Vaisala network observations are used. Partial coverage, approximately 25° S to 80° N, from 110° E east across the Pacific and Americas to 0°. A 2048 × 1024 transparent PNG. The renderer picks active cells, favoring higher density. A cell represents an area and does not identify individual strike coordinates. | 15 min / 1 h |
| [NOAA NOMADS GFS](https://nomads.ncep.noaa.gov/gribfilter.php?ds=gfs_1p00) · optional wind | Global 10 m eastward and northward winds. One filtered GRIB2 response, 360 × 181, about 154 KiB, for the most recent three-hour boundary. Use the previous completed six-hour cycle and lead +6 or +9 hours. A forecast, with accelerated particle motion for legibility. | 3 h / 6 h, only when enabled |

The [National Ocean Service disclaimer](https://oceanservice.noaa.gov/disclaimer.html) permits copying public information unless marked otherwise. [NWS data and appropriate-use policy](https://www.weather.gov/disclaimer) allows use of public data without charge. The underlying US government weather material is not subject to US copyright. Do not claim ownership, endorsement, affiliation or official status for this rendering. The public [radar service](https://radar.weather.gov/) explicitly provides OGC access. Recheck partner rights and delivery terms before a large rollout.

**Rate limits.** The inspected service metadata and guidance give no fixed requests-per-second entitlement. NWS adjusts abuse thresholds, asks users to follow source update frequencies and to leave at least a minute between retries. When the iOS fallback is needed, the app asks NOAA for metadata at most once per interval above and requests one map only when the default UTC advances or no usable cache exists. That is at most 46 requests in a steady hour across the four WMS products. The two satellite layers share the same metadata request when checked together, reducing that upper bound by one. On errors the same full interval still applies. Each layer has one request sequence in flight at a time, with persisted check times. A healthy Firestore subscription makes no such metadata requests from the phone.

**Wind requests.** The [NOMADS filter instructions](https://nomads.ncep.noaa.gov/info.php?page=gribfilter) ask for a ten-second pause between successive downloads. Wind starts off. With it on, one request every three hours gets both components at once. There is no metadata query, per-tile request or rapid retry. The [GFS data](https://www.nco.ncep.noaa.gov/pmb/products/gfs/) are covered by the NWS terms above. The decoder handles [GRIB2 5.3](https://www.nco.ncep.noaa.gov/pmb/docs/grib2/grib2_doc/grib2_temp5-3.shtml) and [7.3](https://www.nco.ncep.noaa.gov/pmb/docs/grib2/grib2_doc/grib2_temp7-3.shtml) for this grid and checks the forecast run, valid time, height, scan direction and both components. A format change falls back to the prior forecast or bundled grid.

**Weather privacy and outages.** On iOS the Firestore SDK uses the existing project configuration. Anyone can read the public map documents. Picture downloads in dev use the public bucket, whose name identifies the service. The native client sends HTTPS GETs with the generic user agent `ImageClient/1.0`. They include no cookies, account data, location, selected city or camera position. Redirects are rejected. Hosts still see the ordinary network source IP. The renderer validates dimensions and decodes on a worker. A failed update keeps the previous frame. A last-known map in the app's temporary directory survives ordinary launches but can be purged. An offline install starts with the compressed, dated samples in `assets/weather/`. Current, forecast, saved and sample states remain separate for each layer.

### Verification

| Observation | Current bundle, 27 Dec 2026 UTC | First simulator pass, 27 Dec 2026 UTC |
| --- | --- | --- |
| Global IR | 19:00:00 | 18:00:00 |
| Regional GOES | 20:03:00 | Added in the second pass |
| Radar | 20:09:57 | 19:36:18 |
| Recent lightning | 19:45:00 | 19:15:00 |
| GFS wind | 18:00:00 valid time from the 12 UTC run | Added separately |

At 19:37 UTC the installed simulator app successfully replaced its three original samples. The first layer comparisons used 18:00:00 global IR, 19:17:59 radar and 19:15:00 lightning. In the second pass, the global IR was already more than an hour older than radar. Introducing GOES narrowed that gap to seven minutes over the contiguous US in the bundled example. The first pass remains reproducible with the assets at commit 5617b53.

At 20:15 UTC the simulator loaded the four sources independently. The live layer panel (`media/four-feeds.jpg`) shows GOES at 20:13 and radar at 20:09, within four minutes of each other.

At 20:29 UTC the simulator enabled wind (`media/wind-forecast.jpg`) on demand. NOAA returned the 18 UTC forecast and the two wind components matched the independent grid check. Infrared, GOES, radar and lightning maps in the same session carried times of 19:00, 20:23, 20:25:38 and 20:15 UTC respectively.

The signed release build on the iPhone 15 Pro also loaded all four default layers at 21:09 UTC. The renderer confirmed each upload. The app's cache recorded the global cloud observation at 20:00, regional GOES at 21:03, MRMS at 21:05:56 and lightning density at 20:45 UTC. [Device timings](performance.md#initial-hardware-tests) include the live update window.

The phone refreshed MRMS to 21:12:09 without relaunching. After the [final live route](captures/iphone-live.json.gz), its cache held the 21:17:54 radar map and the 21:13 GOES image. The hourly global IR and 15-minute lightning products retained their earlier times.

The phone's cache contained these observations during the [final build tests](sustained.md) on `beb8f82`. The second readback followed the efficient run and the three short tests. Dates and times are UTC.

| Readback | Global IR | Regional GOES | US MRMS | Recent lightning (NOAA) |
| --- | --- | --- | --- | --- |
| After 3× | Dec 27 22:00 | Dec 27 23:43 | Dec 27 23:49:51 | Dec 27 23:30 |
| After 2× and short tests | Dec 27 22:00 | Dec 27 23:53 | Dec 28 00:02:11 | Dec 27 23:45 |

The wind grid on disk was valid at 21:00 UTC on 27 December. These are map times on disk at readback. An individual frame can precede the newest map's arrival. Flash times remain simulated.

The four image samples came from timestamped GetMap requests. The program uses the published WMS defaults and stores the observation time. The GFS sample is the original filtered pair of packed wind fields. Public WMS history is short, so the compressed samples keep comparisons reproducible offline.

### Draft comparisons

[City bars](city-bars.md#which-observations) uses the local scoring archive and reports already in the repository. The generator loads [the scoring calendar and merged weather history](../../public/scoring/replay.js), then calculates a small table of observed amounts, normals and reporting days for the eight stations. It makes no network requests. The draft period stays fixed until the app is rebuilt with newer reports. Missing or ineligible comparisons have no column. The live satellite and radar services cannot change these numbers.

### Type

The Flutter controls embed [Nunito](https://github.com/google/fonts/tree/main/ofl/nunito) and [Inter](https://github.com/google/fonts/tree/main/ofl/inter) variable fonts. Both use the SIL Open Font License 1.1. The app includes the unmodified font binaries, their license texts and copyright statements in [assets/fonts](../assets/fonts/).

### Options left out

The NOAA global cloud mosaic avoids combining multiple geostationary projections in the app. [RainViewer](https://www.rainviewer.com/api.html) would expand radar coverage but adds another provider and conditions. [Open-Meteo](https://open-meteo.com/en/terms) offers forecasts, but a single filtered GFS grid covers the globe. [Blitzortung](https://www.blitzortung.org/en/cover_your_area.php) is unnecessary with a publicly distributable density product. The app makes no requests to these three services.
