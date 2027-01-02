# Game screens: This week, My cities, League

Fantasy Snowfall in Flutter above the live Metal globe, in the three tabs that Michael ruled on December 29. Design: Paper page "How a week works", boards X1 to X7 and G3 to G5. Code: [lib/game](../../lib/game). On This week the live globe is the background of the whole screen, and only real controls take touches: every other touch falls through to the globe, so it pans, zooms and selects under the UI. My cities and League put a still, dim globe behind their lists.

The look of the screens is one design system: tokens, components, a gallery and rules that tests enforce. See [design-system.md](design-system.md).

## Side by side

Each image has three columns. Left: the drawing. Middle: the real widgets at 390 × 844, drawn by the test suite (over a still capture of the globe where the screen has the live globe). Right: the running app on the iPhone 18 Pro Max simulator (440 × 956), above the live globe.

| This week (G3b) | City card (X2) |
| --- | --- |
| [![This week](week.jpg)](week.jpg) | [![City card](city.jpg)](city.jpg) |

| My cities (G4) | League (G5) |
| --- | --- |
| [![My cities](cities.jpg)](cities.jpg) | [![League](league.jpg)](league.jpg) |

Rebuild them with `test/game/tool/compare-boards.sh <ux folder> [screenshots folder]`. A person compares them by eye: no test compares pixels with a drawing. The test suite holds four goldens of the widgets ([test/game/goldens](../../test/game/goldens)). A golden compares the app with its own earlier output, so it finds an unplanned change and says nothing about the drawing. Layout tests pin the drawing's positions on the 390 × 844 phone: the score bar 358 × 82 at 16, 62 (a header of 144 points with the status bar); the rows at their two heights.

## Differences that remain, and why

| Difference | Reason |
| --- | --- |
| The city card says "2.67 in of rain, so 27.0 points." The drawing says "4.2× the normal rain, so 27.0 points." | The scorer gives 1 point for each 0.1 in of rain, 1 for each 0.2 in of snow and 1 for each 0.5°F from normal. Rain and snow points do not come from the normal, so the drawing's sentence states a rule the game does not have. The "× normal" cell stays: it is a true number. |
| No line of words on the globe (the drawing has "Snow is falling in Buffalo · 36.5 pts") and no dark band above the rows. The rows cast a soft shadow up onto the globe. | Michael's ruling of December 29, after he saw the build on his iPhone. |
| The numbers of the table, the other games and last week are not the drawing's. | They come from the scorer on the real weeks 1 to 3 of the eight rosters. Last week is week 3 (51.0 to 42.9 against Jet Streamers), the same weeks the table counts. |
| My cities shows other guesses and hints than the drawing (Denver 46.5, "Big snow Sun"). | They come from the bundled forecast for the next week. The drawing's numbers were examples. |
| The tab bar is 84 points high on a phone with a home indicator. The drawing has 72. | 50 points of bar above the phone's own 34-point inset. |
| The city card's last row is "The app’s guess 28.3". The drawing has "Likely finish 28.3". | Ruling of December 29: one name for the app's forward numbers. |
| The city card hides the tab bar and has a grabber. The drawing keeps the tab bar. | The card moves on the same sheet as before: it drags down to close, and the tab bar leaves with it. |
| The city card is 382 points high, lower than in the drawing, so more globe shows. | The card keeps its content height. The drawing fills the space to the tab bar. |
| On Monday and Wednesday (Settings, Sample league) the bars on the globe are Sunday's. | The globe draws its own bundled bar values. The screens cannot send it other values yet. |
| The opponent is white (ring, card points, callout). | Ruling of December 27: the opponent colour is never coral. |
| Labels on the globe sit at the bar roof. A label can be absent. | The globe reports the roof of each bar. A label takes a free side of its roof and never covers another label or another roof. |

## What each part does

