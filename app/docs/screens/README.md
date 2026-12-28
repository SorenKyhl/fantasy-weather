# Game screens: Home and City card

The first two screens of Fantasy Snowfall, in Flutter above the live Metal globe. Design: Paper page "Globe · in the game", boards H1 and H3. Code: [lib/game](../../lib/game). The globe is the background of the whole app. Only real controls take touches. Every other touch falls through to the globe, so it pans, zooms and selects under the UI.

## Side by side

Each image has three columns. Left: the Paper export. Middle: the board with real data, not the app: the real widgets at 390 × 844, drawn by the test suite over the same still capture of the globe that the board uses. Right: the running app on the iPhone 18 Pro Max simulator (440 × 956), above the live globe at night.

| Home (H1) | City card (H3) |
| --- | --- |
| [![Home](home.jpg)](home.jpg) | [![City card](city.jpg)](city.jpg) |

Rebuild them with `test/game/tool/compare-boards.sh <paper exports folder> [home screenshot] [city screenshot]`. These images are the comparison with Paper, and a person makes it by eye: no test compares pixels with the Paper export. The test suite holds two goldens of the widgets on black ([test/game/goldens](../../test/game/goldens)). A golden compares the app with its own earlier output, so it finds an unplanned change and says nothing about Paper. The metric switch draws its 40 point pills as on the board and takes touches over its full 48 points. Layout tests pin the board's positions: header at 20, 58; matchup card 358 × 118 at 16, 112; metric switch at y 696; sheet top at 508.

## Differences that remain, and why

| Difference | Reason |
| --- | --- |
| Scores, points and day bars are other numbers (106.9 to 104.6, 43% to win, New Orleans 27.0). | The board's numbers were invented. The app shows the repository's real week 4 from the game's own scorer. |
| The matchup status line is "Projected 109.6 vs 111.3". The board has "Up 5.4 · 1 day left". | With real data the team that leads now is not the likely winner (43%). The line shows the expected finals behind the odds; the two scores already show the lead. The day count is in the city card's pill ("Day 6 of 7"). |
| No "vs" between the names, no "Live" in the week pill, and no "Starting · team" line under the city name. | Copy pass of December 28: each said what the screen already shows (two sides, the dot, the check on Start or Bench). The card's "Projected" is the expected finish, as on Home. |
| No drawn status bar in the middle column. | iOS draws the status bar. The right column shows it. |
| Teal looks more saturated than in the export. | The widgets use the board's computed value #00CEB8. The export file carries a display colour profile that mutes it. |
| Some Nunito lines sit up to 1 point lower (week pill, tab labels, switch labels). | The browser and Flutter round a font's line box differently. Sizes and line heights are the board's values. |
| The live Home view shows all of North America at 1.92×, a little wider than the board's Gulf crop. | The globe's `pose("home")` keeps all 16 cities of both teams in view. |
| Home labels sit at the bar roof, not beside the bar's middle. A label can be absent. | The globe reports the roof position of each bar. A label takes the first free side of its roof (above, a corner, right, left, below). It never covers another label or another city's roof, and a label with no free side is not shown. Of the free sides it takes the one furthest from other bars. A white dot on the roof and a hairline to the pill show the owner. |
| Labels and the city callout hide while the camera moves. | The globe sends positions when the camera rests, so no message crosses the channel per frame. They fade out on motion and fade in at rest. |
| The "Normal 0.63" callout on the globe is absent. | The globe reports one point per city (the roof). The normal is in the sheet's stats row. |
| The selected bar keeps its weather colour with a teal ring. The board shows a teal bar. | Ruling of December 27: the fill is the weather type, and the ring shows the team. |
| The opponent is white (ring, card points, callout). The boards show coral. | Ruling of December 27: the opponent colour is never coral. |
| The Snow and Temp segments have a snowflake and a thermometer icon when selected. | Ruling of December 27. The board draws only the rain drop and gets the same two icons. |
| On the Pro Max the sheet is 336 points high as on the board, so more globe shows. | The sheet keeps the board's content height on every phone. |

## What each part does

