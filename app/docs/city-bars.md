# City bars

Paths starting with `media/` refer to the [media folder](captures/README.md#media-folder) at `~/orchestrate/fantasy-weather/media/` on the host Mac.

The game starts with both teams on the globe. Open **League → Settings → Look development controls**. Use **Layers → Earth → City bars** to show or hide columns, then close the sheet. Switch between **Rain**, **Snow** and **Temp**, or between the scoring **Week** and **Season**. Tap the buildings at the top to see the skyline. The globe button returns to orbit.

## Two teams

**Teal** rings and markers belong to your team. **White** belongs to your opponent. Column faces show rain in blue (`#5B9DFF`), snow in ice blue (`#7FE3F5`) and temperature in coral (`#FF8E6B`). Selecting a city adds a second ring and widens the column. From orbit the columns are 27% thinner than in the single-team study to help separate neighbors. They reach full thickness at 3.6×.

Open `#teams` in the [local gallery](captures/README.md#media-folder) or `media/globe/teams/` for both rosters, all three metrics, home and return flights. [Screen integration](globe-channel.md) lists the 16 indices and describes how labels follow the tops.

The two-team simulator route recorded 960 draw callbacks in 16 seconds. The median interval was 16.667 ms, p95 was 16.766 ms and the longest was 18.071 ms. The run includes a simulated thermal switch. See `media/globe/teams/sim-bars16.{json,csv.gz}`. This measures simulator frame pacing only.

### Earlier single-team study

| Whole draft | Five-city skyline | Night side |
| --- | --- | --- |
| [![The eight draft stations over the Americas](captures/bars-orbit.jpg)](captures/bars-orbit.jpg) | [![Tilted view from the Gulf Coast](captures/bars-skyline.jpg)](captures/bars-skyline.jpg) | [![Rain columns above the night lights](captures/bars-night.jpg)](captures/bars-night.jpg) |

Watch the simulator recording (`media/bars.mp4`) · [Open the layer switch](captures/layers-earth.jpg) · [Five-minute iPhone test](sustained.md) · [Short runs](performance.md#city-bars)

## How to read a column

- The white line marks that station's normal. The solid cap above or below it shows where the observation stands. A faint hollow outline fills the gap below normal. Strong positive departures light up the cap.
- Tap a column or its outline to select the city. The readout shows the report count and the underlying numbers. Tap the city name to fly closer. Narrow columns have an expanded hit area.
- Rain and snow use inches. A small solid base represents a reported zero. A plain dot means there is no comparison for that city and period. Turning off city markers hides those dots independently.
- Temperature shows a signed departure in °F. A cap above the line means warmer and below means colder. The game can award points for either direction. These columns compare observations, and they do not award points.

| Scoring week | Season to date | Temperature |
| --- | --- | --- |
| `media/bars-snow.jpg` | `media/bars-season.jpg` | `media/bars-temperature.jpg` |

## Which observations

The [11 KB sample](../assets/draft/city-bars.json) is a snapshot of the repository's fourth scoring week starting 21 December 2026. Season to date covers the four scoring weeks starting 30 November. The latest report is dated 27 December. At some stations, six days had arrived for the week. The selected readout distinguishes six from seven days and 27 from 28 days. New radar and satellite images can arrive while the draft snapshot stays fixed.

Xcode runs [the local generator](../tool/build-city-bars.mjs) before packaging Flutter assets. It reads [the league calendar](../../public/scoring/replay.js) and [the scorer](../../public/scoring/index.js) in Node. The scorer loads the local NOAA GHCN-Daily weekly archive, then merges NWS daily reports for the newer weeks. This checkout's archive alone stops at the week of 7 December. The two named rosters and observations for their 16 cities enter the bundle. The app runs without Node or access to these files. A standalone build can use the checked-in sample. To reproduce it from the repository, run `npm run build:bars` and `npm test` from `app/`.

| Metric | Actual | Reference |
| --- | --- | --- |
| Rain | Reported precipitation, the league's rain field | Scorer's local normal precipitation |
| Snow | Reported snowfall | Scorer's local normal snowfall |
| Temperature | Weekly mean minus normal, retaining the sign | Zero departure from the local mean |

The scorer uses seasons ending 2007–2018 within two weeks of the same calendar week. For rain and snow, its `normal` is the upper median. Temperature uses a mean. Week-to-date precipitation is compared to the **full scoring-week normal**, without extrapolating tomorrow's weather. For the season, sum the weekly precipitation and snow values and sum their normals. Average weekly temperatures and their normals weighted by the number of reporting days, then subtract.

For example, Buffalo has **7.3 in** of snow against **3.2 in** normal this week. Over the season the same city has **7.5 in** against **10.0 in** normal. The cap moves from above to below the white line. Seattle's season has **5.0 in** against zero normal. Phoenix, Miami and New Orleans lack a calibrated snow comparison. Miami is also missing an earlier rain report, so it has a weekly rain column and no season rain column. The generator rejects an entire period when a required week is missing.

## Scene implementation

[Flutter](../lib/globe/bar_sample.dart) loads the bundled table for look development. The game can [replace a full week](globe-channel.md#weekly-values-from-flutter) in one command, with all three readings, team rings, local weather and any lineup drawn from the 72 stations. A pair of shared Metal buffers holds up to 72 towers and their weather without crossing the 4 KiB inline limit. Only discrete state changes cross the channel. [Swift](../ios/Runner/CityBars.swift) uses the same station positions and spherical projection as the globe, selects visible columns and controls growth. [Metal](../assets/shaders/CityBars.metal) generates chamfered prisms, roofs, outlines, ticks and ground contacts directly from each instance's radial and tangent vectors.

The geometry shares a linear HDR pass and the real UTC sun with the planet. While columns are present, a specialized planet shader writes perspective depth for the nearer surface or effective cloud shell, using the infrared opacity and height. On the phone the depth attachment lives only in tile memory. Opaque faces update it. The thin reference cage and contact ring depth-test without replacing the cap emission mask. A city beyond the geometric limb is culled as a unit, so tall tips cannot identify a hidden station. Team teal and white, rain blue, snow cyan and temperature coral are converted from the specified sRGB colors before lighting and ACES.

The height scale is bounded and relative to the station's normal. A normal positive precipitation amount maps to one display unit. Measured zero uses 0.16 units. The monotone curve approaches 2.06 units for large ratios. A zero normal uses a ground tick and a positive observation uses the upper height. Signed temperature maps through a smooth curve around one display unit. Numerical values remain available on selection. World-space width and height taper as zoom increases, allowing closer views to show the beveled faces without filling the screen.

A game update interpolates directly from the last rendered values over 300 ms, including an interrupted change. In the original look study the spring staggers the stations by 26 ms. Changing the comparison retracts each column from its current height and grows its replacement in the same order. Reduce Motion applies the final height immediately. The simulator tour uses [real controls and injected UIKit touches](../tool/record-simulator.py). The device route separately records actual presented frames, GPU timing and the number of visible stations.