- **Shell** ([shell.dart](../../lib/game/shell.dart)): the globe edge to edge, three tabs, the pages above a tab, and the review tools. Open League, Settings: the component gallery, the globe lane's look-development controls and the measurement routes.
- **This week** ([score_bar.dart](../../lib/game/design/components/score_bar.dart), [week_rows.dart](../../lib/game/design/components/week_rows.dart)): a score bar in two lines ("You", the week chip and the other team's name; the two scores with the lead as "+2.3" and a hairline bar), and my cities against theirs place by place in a glass sheet that casts a soft shadow on the globe. At the start every bar shows the weather of its own city's place, in that weather's colour ("All"). The sheet is a sheet with detents, as iOS has them: it rests at its handle alone, at two rows, at five rows and at all seven. With the sheet down at its handle, the weather filter (All, Rain, Snow, Temp) and its legend show over the globe; a tap on the handle brings the rows back. In a week that ended, the winner's score has a small crown on its corner nearest the centre. A drag anywhere on it moves the whole sheet. The list in it scrolls only at the highest detent, and only on a phone too short to show all rows there; a drag down with the list at its start moves the sheet again, in the same gesture. A tap on a score shows the app's guess in a popover whose caret points at that score: both expected finals and the chance to win. The expand button shows the globe alone, with the Rain / Snow / Temp switch and the legend ([metric_switch.dart](../../lib/game/design/components/metric_switch.dart)).
- **Week picker** ([week_picker.dart](../../lib/game/week_picker.dart)): the week chip opens a menu of the week in play ("Now") and each week that ended with its result. A week that ended is the same screen, frozen: that week's opponent, scores, rows and bars. The scores roll digit by digit, the rows cross-fade and the globe moves its bars in 300 ms; the camera stays. The chip's text is teal while a week that ended shows. The first line of the menu goes back to the week in play. On the phone the menu is the system pull-down menu of iOS ([system_menu.dart](../../lib/game/design/components/system_menu.dart) puts the globe lane's `pull-down-menu` view over the chip). A widget test uses the same lines drawn in Flutter.
- **First view of a win** ([league_page.dart](../../lib/game/league_page.dart), [wave_reveal.dart](../../lib/game/design/components/wave_reveal.dart)): the first time the result of a week that the manager won shows, one pass of teal light runs behind "You won." in 684 ms. It is outside the shared picture and takes no touch, so Share and the next action work from the first frame. A loss, a tie, a second view and Reduce Motion get the plain result. The result counts as seen from its first view, whatever played. The seen flag is in the repository ([repository.dart](../../lib/game/repository.dart), `seeResult`): the sample league keeps it in memory and in one key of one file in the app's support folder. A backend must keep it with the account and the league (one field on the member's document, set in a transaction), so that a second phone does not play it again. The shell loads the shader when the app starts. Settings, Sample league, "Monday morning, result not seen" shows it again for review.
- **Duel** ([week_layer.dart](../../lib/game/week_layer.dart)): a tap on a row shows its two cities alone on the globe, mine left. The rows lower and fade, and the tapped row moves from its place to a one-row sheet as the caption. The app sends `focusPair` once, with each city's points and weather type and the part of the screen between the header and the caption. A swipe to the side on the caption shows the next or the previous pair. A pull up, a tap on the scores, or a pinch out on the globe goes back to the list. A name in the caption opens its city card, and the pair is back when the card closes. A row where a side has no reported score has no duel: its names open the city cards. With Reduce Motion the caption does not travel. The globe gives the haptic.
- **Share** ([league_page.dart](../../lib/game/league_page.dart)): "Share" on last week's result opens the system share sheet with a picture of the result on black and one line ("I won 51.0 to 42.9 against Jet Streamers in Fantasy Snowfall.").
- **City card** ([city_sheet.dart](../../lib/game/city_sheet.dart)): tap a row, a bar or a label. The camera flies in and the card shows the place, the points, the reason in one sentence, this week against normal, seven day bars and the app's guess for the city's final points. A tap on the place's tag explains the place. It has no buttons: this week's lineup is locked.
- **My cities** ([my_cities.dart](../../lib/game/my_cities.dart)): next week only. Tap a city, then tap another: they exchange places. A city never takes a place it cannot score in, and the screen says why. "Use it" takes the lineup with the highest guess. Free cities opens the eight free cities, each with one number; "+" opens the swap sheet with the weakest city chosen. The new city goes at once to the place the best lineup gives it; after a swap, Undo puts the whole lineup back.
- **League** ([league_page.dart](../../lib/game/league_page.dart)): the table, this week's other games, last week's result, How to play, and Settings. Settings holds the sample league's other moments (Monday morning, Wednesday, Sunday night), Pick your 8, and the review tools.
- **Pick your 8** ([draft.dart](../../lib/game/draft.dart)): the draft, with no tab bar. The other teams take the best city left.
- **Sheet motion** ([sheet_motion.dart](../../lib/game/sheet_motion.dart)): the city card follows the finger one to one, resists past its top with the UIKit rubber band curve, and a release hands the finger's speed to a spring (stiffness 320, damping ratio 0.92). Reduce Motion places it at once with a 180 ms fade. The rows sheet uses the same motion with three detents. Past its last detent the sheet itself is the rubber band: the grabber and the rows never leave it. A release goes to the detent that the finger's momentum points at. A sheet that a finger let go gives one light haptic at rest.
- **Haptics**: the globe gives its own light tap when a finger selects a city. The screens add a selection tick on a row, a label or a picked city and a light impact on a lineup change.

## Sample data

[assets/ui/sample-league.json](../../assets/ui/sample-league.json) is one league of eight teams. `node test/game/tool/build-sample-league.mjs` builds it (run from `app/`) from `public/scoring`, `public/forecast-points.js` and `public/data`: no weather value is invented. The week is the one the bundled reports end in, so a rebuild on a later day gives the same file, and the builder does nothing under `npm test`.

- Lake Effect Mob is the globe's bundled draft. The other seven are the prefilled Fisher Hall rosters of `public/demo.js`; two of them gave cities to Lake Effect Mob and took the rest of the demo's first roster. Team names are the design's.
- Weeks 1 to 3, each with that week's opponent, final scores and weather, for the week picker. Weeks 1 and 2 come from the weekly archive, which has totals and no daily values.
- Three moments of week 4: Monday morning (no reports), Wednesday (three days) and Sunday night (six days). For each city of the two teams and each place it can fill: week to date, normal, points, the expected final points, the count of reported days and the seven daily values. A missing report stays null and is never shown as zero.
- The table counts weeks 1 to 3 with the demo's schedule. Last week is week 3.
- For each of the 72 cities: the team that holds it, what it usually scores, and the points the bundled forecast gives it next week in each weather type, day by day. A hint ("Big snow Tue") is the size against the season's top quarter, the weather type and the days that add most of the points.
- The odds use the web game's formula (`winChance` in `public/demo.js`).
- The screens read it through [`LeagueRepository`](../../lib/game/repository.dart): `watch()` gives the league now and after each change; `exchange()`, `setLineup()`, `swapIn()` and `undo()` change next week's lineup; `pastWeek()` reads a week that ended. `SampleLeagueRepository` holds it in memory. A Firestore implementation maps `watch()` to a document stream and the others to writes. No Firebase, no network call and no account are in this code.

My cities and League lie over the live globe under a veil (`GlobeVeil` in [surfaces.dart](../../lib/game/design/components/surfaces.dart)): #0B101A at 74% with a 3-point blur, the look of the still picture it replaces. While one of them shows, the globe gets `sheetActive(true)` once, so it rests, and This week fades out under the veil.

## The channel to the globe

The screens use [`GlobeLink`](../../lib/game/globe_link.dart) only. `NativeGlobe` maps it to the globe lane's `GlobeController` ([contract](../globe-channel.md)): `pose("home")` once, `setBarValues` for the cities and values of the shown week, `bars` for the metric, `focus` and `back` for the card, `offset` to lift the planet above a sheet, and the `city`, `moving` and `anchors` events. In the globe's capture and benchmark modes the game changes nothing.

## Frame times

The iPhone tables below are from the first two screens (Home and City card), before the three tabs. The city card's sheet and the fly-to are the same code now. The rows sheet, the glass and the tab change are new: their first iPhone numbers are in the next table.

### iPhone 15 Pro, 29 December 2026, joint build e2ca95b (current: the wave behind a win)

Release build, scripted routes, thermal state nominal in each run, Low Power Mode off. Reports are in `media/screens/iphone-e2ca95b/` (not in git). The `win` route opens the result page as not seen (the wave plays), then opens it again as seen (nothing may move).

| Route | Flutter frames | Intervals over 17 ms | Worst interval | Worst build | Worst raster |
| --- | --- | --- | --- | --- | --- |
| Win, the first start after the install | 150 | 1 (82.4 ms, the frame that opens the result page) | 82.4 ms | 13.0 ms | 9.9 ms |
| Win, the second start | 149 | 1 (24.9 ms, the same frame) | 24.9 ms | 12.6 ms | 8.4 ms |
| City fly-to | 482 | 1 (21.7 ms, the first frame of the recording) | 21.7 ms | 9.4 ms | 13.5 ms |
| Rows sheet | 613 | 0 | 16.7 ms | 3.8 ms | 10.4 ms |

The wave itself ran with no interval over 17 ms in the two runs. The frame that opens the result page was late once by 82 ms on the first start after the install, and by 25 ms on the second start.

#### The late frame, split (same evening, same phone, thermal state nominal)

Eight more runs of `win`, two for each build. The 82 ms did not come back, also not on the first start after a new install. It came once, on the first start of the first build with the wave that this phone had. That fits the first use of the wave's shader on a phone, but no run proves it: to see it again the app must be removed from the phone first, and that was not done.

| Build | Route | Intervals over 17 ms, first start | Second start |
| --- | --- | --- | --- |
| The wave on (e2ca95b) | Monday and the page in one step | 1 (19.8 ms at 0.03 s) | 0 |
| The wave off | Monday and the page in one step | 0 | 1 (20.4 ms at 0.03 s) |
| The wave on, no warm-up draw | Monday first, then the page | 0 | 1 (19.2 ms at 0.03 s) |
| The wave on, with the warm-up draw (current) | Monday first, then the page | 1 (20.5 ms at 0.03 s) | 0 |

What the runs say:

- The wave is not the cause of the gap of about 20 ms: the build with the wave off has it too.
- The gap is the sample league's change from Sunday to Monday, which redraws This week. In the old route that change and the page open were the same frames. The route now changes to Monday first (the gap at 0.03 s is that change, a review action), and opens the page 1.5 s later.
- **The page open itself, first view with the wave: no interval over 17 ms in four of four runs** of the new route, with and without the warm-up draw.
- The warm-up draw ([warm_up.dart](../../lib/game/design/layout/warm_up.dart)): 1.5 s after the app is ready, with This week at rest, the shell draws the wave and the result's glyphs once, almost clear, for 100 ms. It is there for the first use of the shader on a phone. These runs do not prove that it helps, and they show that it does no harm. One run of the tab change on the same build: 42 frames, 0 intervals over 17 ms.

The frame report has a new field, `firstFrames`: build, raster and total time of each of the first 16 frames. Reports: `media/screens/iphone-win-fix/` (not in git).

### iPhone 15 Pro, 29 December 2026, joint build e44fbe3 (detent sheet, haptics, rolling scores)

Release build, scripted routes, one run each, thermal state nominal. Reports are in `media/screens/iphone-e44fbe3/` (not in git).

| Route | Flutter frames | Intervals over 17 ms | Worst interval | Worst build | Worst raster |
| --- | --- | --- | --- | --- | --- |
| Rows sheet: two rows, five rows, twice, then all rows | 610 | 1 (22.3 ms, the first frame of the recording, before any touch) | 22.3 ms | 13.2 ms | 16.7 ms |
| City card drag | 777 | 0 | 15.7 ms | 8.2 ms | 7.5 ms |
| Duel: a tap on a row, then back | 103 | 1 (17.9 ms, the frame that starts the way back to the list) | 17.9 ms | 7.2 ms | 14.5 ms |

Idle, fly and tabs were not run again on this build.

### iPhone 15 Pro, 29 December 2026, joint build c427636

The globe lane measured the installed release with the scripted routes of `measure-screens.sh`: live weather on, thermal state nominal. The numbers and the reports are the globe lane's ([weather-cost.md](../weather-cost.md)).

| Route | Intervals over 17 ms | Raster frames over 17 ms | Longest interval | Longest raster frame | Globe frames over GPU budget |
| --- | --- | --- | --- | --- | --- |
| City card drag | 0 | 0 | 16.9 ms | 17.0 ms | 3 of 776 |
| City fly-to | 0 | 0 | 16.6 ms | 12.0 ms | 7 of 1454 |
| Duel: first row and back | 0 | 0 | 15.8 ms | 11.7 ms | 3 of 899 |

- The screens tell the globe when a sheet starts to move and when it rests (`sheetActive`), and the globe draws less in that time. The globe lane also lowered the globe's own cost in motion.
- **The one long frame as a card opens is fixed.** Four more fly-to runs on c427636 each had one interval over 17 ms (17.4 to 25.0 ms), at the frame that builds the card for a new city (a build of 8 to 10 ms). The card's spring now starts one frame after that build. On that build (the commit after `bbb6916`), three fly-to runs and one drag run had no interval and no raster frame over 17 ms (longest interval 16.7 ms).
- Idle This week on c427636: Flutter draws nothing, the globe holds 30 Hz with no frame over its GPU budget. Rows sheet drag on c427636: 461 frames, longest interval 9.0 ms, longest raster frame 7.3 ms.
- Reports: `media/screens/iphone-c427636/` and `media/screens/iphone-late-spring/` in the orchestrate folder (not in git).

### iPhone 15 Pro, 29 December 2026, build ff1e376 (duel, system menu, Share)

Scripted routes on the installed release build, one run each. Thermal state "nominal" (rows: "fair"). A frame is long when it takes more than 17 ms.

| Route | Flutter frames | Intervals over 17 ms | Raster frames over 17 ms | Longest interval | Globe frames over GPU budget |
| --- | --- | --- | --- | --- | --- |
| Idle This week | 0 (Flutter draws nothing at rest) | 0 | 0 | none | 0, globe at its 30 Hz rest rate |
| Rows sheet drag | 445 | 0 | 0 | 16.7 ms | 4 |
| City card drag | 703 | 18 | 41 | 50.0 ms | 214 |
| City fly-to | 412 | 11 | 36 | 50.1 ms | 231 |

- **Rows: no long frame.** The 22 long raster frames of the 9a7aa96 run came from the hot phone.
- **City card drag and fly-to do not meet the 17 ms rule on this build.** Builds stay under 10 ms. The long frames are raster frames, and the globe is over its GPU budget in the city view (214 and 231 frames; 1 and 2 on 9a7aa96).
- **One experiment points at the weather at the bars.** The same build with `liveWeather: false` in `setBarValues` (no local weather effects at the bars), one run each: city card drag 2 intervals over 17 ms (longest 18.6 ms), 5 long raster frames, 8 globe frames over budget; fly-to 2 intervals over 17 ms (longest 18.2 ms), 12 long raster frames, 47 over budget. The effects are the globe lane's. The pushed build keeps them on.
- Reports: `media/screens/iphone-ff1e376/` in the orchestrate folder (not in git).

### iPhone 15 Pro, 29 December 2026, three tabs, build 9a7aa96

Scripted routes on the installed joint build. **The phone was hot: thermal state "serious" before and during every run** (it was charging, straight after the globe lane's device session), so the globe ran at its adaptive 15 and 60 Hz and these are worst-case numbers. Flutter ran at 120 Hz (median interval 8.3 ms). Reports: `iphone-9a7aa96-*.json.gz`.

| Route | Flutter frames | Longest interval | Longest build | Longest raster | Raster over 17 ms |
| --- | --- | --- | --- | --- | --- |
| City fly-to, run 1 | 478 | 17.5 ms | 9.7 ms | 8.7 ms | 0 |
| City fly-to, run 2 | 480 | 9.2 ms | 8.6 ms | 8.9 ms | 0 |
| City fly-to, run 3 | 479 | 24.1 ms | 10.7 ms | 13.1 ms | 0 |
| Rows sheet: two heights, twice, then a scroll | 453 | 25.0 ms | 1.0 ms | 26.9 ms | 22 |
| Tab change: three tabs | 37 | 25.0 ms | 9.2 ms | 27.2 ms | 4 |

- **City fly-to** on This week: no build or raster frame over 17 ms in three runs. Two intervals were longer (17.5 and 24.1 ms): a frame that was ready and waited for the display.
- **Rows sheet: the glass costs frames on the hot phone.** Flutter's own work is small (builds under 1 ms), but 22 raster frames were over 17 ms while the sheet moved (95th percentile 16.2 ms). The sheet blurs the live globe behind it, and the globe's own GPU time was 13 ms a frame in this run. A sheet without the blur would not pay this. This needs one run on a cool phone before a decision.
- **Tab change:** 4 raster frames over 17 ms: the fade between the live globe with glass and the still pages.

### iPhone 18 Pro Max simulator, 29 December 2026, three tabs (debug build)

A simulator runs a debug build at 60 Hz on the Mac's GPU, so these numbers find a regression and say nothing about the iPhone. Scripted routes.

| Route | Flutter frames | Longest build | Longest raster | Frames over 17 ms |
| --- | --- | --- | --- | --- |
| Rows sheet: two heights, twice, then a scroll | 246 | 13.1 ms | 4.8 ms | 0 build, 0 raster |
| Tab change: three tabs | 24 | 23.0 ms | 8.9 ms | 2 build, 0 raster |
| City fly-to: three cities | 250 | 23.4 ms | 6.0 ms | 1 build, 0 raster |
| City card drag | 391 | 22.8 ms | 4.5 ms | 2 build, 0 raster |

The glass of the rows and the tab bar (a 24-point blur over the live globe) costs about 2 ms of raster per frame here. The long builds are the first build of a layer in a debug build. Before both tab pages stayed laid out, a tab change took 33 and 50 ms for them.

`test/game/tool/measure-screens.sh <device id> idle|rows|drag|fly|duel|tabs|win` runs one route on an installed build and prints Flutter's frame timings and the globe's own presentation probe. **The routes are scripted.** A Dart finger sends pointer events through Flutter's normal path for the drag. A city opens through the same call a tap on its bar makes, because Flutter cannot inject a touch into the native view.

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

## Task H, part 2: the hand-test feedback of December 30

- **Crown:** a past week only. `Crowned` puts a small amber crown on the winner's score, on its top corner nearest the centre of the score bar, tilted out. A tie has no crown.
- **All bars at the start:** `GlobeLink.filter` is null at each start. The globe then gets each city with its bar pinned to the weather of its place (`CityBarValues.metric`). With a filter, no bar is pinned and all follow the one weather type, as before.
- **Labels on the globe:** the selected city, then the best city of each team (`topScorer` in [model.dart](../../lib/game/model.dart)). With a filter, the best of the cities whose place scores that weather. Before: the selected city and my two cities that moved furthest from their projection in the weather that the bars showed.
- **The handle detent:** the expand button and the full globe mode are gone. The rows sheet has one more detent, `WeekRows.handle`: the handle alone above the tab bar. The filter shows only there. The handle is a button too ("Cities"), for a person who cannot swipe.
- **Glass:** the sheet's tint went from 80% to 72% and the blur from 24 to 18.
- **A held day:** a finger that stays 250 ms on the day bars of a city card shows that day's value above it ("Tue  47.3°F", and for temperature "6.1°F warmer"), ticks, follows the finger from day to day with a tick for each, and goes when the finger lifts (`Hold` in [tap.dart](../../lib/game/design/components/tap.dart)). Rain and snow show the day's amount; they have no daily normal to compare with.
- **No dash:** a number that does not exist is not drawn, and the words beside it say why ("No reports yet", "No report", "Sits out this week"). The city card has no "— pts"; a cell without a value is left out, and with none the cells are gone; the week in play shows its seven days as outlines from Monday morning. A label and a callout on the globe show no number that does not exist. A row of This week and of My cities leaves the number's place empty.
- **Measurement route `lists`:** My cities and League over the live globe, each list up and down under a finger twice.

iPhone 15 Pro, release, thermal state fair, Low Power off, one build with these changes (the pushed commit after `2e4a4cf`). Reports: `media/screens/task-h/iphone-2e4a4cf/`.

| Route | Frames | Intervals over 17 ms | Worst build | Worst raster |
| --- | --- | --- | --- | --- |
| `tabs` (two runs) | 42, 43 | 0, 0 | 8.9 ms | 18.1 ms |
| `lists` | 1133 | 7, see below | 8.5 ms | 18.4 ms |
| `rows` (on `2e4a4cf`) | 580 | 4, see below | 5.6 ms | 12.1 ms |

- The first build (`2e4a4cf`) faded This week out under the veil, and the tab change had one interval of 26.4 ms. The glass of the rows cannot fade in a layer of its own without that cost, so This week now goes at once and the veil fades. After that: 0 in two runs.
- Each interval over 17 ms in `lists` and `rows` is 91.7 ms long, and the frames on both sides of it cost 1 to 3 ms. It is the pause between the end of one settle and the next scripted finger: the scripted moves are equal, so the pauses are equal, and they fall just under the 100 ms that the recorder counts as a pause. No frame was late there. This is my reading of the numbers; no run proves it.
- In `lists`, the frame that opens League costs 23.5 ms in total. It comes after a pause, so no interval is late, but it is the one heavy frame.

## Rulings of December 30 (decision page)

- **23, the difference:** "+2.3" sits under the point where the two lines of the score bar meet, in the small number style. The lines keep their full width. Behind, it is grey with a minus sign. Tied, there is none. It moves with the meeting point when the scores change.
- **25, the word:** "The app's guess" is "Projected" in all its places: the card under the scores, the last row of a city card, the column of My cities, the free cities and the swap sheet. The number is the scorer's own: this week the reports so far, finished with the same week of earlier years; next week the points if the forecast comes true.
- **21, a pair:** while two cities stand alone on the globe, each line of the score bar has a part that glows and slowly pulses (1.4 s up, 1.4 s down): that city's share of its team's score, from the meeting point outwards. Mine is bright teal, theirs white. With Reduce Motion the glow is steady. The screens ask the globe for no segment on its bars.

## Real leagues (step 3 of December 30)

A build with `--dart-define=BACKEND_EMULATOR=<host>` runs on the backend's emulators (`make dev` in `backend/`): `127.0.0.1` for a simulator. Without it the app runs on its bundled sample, with no network, as before.

- **The seam:** [source.dart](../../lib/game/backend/source.dart) is what the app reads and how it signs in, with no word about Firebase. [firebase_source.dart](../../lib/game/backend/firebase_source.dart) is the one file with the SDK, and the one place that knows a project or a port. Tests run on `FakeSource` (plain maps from `test/game/fixtures/fisher-hall.json`, dumped from the emulators by `test/game/tool/dump-backend-fixture.py`).
- **Reading:** [league_mapper.dart](../../lib/game/backend/league_mapper.dart) builds the `League` of the screens from the backend's documents. Points are the server's. A test holds the seeded Fisher Hall against the bundled sample, city by city. [backend_repository.dart](../../lib/game/backend/backend_repository.dart) listens to the league, its teams, the week in play and the reports of the two lineups. Before the season it shows week 1 with no score.
- **Changing:** only through the API ([api.dart](../../lib/game/backend/api.dart)): save a lineup, swap a city, undo. A refusal shows the server's sentence and its reference. An expired token gets one new token and one more try. No answer gets a reference of the app's own (`C-` and 8 characters).
- **The way in:** [session.dart](../../lib/game/backend/session.dart) holds the stage (welcome, rules, sign-in, name, start or join, lobby, draft, playing), and [onboarding.dart](../../lib/game/onboarding.dart) has one page for each. The first launch signs in with no name. An account is asked for only when the person starts or joins a league. A person with a league goes straight to it. "Look around first" opens the sample league of the backend with no sign-in.
- **On the emulators** "Continue with Google" makes a test person (the Auth emulator takes a Google token that nobody signed). On a real project it opens Google's own sheet; that waits for the project's plist and URL scheme.
- **Walked by hand on my simulator on December 30:** sign out, welcome, rules, sign in, name, create a league of two, a second person joins by script, start the draft, sixteen picks in turn (the second person's by script), then week 1 with 0.0 to 0.0 and both teams' cities on the globe. Captures: `media/screens/task-h/sim/o1.png` to `o8.png`.

Not done yet: the mascot and the city toys are still pictures, not the 3D models; no photo; the character stays on the phone; no celebration sheet after the draft; no tracker; "Sign out" sits under the review tools; the lobby shows the 32-character code as it is.

## A build against the dev project

The dev project is `fantasy-snowfall-dev`. Its `GoogleService-Info.plist` is **not in git** and not in the Xcode project. A build takes the four Firebase values from that file as build flags, so no key is in the repository and `ios/` has no reference to the file. Every build against dev, also an archive, uses the same script:

```
cd app
flutter build ios --release $(test/game/tool/dev-defines.sh <path to GoogleService-Info.plist> [<account file>])
```

- The script prints `--dart-define=BACKEND=dev` and `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_SENDER_ID`, `FIREBASE_PROJECT_ID`, `FIREBASE_BUNDLE_ID`, read from the plist.
- The optional account file has an `email:` line and a `password:` line. With it, the sign-in page offers "Use the test account". This is for dev builds only, while Google sign-in is not turned on in the project. The password is then inside that build: use it for a test account of dev, never for a person's account, and leave the file out for a build that other people get.
- Without any of these flags the app is the bundled sample, with no network.
- For the emulators: `--dart-define=BACKEND_EMULATOR=127.0.0.1` alone.

Google sign-in (on since December 30, 20:15 ET):
- The client id is a build flag too: the script adds `GOOGLE_CLIENT_ID` when the plist has a `CLIENT_ID`. The app gives it to Google's SDK at the first sign-in, so `Info.plist` needs no `GIDClientID`.
- The reversed client id is the URL scheme that Google's sheet returns to. It is `GOOGLE_URL_SCHEME` in `ios/Flutter/Identity.xcconfig`, and `Info.plist` has one `CFBundleURLTypes` entry that reads it. It is an identifier, not a secret. Another project (production) changes that one line.
- The look-around account is linked to the Google account at sign-in: the same person, no second account. If that Google account has an account already, the app signs in to it. Sign-out also signs out of Google's SDK, so the next sign-in offers the choice of an account.
- Proved on the simulator up to Google's own sheet ("Sign in to continue to Fantasy Snowfall"), and that closing the sheet leaves the page clean. A full Google login needs a person's own account: not proved by me.

A dry run on dev on December 30 (simulator, two test accounts, league "TEST dry run screens") passed: sign in with the test account, choose a photo, create a league of two, the short code, the second person joins, sixteen picks, the celebration, Choose my 7 with projections, a saved exchange, and a restart that opens the league.

## Telemetry: every tap and action is an event

The audit is `inbox-screens/telemetry-audit.md` in the orchestrator's folder. The catalog of names is [backend/docs/events.md](../../../backend/docs/events.md): Client events, the stamp, and the Controls table.

- **A tap** is one `client.ui.tapped {control}`. `Tap` makes it, so a control cannot be without one: its `id` is a required argument. `Hold` makes `client.ui.held` and `Drag` makes `client.ui.dragged`, each one time when the finger lifts.
- **A state change** is one event from `GameController.onEvent` or from `Session`, whatever caused it (a tap, a swipe, a pinch on the globe, the system's Back, the backend): a pair opened, stepped or closed, a week selected, the filter, the guess, a city card closed (with `by` and `open_ms`), the swap sheet, a pick, a refusal.
- **What is not a tap:** a text field (`client.field.edited`, never the text), a form that refuses, the photo picker, Google's sheet, the share sheet, the app on and off the screen, the globe ready or failed.
- **The stamp:** `ApiTracker.track` adds `seq`, `client_ts`, `screen`, the league and the week on screen, `account`, `looking`, `past` and what the phone is. `main.dart` gives it one `context` callback. No call site sets these.
- **No silent loss:** an event made before an account exists waits for it. What waits lives in `Library/Application Support/events-waiting.json` across a kill (1,000 at most). The app sends when 20 wait, 20 s after the first one that waits, and when it leaves the screen. On `events/too_many` the batch waits 60 s and goes again. What must be dropped is counted in one `client.telemetry.dropped`.
- **Tests:** `test/game/telemetry_test.dart` presses every enabled control of every page, every step of the way in and every gallery entry, and expects one event with a control id for each. Four rule tests keep the doors closed (see design-system.md).
- **Not from the app yet:** the gestures on the native globe (`client.globe.gesture` and the three renderer events) come through `GlobeController.onTelemetry` when lane globe ships it. The system week menu does not say when it closes with no choice, and the share sheet does not say whether the person sent or cancelled.
- A build with no backend (the bundled sample) has no tracker and sends nothing.

## The 3D moments of the way in (December 30)

Michael's words: "there weren't enough beautiful stunning animations / haptics / big moments on the onboarding flow". The cast's authored takes (lane globe and lane cast: [cast.md](../cast.md), `assets/cast/motion-catalog.json`) now play in the real flow, in today's look. Films and captures: `media/screens/moments/` in the orchestrator's folder.

| Moment | What plays | How |
| --- | --- | --- |
| Welcome | The mascot's `enter` | In place: the globe shows there. |
| A character is chosen | The character's `picked…` take | In its circle on the page, 0.5 s |
| The league is created | The mascot's `stamp`, with the stamp in its hand, and the league's name | Stage, at most 1.1 s |
| A friend takes a seat | The seat fills on the page, with a light haptic | In place: not the person's own moment |
| The turn comes | The mascot's `yourTurn` and "Your turn" | Stage, at most 0.48 s |
| A pick | The city's toy `drop` with its puff of snow at once, then the mascot's `pickSmall`, `pickGood` or `pickGreat` by the city's place among the cities left (best tenth, best half, the rest) | Stage: 0.9 s, and 1.4 s for a great pick |
| The draft ends | The mascot's `cheerBig`, and the eight toys `lineUp` over the globe, 60 ms apart | In place, on "You have 8 cities" |
| A change of the seven that count | The two toys: `sitOut` and `backIn` | Stage, at most 0.52 s |

- **The stage** (`MomentStage`, `lib/game/moments.dart`): the native cast draws under Flutter, so a page that is opaque fades to the live globe (120 ms) for the length of the moment, and comes back. The page stays built in the same place in the tree: it keeps its scroll and its state, and only the stage is built again at a moment's edge.
- **A touch ends a moment at once**, and the touch goes on to the control under it. A person who picks fast never waits.
- **No stage** when the globe is not ready, while it recovers from a GPU reset, with Reduce Motion, or on a platform whose renderer cannot play a take (iOS and Android can). The page keeps the screen, and the record says why (`client.moment.finished {shown: false, why}`).
- **Haptics come from the contact** (`cast.onHit`, on the frame that shows it), never from a timer: heavy for the stamp and the big cheer (`Haptic.impact`), medium for a great pick, a tick for each toy of the line, light for the rest. Under Reduce Motion the contact is quiet. A contact gets its haptic only when its slot and its cue are of the moment that has the screen, or of a take that a page plays in place (`Takes` in [cues.dart](../../lib/game/design/cues.dart)). A late one (after the end, a skip or a clear) is quiet, and its event has `matched: false` with `after` and `after_ms`.
- **Events:** `client.moment.started` says what the game asked for and why (the city, the strength), `client.moment.hit` each contact, `client.moment.finished` how it ended. What the cast played is the globe's own record (`client.globe.cast`).
- **Sizes** follow lane cast's fit: the mascot is 164 points high in a take (132 under 360 points of width), so a stamp, a crown and a jump stay on the screen.
- **Measure:** route `moment` of the frame recorder plays a small and a great pick over the game (`measure-screens.sh <id> moment`).