- **Shell** ([shell.dart](../../lib/game/shell.dart)): the globe edge to edge, a tab bar (Home active, the other four tabs show "Coming soon"), and the debug entry. Hold the **FH** league mark for the debug menu: the globe lane's look-development controls and the four measurement routes.
- **Home** ([home.dart](../../lib/game/home.dart)): league name and week pill, the matchup card, labels for the top movers and the selected city, the Rain / Snow / Temp switch that sets the globe's bar metric, and the legend. A card shows its city's own slot metric on the globe, and Home gets its metric back when the card closes.
- **City card** ([city_sheet.dart](../../lib/game/city_sheet.dart)): tap a bar, a marker or a label. The camera flies in, the tab bar leaves with the sheet, and the card shows the slot, this week against normal, points, projection, seven day bars and Start / Bench. Back, a drag down, or a tap on empty globe closes it, and the camera returns to where it was.
- **Sheet motion** ([sheet_motion.dart](../../lib/game/sheet_motion.dart)): one position drives the sheet, the tab bar and the fades. The sheet follows the finger one to one, resists past its top with the UIKit rubber band curve, and a release hands the finger's speed to a spring (stiffness 320, damping ratio 0.92), so the speed has no step. Reduce Motion places the sheet at once with a 180 ms fade.
- **Haptics**: the globe gives its own light tap when a finger selects a city. The screens add a selection tick when a label opens a city and a light impact on Start and Bench.

## Sample data

[assets/ui/sample-league.json](../../assets/ui/sample-league.json) is one league with two teams. `node test/game/tool/build-sample-league.mjs` builds it (run from `app/`) from `public/scoring` and `public/data`: no value is invented.

- Lake Effect Mob is the globe's bundled draft. Dew Point Dynasty is the sixth prefilled Fisher Hall roster. Team names come from the Paper boards.
- For each city and each slot it can fill: week to date, normal, points, the projection made before the week, the expected final points, the count of reported days, and the seven daily values. A missing report stays null and is never shown as zero.
- The odds use the web game's formula (`winChance` in `public/demo.js`).
- The screens read it through [`LeagueRepository`](../../lib/game/repository.dart): `watch()` gives the league now and after each change, and `setStarting()` changes the lineup. `SampleLeagueRepository` holds it in memory. A Firestore implementation maps `watch()` to a document stream and `setStarting()` to a write. No Firebase, no network call and no account are in this code.

## The channel to the globe

The screens use [`GlobeLink`](../../lib/game/globe_link.dart) only. `NativeGlobe` maps it to the globe lane's `GlobeController` ([contract](../globe-channel.md)): `pose("home")` once, `bars` for the metric, `focus` and `back` for the card, `offset` to lift the planet above the sheet, and the `city`, `moving` and `anchors` events. In the globe's capture and benchmark modes the game changes nothing.

## Frame times

`test/game/tool/measure-screens.sh <device id> idle|drag|fly|tabs` runs one route on an installed build and prints Flutter's frame timings and the globe's own presentation probe. **The routes are scripted.** A Dart finger sends pointer events through Flutter's normal path for the drag. A city opens through the same call a tap on its bar makes, because Flutter cannot inject a touch into the native view.

### iPhone 15 Pro, 27 December 2026, joint build

Release build `ce4603b` (both lanes), iOS 27.2.1, thermal state nominal, Low Power Mode off, native 1179 × 2556 drawable, quality Automatic. One run of each route. The globe lane ran them with this script, each after 45 seconds of nominal thermal state. All four routes are scripted. Raw reports: [idle](iphone-joint-idle.json.gz), [drag](iphone-joint-drag.json.gz), [fly](iphone-joint-fly.json.gz), [tabs](iphone-joint-tabs.json.gz).

Flutter layer (the game screens). Interval is the time from one frame's vsync to the next while Flutter draws. Total is one frame from its vsync to the end of its raster.

| Route | Frames | Interval p50 / p99 / worst | Over 17 ms | Total p99 / worst | Build worst | Raster worst |
| --- | ---: | --- | ---: | --- | ---: | ---: |
| Idle Home, 12 s | 0 | Flutter draws nothing at rest | 0 | | | |
| Sheet drag: two slow drags past both limits, one flick to close | 771 | 8.33 / 8.44 / 9.28 ms | 0 | 2.46 / 9.07 ms | 4.89 ms | 7.86 ms |
| City fly-to: three cities, open and close | 478 | 8.33 / 8.44 / 24.99 ms | 1 | 5.15 / 11.69 ms | 6.35 ms | 3.60 ms |
| Tab change: five changes | 45 | 8.34 / 8.39 / 8.39 ms | 0 | 8.01 / 8.01 ms | 2.68 ms | 5.29 ms |

Globe (its own probe of presented frames, 16 s around each route).

