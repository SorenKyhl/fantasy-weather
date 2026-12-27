# Earth studies

iPhone 18 Pro simulator, 1206 × 2622 pixels. Select an image to inspect the original. The camera, sun and data are held constant **within each pair**. Each comparison is an actual rendered frame. No compositing or color grading was applied to the screenshots.

## City bars

[Watch the City bars recording](bars.mp4) · 22.65 seconds · silent H.264 · 804 × 1748. The [touch script](../../tool/record-simulator.py) opens the [switch](bars-controls.jpg), selects Buffalo, compares the week and season, flies toward the Gulf and selects New Orleans. The [design notes](../city-bars.md) explain the white line and the distinction between zero and missing reports.

| Orbit | Tilted skyline | Night |
| --- | --- | --- |
| [![Week rain](bars-orbit.jpg)](bars-orbit.jpg) | [![New Orleans selected](bars-skyline.jpg)](bars-skyline.jpg) | [![Night over the Gulf](bars-night.jpg)](bars-night.jpg) |
| **Buffalo this week** | **Buffalo this season** | **Temperature** |
| [![Snow above normal](bars-snow.jpg)](bars-snow.jpg) | [![Snow below normal](bars-season.jpg)](bars-season.jpg) | [![Phoenix temperature departure](bars-temperature.jpg)](bars-temperature.jpg) |

The [five-city skyline](bars-overview.jpg), recording and daytime stills use live maps and UTC on December 27. The two night studies use saved observations and a fixed sun at 01:46 UTC for the skyline and 03:40 UTC for [season rain from orbit](bars-night-orbit.jpg). The numerical comparisons always use the same bundled draft.

| Off | On |
| --- | --- |
| [![Gulf Coast](layers/07-city-bars-a.jpg)](layers/07-city-bars-a.jpg) | [![Gulf Coast with rain columns](layers/07-city-bars-b.jpg)](layers/07-city-bars-b.jpg) |

The [comparison script](../../tool/compare-layers.sh) adds this pair after the six lighting and weather stages. Both frames use 29° N, 92.6° W, 4.97× and 22:15 UTC on December 27, 2026. In a separate check looking toward 27° S, 98° E, all stations were on the far side. The RGB frames with and without columns matched pixel for pixel.

## Camera motion

[Watch the limit test](motion.mp4) · [Zoom and velocity on the iPhone](iphone-motion.svg) · [Verification and frame logs](../camera-motion.md). The 16-second simulator study goes past both bounds, releases a moving pinch, changes flight destination and catches the camera during a flight. The older tour below predates the updated camera.

## Live simulator pass

[Watch the continuous simulator recording](globe.mp4) · 28 seconds · silent H.264 · 804 × 1748. The tour selects Buffalo, flies to the storm, tests the upper zoom limit, drags, zooms out, crosses to Europe, double-taps into the night lights and enables GFS wind. The [touch script](../../tool/record-simulator.py) sends the gestures to iOS. A separate run captured the frame timings. Video cadence depends on the screen recorder.

The 20:45 UTC session on 27 December 2026 used the real clock and downloaded maps. The [weather controls](live-observations.jpg) show global infrared at 19:00, GOES at 20:33, US radar at 20:42 and lightning density at 20:30 UTC. The footer prioritizes the nearest useful active feed, switching from US radar to global clouds or wind outside the US view. A [camera preset](live-viewpoints.jpg) changes the viewing direction while the sun keeps moving with UTC.

| Opening | Buffalo selected | Fly to city |
| --- | --- | --- |
| [![Live US radar](live-home.jpg)](live-home.jpg) | [![Selection ring](live-buffalo.jpg)](live-buffalo.jpg) | [![Storm near Buffalo](live-focus.jpg)](live-focus.jpg) |
| **Pinch to the horizon** | **Dusk** | **Night** |
| [![Tilted view](live-zoom.jpg)](live-zoom.jpg) | [![Atlantic twilight](live-dusk.jpg)](live-dusk.jpg) | [![Night looking toward Asia](live-shadow.jpg)](live-shadow.jpg) |

[Unobstructed live still for interface design](live-clean.jpg) · [Measurement controls](layers-camera.jpg) · [Optional forecast](wind-forecast.jpg)

## Photographic comparisons

The first eight targets are from NASA. The final two show how weather reads in existing visualizations. See [reference credits and original sources](../reference/README.md). The comparisons test the treatment of light and scale. Cloud locations and dates differ.

