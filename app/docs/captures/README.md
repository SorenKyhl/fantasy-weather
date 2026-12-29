# Earth studies

Originals are 1206 × 2622 pixels from an iPhone 18 Pro simulator. This directory contains reduced previews, three charts and compressed device traces. The camera, sun and data are held constant **within each pair**. Each comparison is an actual rendered frame. No compositing or color grading was applied to the screenshots.

[NASA comparisons](#photographic-comparisons) · [Lighting and detail before and after](look/) · [Original layer sequence](#six-layers)

## Media folder

The full review lives in `~/orchestrate/fantasy-weather/media/` on the host Mac. Paths starting with `media/` below refer to that folder. It contains the original JPEGs, recordings, simulator measurements and copies of the iPhone reports. The [local gallery](../../tool/preview.mjs) reads from that directory. A fresh checkout shows the selected previews and the two zoom comparisons.

From `app/`, run `HOST=0.0.0.0 PORT=4317 npm start` on a trusted network. Set `GLOBE_MEDIA` to use a different archive. The directory must contain `globe.mp4`, `bars.mp4` and `motion.mp4` at the top level. Restart the gallery after changing it.

The iPhone CSV and JSON files here are compressed individually with gzip. The [bar checker](../../tool/check-bars.py) and [motion checker](../../tool/check-motion.py) accept gzip or plain text. To read a report without extracting it, run `gzip -dc docs/captures/iphone-bars-full.json.gz` from `app/`.

## Head to head

The [duel study](../duel.md) explains the camera and altitude arc. In the gallery, open [Duels](../../tool/preview.html#duels) to watch the 13-second approach, row changes and return. The film uses the final globe treatment without the game header or caption.

- `media/globe/duel/final/` contains `arc.mp4`, its event timeline, 18 stills and a second set with the screen insets marked. `media/duel-study/` holds the preceding comparison of three elevations and three treatments.
- `media/globe/values/` shows the changing lineup, daily totals, substitute and touch inset. See the [Flutter channel checks](../globe-channel.md#simulator-integration).
- `media/globe/system/` includes the system menu and share sheet checks. The `real*.jpg` series follows touches in the game, from Bangor to the week picker and a pan to Columbus. `app-icon.jpg` shows the iOS Home Screen after the first launch.

## City weather

[Weather at the bar](../city-weather.md) has the observations, timing tables and reproduction commands. The [local gallery](../../tool/preview.html#city-weather) links to the 11.63-second silent B flight and the three close views. Use the gallery server above to play it on the same Wi-Fi.

- `media/globe/weather/final/` contains `B.mp4` (804 × 1748, 60 fps), 18 full-size stills, and the Reduce Motion checks. The historical comparison in `media/weather-study/` has all 54 stills and three recordings. Source credits are in `media/weather-refs/SOURCES.md`.
- `media/globe/weather/92c1392/` contains the simulator and device traces. The [compressed phone evidence](iphone-city/92c1392/) also includes the two 100× pans and the 18-second pinch sequence. The [earlier set](iphone-city/c4b025b/) shows full-detail weather while the phone was nominal.
- `media/globe/acceptance/92c1392/` has the original reports, compressed traces and analysis of the 100× routes and camera motion. `media/globe/acceptance/9a7aa96/rehearsal/` holds the simulator's four quality transition captures.

## Satellite detail

The [San Francisco day](zoom-sf.jpg) and [New York night](zoom-ny.jpg) plates compare the bundled and streamed images at 6.35×, 30× and 100×. Each plate shows equal centre crops. Full-height originals, including the sky, are under `media/globe/sharpness/`. See the [lens notes](../sharpness.md) for the exact poses and timing procedure.

## City bars

Watch the City bars recording (`media/bars.mp4`) · 22.63 seconds · silent H.264 · 804 × 1748 at 60 fps. The [touch script](../../tool/record-simulator.py) opens the switch (`media/bars-controls.jpg`), selects Buffalo, compares the week and season, flies toward the Gulf and selects New Orleans. The [design notes](../city-bars.md) explain the white line and the distinction between zero and missing reports.

### December 27, 23:14 UTC

The recording, three study frames and all eight NASA comparisons use `0f2c19a`. The three frames below come from the full-size simulator recording. Weather at launch (`media/study-weather.jpg`) shows NOAA infrared at 22:00 UTC, US satellite at 23:08, radar at 23:10 and strike density at 22:45. The flash timing is simulated.

| Opening view | Weekly rain | New Orleans, 2.67 in vs 0.63 in |
| --- | --- | --- |
| `media/study-home.jpg` | `media/study-orbit.jpg` | `media/study-skyline.jpg` |

### Rendering quality

Open **Layers → Camera → Rendering quality** (`media/globe/quality/camera.jpg`). The [current comparison](../automatic-quality.md) includes both 100× views. The archived captures below used the earlier whole-drawable setting. See the [five-minute comparison](../sustained.md) for that build.

| View | Full · 3× | Efficient · 2× |
| --- | --- | --- |
| Draft at 21:16 UTC | `media/quality-homeA.jpg` | `media/quality-homeB.jpg` |
| Gulf at 23:20 UTC | `media/quality-gulfA.jpg` | `media/quality-gulfB.jpg` |

For the latest tests run `bash tool/capture-quality.sh "$SIM"` from `app/`. The historical two-column examples used `beb8f82`, once with `SIMCTL_CHILD_GLOBE_ENABLE=cityBars` and once with `cityBars,efficient`.

### Clean backgrounds and City bars studies

| Orbit | Tilted skyline | Night |
| --- | --- | --- |
| [![Week rain](bars-orbit.jpg)](bars-orbit.jpg) | [![New Orleans selected](bars-skyline.jpg)](bars-skyline.jpg) | [![Night over the Gulf](bars-night.jpg)](bars-night.jpg) |
| **Buffalo this week** | **Buffalo this season** | **Temperature** |
| `media/bars-snow.jpg` | `media/bars-season.jpg` | `media/bars-temperature.jpg` |

The four clean backgrounds and the [Earth tab](layers-earth.jpg) use the final simulator build `beb8f82` at 3×. The camera matches each original. The [bundled maps](../data-sources.md#verification) and a fixed sun on December 27 keep lighting and weather steady. Use [capture mode](../../tool/capture-simulator.sh) with elapsed time 1 s. For the bars, enable `cityBars` and use weekly rain.

| View | Latitude, longitude, zoom | UTC |
| --- | --- | --- |
| [Five-city skyline](bars-overview.jpg) and [New Orleans selected](bars-skyline.jpg) | 29, −92.6, 4.97× | 22:05:25 |
| [Globe](hero-live.jpg) | 25, −73, 1× | 19:55:40 |
| [Draft in orbit](bars-orbit.jpg) | 6, −86.5, 1× | 22:05:11 |
| [Layers → Earth](layers-earth.jpg) | 25.5636, −82.7644, 1× | 19:54:30 |

For New Orleans, tap its column at (248, 331) points after capturing the unselected skyline. For the panel, use `GLOBE_MODE=offline` and open Layers → Earth. The sheet shifts the camera upward. The two night studies use saved observations and a fixed sun at 01:46 UTC for the skyline and 03:40 UTC for season rain from orbit (`media/bars-night-orbit.jpg`). The numerical comparisons always use the same bundled draft.

| Off | On |
| --- | --- |
| `media/layers/07-city-bars-a.jpg` | `media/layers/07-city-bars-b.jpg` |

The [comparison script](../../tool/compare-layers.sh) adds this pair after the six lighting and weather stages. Both frames use 29° N, 92.6° W, 4.97× and 22:15 UTC on December 27, 2026. In a separate check looking toward 27° S, 98° E, all stations were on the far side. The RGB frames with and without columns matched pixel for pixel.

## Camera motion

Watch the limit test (`media/motion.mp4`) · Zoom and velocity on the iPhone (`media/iphone-motion.svg`) · [Verification and frame logs](../camera-motion.md). The 16-second simulator study goes past both bounds, releases a moving pinch, changes flight destination and catches the camera during a flight. The older tour below predates the updated camera.

## Live simulator pass

Watch the continuous simulator recording (`media/globe.mp4`) · 28 seconds · silent H.264 · 804 × 1748. The tour selects Buffalo, flies to the storm, tests the upper zoom limit, drags, zooms out, crosses to Europe, double-taps into the night lights and enables GFS wind. The [touch script](../../tool/record-simulator.py) sends the gestures to iOS. A separate run captured the frame timings. Video cadence depends on the screen recorder.

The 20:45 UTC session on 27 December 2026 used the real clock and downloaded maps. The weather controls (`media/live-observations.jpg`) show global infrared at 19:00, GOES at 20:33, US radar at 20:42 and lightning density at 20:30 UTC. The footer prioritizes the nearest useful active feed, switching from US radar to global clouds or wind outside the US view. A camera preset (`media/live-viewpoints.jpg`) changes the viewing direction while the sun keeps moving with UTC.

| Opening | Buffalo selected | Fly to city |
| --- | --- | --- |
| `media/live-home.jpg` | `media/live-buffalo.jpg` | `media/live-focus.jpg` |
| **Pinch to the horizon** | **Dusk** | **Night** |
| `media/live-zoom.jpg` | `media/live-dusk.jpg` | `media/live-shadow.jpg` |

Unobstructed live still for interface design (`media/live-clean.jpg`) · Measurement controls (`media/layers-camera.jpg`) · Optional forecast (`media/wind-forecast.jpg`)

## Photographic comparisons

Full-size pairs are in `media/compare/`. NASA is on the left, the iPhone 18 Pro simulator on the right. [Sources and credits](../reference/README.md) include the two app references, linked at the end of the table.

[![Eight NASA targets paired with simulator captures](compare/contact-sheet.jpg)](compare/contact-sheet.jpg)

The [capture script](../../tool/reference-study.sh) records each camera pose and solar date, disables radar and lightning, and uses the same bundled December weather even for spring lighting. Run `tool/reference-study.sh "$SIM"` from `app/` to create a new set under `.cache/`. The [layout tool](../../tool/reference-sheet.swift) crops the viewport, crops the black margins on EPIC and scales both images to a shared aspect ratio. No grade, paint or added light. The camera retains its north-up orientation and the original shots have different seasons, exposures and cloud patterns.

| Full comparison | Simulator view | What to compare |
| --- | --- | --- |
| 01 · Blue Marble (`media/compare/01-blue-marble.jpg`) | Americas, 0.90× | Continent scale, the Gulf shelf, the color of open water. The perspective camera shows more of the sphere. |
| 02 · Black Marble (`media/compare/02-black-marble.jpg`) | Americas, 0.87× | The faint dark edge, its lit crescent and the separation of cities. |
| 03 · City lights (`media/compare/03-iss-night.jpg`) | Anatolia, 6.35× | Amber lights through thin cloud, dark shoreline and gaps between towns. The scene has no moon reflection. |
| 04 · Cloud tops (`media/compare/04-iss-clouds.jpg`) | North Pacific, 6.33× | The thin blue horizon and cloud ridges at different depths. Infrared imagery limits surface detail. |
| 05 · Ocean reflection (`media/compare/05-iss-glint.jpg`) | South Pacific, 4.35× | Compare the width of the pale reflection as it crosses gaps in the clouds. |
| 06 · Twilight (`media/compare/06-iss-twilight.jpg`) | Pacific dawn, 6.35× | The last warm light on high clouds near the boundary between day and night. |
| 07 · Orbital sunset (`media/compare/07-iss-limb.jpg`) | North Atlantic, 6.30× | Warm light below a thin blue line against black space. |
| 08 · DSCOVR EPIC (`media/compare/08-epic.jpg`) | Central America, 0.87× | White cloud texture and reduced contrast toward the disc edge. |
| [Living Earth](https://www.livingearthapp.com/) | `media/storm.jpg` | **09 · Precipitation.** Radar follows the cloud structure. Muted cyan leaves the surrounding storm visible. This is reflectivity, with no rain or snow classification. |
| [earth](https://earth.nullschool.net/) | `media/wind-b.jpg` | **10 · Flow.** Short wind trails recede into the horizon. The optional layer trades some photographic clarity for visible circulation. |

## Six layers

Both sides of the six pairs below use `beb8f82`. The [comparison script](../../tool/compare-layers.sh) reproduces this sequence with the bundled observations. Run `tool/compare-layers.sh "$SIM"` from `app/`. It saves new files in an ignored directory.

| Stage | A | B | Change |
| --- | --- | --- | --- |
| 1 | `media/layers/01-surface-a.jpg` | `media/layers/01-surface-b.jpg` | Add terrain normals and ocean reflection to the sunlit base. |
| 2 | `media/layers/02-lights-a.jpg` | `media/layers/02-lights-b.jpg` | Gate Black Marble lights by local sun elevation. |
| 3 | `media/layers/03-atmosphere-a.jpg` | `media/layers/03-atmosphere-b.jpg` | Add Rayleigh and Mie scattering, extinction and a thin blue edge. |
| 4 | `media/layers/04-clouds-a.jpg` | `media/layers/04-clouds-b.jpg` | Reproject infrared onto two altitudes. Shade the tops, ground shadows and twilight edges. |
| 5 | `media/layers/05-overlays-a.jpg` | `media/layers/05-overlays-b.jpg` | Tint the storm column with radar and illuminate a cell near the Bahamas. |
| 6 | `media/layers/06-post-a.jpg` | `media/layers/06-post-b.jpg` | Add selective HDR bloom, star field and vignette. ACES is on throughout. |

The surface pair uses 25° N, 73° W at 19:50 UTC. The light pair uses 35° N, 88° W at 05:02 UTC and 1.6× zoom. The following four pairs share 24° N, 81° W at 22:36 UTC and elapsed time 3.19 seconds, all on 27 December 2026. Each B image from stage three through five becomes A for the next row. The original six development pairs remain in `media/`, outside `media/layers/`. They show earlier shaders, samples and system bars.

## Close inspections

| Comparison | A | B | Reading |
| --- | --- | --- | --- |
| Recent lightning | Off (`media/lightning-off.jpg`) | On (`media/lightning.jpg`) | At 26° N, 77° W and 6.2× the light spreads through the surrounding cloud. Flash locations come from NOAA’s 15-minute strike density map. Flash times are simulated. |
| Global wind | Off (`media/wind-a.jpg`) | On (`media/wind-b.jpg`) | At 19:50 UTC the Atlantic circulation is legible on both the day and night sides. |
| Day detail | Base (`media/detail-a.jpg`) | Streamed (`media/detail-b.jpg`) | Inspect river and coastline edges in the focus area. |
| Night detail | Base (`media/night-detail-a.jpg`) | Streamed (`media/night-detail-b.jpg`) | The extra channel resolves individual pools of light. See Europe (`media/europe.jpg`). |
| IR | Global (`media/satellite-a.jpg`) | With GOES (`media/satellite-b.jpg`) | The newer, finer grid better aligns the US clouds with the radar. |
| Echo | Initial (`media/echo-a.jpg`) | Revised (`media/echo-b.jpg`) | The second treatment reveals more cloud detail within strong echoes. |
| Water | Initial (`media/glint-a.jpg`) | Revised (`media/glint-b.jpg`) | Change the reflection from round to directional. |
| Terrain | Initial (`media/relief-a.jpg`) | Revised (`media/relief-b.jpg`) | Lower relief strength in grazing light. |
| Date line | Before (`media/pacific-before.jpg`) | After (`media/pacific-repaired.jpg`) | Bridge the no-data columns in the global cloud map before building mip levels. |

[Source dates and limitations](../data-sources.md) · [Performance reports](../performance.md) · [Rendering route](../rendering-route.md)