| Route | Requested | Presented | Presentation interval p99 / max | Over 25 ms | GPU p50 / p95 / max |
| --- | ---: | ---: | --- | ---: | --- |
| Idle Home | 120 Hz | 119.975 fps | 8.34 / 8.34 ms | 0 | 6.5 / 6.8 / 7.2 ms |
| Sheet drag | 120 Hz | 119.975 fps | 8.34 / 8.34 ms | 0 | 6.5 / 7.7 / 9.7 ms |
| City fly-to | 120 Hz | 119.975 fps | 8.34 / 8.34 ms | 0 | 6.4 / 6.9 / 9.2 ms |
| Tab change | 120 Hz | 119.975 fps | 8.34 / 8.34 ms | 0 | 6.4 / 6.8 / 8.2 ms |

The globe and the screens both run at 120 Hz in all four routes. The drag and the tab change have no frame longer than 17 ms.

**One gap of 25.0 ms is in the fly-to route**, between two Flutter frames. It is 1 of 466 intervals. The globe presented every frame through it (its longest interval in that run is 8.34 ms), so the camera did not stop. No Flutter frame in that run took longer than 11.69 ms from vsync to the end of raster, so no single frame was 25 ms of work. The report of this run holds totals only, and it cannot tell these two causes apart:

- A pause between two animations. The sheet's spring ends, and a moment later the globe sends the city positions and the callout draws. The recorder counts any gap under 100 ms as one continuous animation, so such a pause looks like a long frame.
- One late frame. The frame with the 11.69 ms total missed its refresh. That frame is probably the first build of the card or of the callout.

The first run of the same route (below) had no gap over 8.54 ms, so the gap does not happen on every run.

### After the gap: build `d00c8e0`

Commit `d00c8e0` lays the city card out before the first tap and keeps it offstage, so opening a card has no first build. The recorder now writes each gap over 17 ms with the cost of the frames around it (`longGaps`). Three more scripted runs on the same phone, release `d00c8e0`, thermal state nominal before each run (the second fly-to run recorded "fair" for part of its window). Raw reports: [fly 1](iphone-d00c8e0-fly-1.json.gz), [fly 2](iphone-d00c8e0-fly-2.json.gz), [drag](iphone-d00c8e0-drag.json.gz).

| Route | Flutter intervals | Worst interval | Over 17 ms | Long gaps | Frame total worst | Globe |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| City fly-to, run 1 | 468 | 9.26 ms | 0 | none | 8.55 ms | 119.975 fps, max 8.34 ms |
| City fly-to, run 2 | 468 | 9.24 ms | 0 | none | 11.89 ms | 119.975 fps, max 8.34 ms |
| Sheet drag | 765 | 8.45 ms | 0 | none | 9.41 ms | 119.975 fps, max 8.34 ms |

The 25 ms gap did not come back in two fly-to runs. That is three clean fly-to runs of four in total. The run that had the gap did not record its detail, so its cause is not proven: the change in `d00c8e0` removes the first build of the card, and the gap is gone, but two runs are a small sample.

### Before: the first run, and the 60 Hz finding

Release build `fe47eee`, same phone, same routes ([idle](iphone-idle.json.gz), [drag](iphone-drag.json.gz), [fly](iphone-fly.json.gz), [tabs](iphone-tabs.json.gz)). The Flutter layer ran at 120 Hz with no interval over 9.17 ms in any route. The globe presented at 60 Hz in three of the four routes:

| Route | Globe before (`fe47eee`) | Globe after (`ce4603b`) |
| --- | --- | --- |
| Idle Home | 59.99 fps, GPU p50 6.1 ms | 119.975 fps, GPU p50 6.5 ms |
| Sheet drag | 59.99 fps, GPU p50 12.4 ms, 14 frames over budget | 119.975 fps, GPU p50 6.5 ms |
| City fly-to | 59.99 fps, GPU p50 13.3 ms, 43 frames over budget | 119.975 fps, GPU p50 6.4 ms |
| Tab change | 119.98 fps, GPU p50 6.2 ms | 119.975 fps, GPU p50 6.4 ms |

The globe lane found the cause in its own frame pacing: one cold GPU sample cancelled the 120 Hz request before the route started, and the GPU clock then ran slower at 60 Hz, which made each frame look costly. Its commit `9105a8c` gives ProMotion time to ramp. The globe lane measured the cost of the game shell above the globe at 0.12 to 0.16 ms of GPU time.

Simulator numbers say nothing about the phone and are not listed.