| Target | Simulator | What to compare |
| --- | --- | --- |
| [![Blue Marble](../reference/01-blue-marble.jpg)](../reference/01-blue-marble.jpg) | [![Orbit over the Americas](wind-a.jpg)](wind-a.jpg) | **01 · Daylight.** The shelf around the Yucatán stands out against darker ocean. The December sun falls farther south than the reference. |
| [![Black Marble](../reference/02-black-marble.jpg)](../reference/02-black-marble.jpg) | [![North American night](night.jpg)](night.jpg) | **02 · Night.** The lake outlines and city corridors read across the disc. Mountain regions stay dark. Wet weather partly obscures the east. |
| [![ISS amber lights](../reference/03-iss-night.jpg)](../reference/03-iss-night.jpg) | [![East Asia near dawn](first-light.jpg)](first-light.jpg) | **03 · Light through cloud.** Amber forms small connected pools. The hottest cores are brighter and softer than the ISS exposure. |
| [![ISS cloud deck](../reference/04-iss-clouds.jpg)](../reference/04-iss-clouds.jpg) | [![North Pacific clouds](cloud-deck.jpg)](cloud-deck.jpg) | **04 · Depth.** Overlapping cloud tops and a narrow blue edge separate the layers. The global IR product limits fine structure. |
| [![ISS glint](../reference/05-iss-glint.jpg)](../reference/05-iss-glint.jpg) | [![Pacific glint](pacific.jpg)](pacific.jpg) | **05 · Water.** The broad reflection breaks as clouds pass over it. Its elongated shape changes with the view. |
| [![NASA twilight](../reference/06-iss-twilight.jpg)](../reference/06-iss-twilight.jpg) | [![California at dusk](last-light.jpg)](last-light.jpg) | **06 · Terminator.** The last direct light warms the ridges and high cloud. The distant mountains lose contrast through the atmosphere. |
| [![ISS limb](../reference/07-iss-limb.jpg)](../reference/07-iss-limb.jpg) | [![Polar horizon](polar-sunrise.jpg)](polar-sunrise.jpg) | **07 · Limb.** Warm light below a thin layer of blue against black space. In this June lighting study, the fixed August land map and December weather are deliberately unchanged. |
| [![EPIC](../reference/08-epic.jpg)](../reference/08-epic.jpg) | [![Earth at dusk](layers/06-post-b.jpg)](layers/06-post-b.jpg) | **08 · Disc edge.** Pale haze lowers contrast near the sunlit edge. The night edge stays dark. |
| [![Living Earth](../reference/09-living-earth.jpg)](../reference/09-living-earth.jpg) | [![US radar](storm.jpg)](storm.jpg) | **09 · Precipitation.** Radar follows the cloud structure. Muted cyan leaves the surrounding storm visible. This is reflectivity, with no rain or snow classification. |
| [![earth](../reference/10-earth.jpg)](../reference/10-earth.jpg) | [![GFS winds](wind-b.jpg)](wind-b.jpg) | **10 · Flow.** Short wind trails recede into the horizon. The optional layer trades some photographic clarity for visible circulation. |

## Six layers

The [comparison script](../../tool/compare-layers.sh) reproduces this sequence with the bundled observations. Run `tool/compare-layers.sh "$SIM"` from `app/`. It saves new files in an ignored directory.

| Stage | A | B | Change |
| --- | --- | --- | --- |
| 1 | [![Base](layers/01-surface-a.jpg)](layers/01-surface-a.jpg) | [![Relief and water](layers/01-surface-b.jpg)](layers/01-surface-b.jpg) | Add terrain normals and ocean reflection to the sunlit base. |
| 2 | [![Unlit side](layers/02-lights-a.jpg)](layers/02-lights-a.jpg) | [![City lights](layers/02-lights-b.jpg)](layers/02-lights-b.jpg) | Gate Black Marble lights by local sun elevation. |
| 3 | [![Airless](layers/03-atmosphere-a.jpg)](layers/03-atmosphere-a.jpg) | [![Atmosphere](layers/03-atmosphere-b.jpg)](layers/03-atmosphere-b.jpg) | Add Rayleigh and Mie scattering, extinction and a thin blue edge. |
| 4 | [![Clear](layers/04-clouds-a.jpg)](layers/04-clouds-a.jpg) | [![Cloud shells](layers/04-clouds-b.jpg)](layers/04-clouds-b.jpg) | Reproject infrared onto two altitudes. Shade the tops, ground shadows and twilight edges. |
| 5 | [![No overlays](layers/05-overlays-a.jpg)](layers/05-overlays-a.jpg) | [![Radar and flash](layers/05-overlays-b.jpg)](layers/05-overlays-b.jpg) | Tint the storm column with radar and illuminate a cell near the Bahamas. |
| 6 | [![Linear scene after tone mapping](layers/06-post-a.jpg)](layers/06-post-a.jpg) | [![Full render](layers/06-post-b.jpg)](layers/06-post-b.jpg) | Add selective HDR bloom, star field and vignette. ACES is on throughout. |

The surface pair uses 25° N, 73° W at 19:50 UTC. The light pair uses 35° N, 88° W at 05:02 UTC and 1.6× zoom. The following four pairs share 24° N, 81° W at 22:36 UTC and elapsed time 3.19 seconds, all on 27 December 2026. Each B image from stage three through five becomes A for the next row. The original six development pairs remain in this directory, outside `layers/`. They show earlier shaders, samples and system bars.

## Close inspections

| Comparison | A | B | Reading |
| --- | --- | --- | --- |
| Flash | [Off](lightning-off.jpg) | [On](lightning.jpg) | At 26° N, 77° W and 6.2× the light spreads through the surrounding cloud. The NOAA cell is observed. Flash timing is a replay effect. |
| Global wind | [Off](wind-a.jpg) | [On](wind-b.jpg) | At 19:50 UTC the Atlantic circulation is legible on both the day and night sides. |
| Day detail | [Base](detail-a.jpg) | [Streamed](detail-b.jpg) | Inspect river and coastline edges in the focus area. |
| Night detail | [Base](night-detail-a.jpg) | [Streamed](night-detail-b.jpg) | The extra channel resolves individual pools of light. See [Europe](europe.jpg). |
| IR | [Global](satellite-a.jpg) | [With GOES](satellite-b.jpg) | The newer, finer grid better aligns the US clouds with the radar. |
| Echo | [Initial](echo-a.jpg) | [Revised](echo-b.jpg) | The second treatment reveals more cloud detail within strong echoes. |
| Water | [Initial](glint-a.jpg) | [Revised](glint-b.jpg) | Change the reflection from round to directional. |
| Terrain | [Initial](relief-a.jpg) | [Revised](relief-b.jpg) | Lower relief strength in grazing light. |
| Date line | [Before](pacific-before.jpg) | [After](pacific-repaired.jpg) | Bridge the no-data columns in the global cloud map before building mip levels. |

[Source dates and limitations](../data-sources.md) · [Performance reports](../performance.md) · [Rendering route](../rendering-route.md)
