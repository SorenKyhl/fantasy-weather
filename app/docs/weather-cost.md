# City weather, flights and moving sheets

The first pass of all three official routes on `c427636` finished with **zero Flutter intervals or raster frames over 17 ms**. Each requested 120 Hz in motion. All 3,129 submitted frames presented. None skipped or committed late. Thirteen exceeded the GPU budget of their request. On 1,076 moving frames the median presentation interval was 8.335 ms and the longest interval within a moving span was 8.336 ms. This excludes a change in request rate at either end of the motion. The live drag still came close to the threshold at 16.960 ms raster and 16.948 ms between Flutter frames. Flutter's separate total span, including time between build and raster, exceeded 17 ms twice on that drag (maximum 23.290 ms) and once in the duel (19.135 ms).

| Nominal run | Metal presentations | Moving frames at 120 Hz | GPU ms in motion, median / p95 / max | Peak particles |
| --- | ---: | ---: | ---: | ---: |
| Card drag | 776 | 202 | 4.195 / 6.890 / 12.131 | 0 |
| City flights | 1,454 | 608 | 4.464 / 6.763 / 12.899 | 408 |
| First duel and return | 899 | 266 | 4.398 / 6.861 / 9.243 | 0 |

The current reports were dry at the selected city during the drag. For the live flight, the close weather stayed within budget for all 201 close frames. The last measured draw with particles came 133 ms into the return. The duel reached 18.795× and recorded 309 frames with exactly two bars in the arc treatment. The presentation surface remained 786 × 1704 throughout these routes.

## Repeats and limits

**One long opening gap remained in each extra run.** The second city flight had a 17.872 ms Flutter interval at +26 ms on the Flutter clock. The adjacent total spans were 8.680 and 9.085 ms. A separate Metal gap of 25.005 ms followed the first presentation at the 120 Hz request into the second city (+5.041 s on the native clock). The adjacent commands took 5.693 and 3.477 ms on the GPU. Neither had any close particles. All 1,452 draws presented. The one late commit was at 30 Hz after returning home.

The storm replay drag had one 25.975 ms Flutter interval at +34 ms, before any close effect. The adjacent total spans were 13.481 and 14.147 ms. All 914 draws presented. Four commands committed late at the 30 Hz quiet rate. All moving intervals inside a single request rate were at most 8.336 ms. The New Orleans storm reached 697 drops, with zero GPU overruns across 212 stationary close-weather draws. For each of the two long drags and the flick the close particles and cloud ended within 142 ms. Local effects returned between drags. The replay had one Flutter total span above 17 ms, peaking at 17.196 ms. Neither extra run had a long raster frame.

## Side by side on the phone

These are short runs on an iPhone 15 Pro with iOS 27.2.1 and a development-signed Release build. Low Power Mode was off. The game cycles between a 30 Hz quiet request and 120 Hz for interaction. The five-minute Automatic thermal study is separate. These measurements do not establish sustained throughput or isolate power state within one thermal category.

The unmodified [screens routes](../lib/game/perf.dart) open the first roster city and drag twice before flicking it away, open three cities and return, or tap the first row, hold the duel and close it. The normal weather path uses live station reports and can be dry at the selected city. The separate storm replay is the same executable with dated observations selected at launch. The original JSON reports and paired native CSV traces are in the [media folder](captures/README.md#media-folder) under `screens/iphone-ff1e376/` (JSON only) and `globe/weather-cost/<commit>/<run>/`. The disabled comparison used the original lane screens experiment with `liveWeather: false`. Its phone reported fair heat.

| Release, route, conditions | Thermal | Metal over / submitted | Skips | Late commits | Flutter frames | Raster >17 ms / max ms | Gaps >17 ms / max ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `ff1e376` drag live | nominal | 214 / 736 | 79 | 1 | 703 | 41 / 46.13 | 18 / 50.03 |
| `ff1e376` fly live | nominal | 231 / 1451 | 65 | 5 | 412 | 36 / 47.84 | 11 / 50.07 |
| `ff1e376` drag no-live-weather | fair | 8 / 773 | 0 | 0 | 765 | 5 / 22.26 | 2 / 18.57 |
| `ff1e376` fly no-live-weather | fair | 47 / 1367 | 1 | 0 | 446 | 12 / 21.94 | 2 / 18.22 |
| `dcb3285` drag live | nominal | 1 / 773 | 0 | 0 | 773 | 0 / 8.48 | 1 / 17.51 |
| `dcb3285` fly live | nominal | 120 / 1434 | 7 | 1 | 434 | 22 / 35.17 | 11 / 34.11 |
| `dcb3285` duel live | nominal | 6 / 898 | 1 | 0 | 92 | 3 / 23.05 | 6 / 25.03 |
| `dcb3285` fly repeat | nominal | 116 / 1433 | 5 | 1 | 437 | 24 / 33.73 | 11 / 34.23 |
| `c427636` drag live | nominal | 3 / 776 | 0 | 0 | 772 | 0 / 16.96 | 0 / 16.95 |
| `c427636` fly live | nominal | 7 / 1454 | 0 | 0 | 478 | 0 / 11.98 | 0 / 16.59 |
| `c427636` duel live | nominal | 3 / 899 | 0 | 0 | 103 | 0 / 11.69 | 0 / 15.77 |
| `c427636` fly repeat | nominal | 5 / 1452 | 0 | 1 | 479 | 0 / 15.74 | 1 / 17.87 |
| `c427636` drag wet | nominal | 4 / 914 | 0 | 4 | 772 | 0 / 14.72 | 1 / 25.98 |

## What was using the budget

The [first comparison](screens/README.md) changed more than precipitation. The live runs on `ff1e376` were nominal. The disabled runs were fair. Automatic reduced rendering cost in response to heat. The earlier `9a7aa96` measurements started at serious heat with slower requests. None of those reports included the individual frames needed to assign all 47 remaining overruns.

The first instrumented flight (`4a98533`, nominal to fair) still had 27 over-budget frames among 60 submitted with no weather cells, reduced sky and full terrain. In one ground fade all 32 frames exceeded budget. Both grids were active. That trace explains why suppressing particles alone could leave long gaps. Complete redraws of stationary lighting also made periodic peaks. Spreading stationary light updates over five horizontal bands reduced those peaks.

On `dcb3285`, the first 84 and 86 overruns of two nominal flights happened on the way to dry Buffalo and back, before the first close particles. The same release with city weather disabled reported zero cells, yet still missed 202 GPU budgets. In the first live flight, 8 of the 120 late GPU frames came from a stationary camera with close weather. The largest costs clustered when a still planet and a Flutter card started moving together. These measurements show when the contention happened. They do not isolate GPU clock changes from the cost of compositing the glass.

The nominal `8ae1907` test reduced motion HDR coverage. The first flight had 15 overruns and zero long rasters. The drawable switched to landscape for 134 frames during the first leg, so the like-for-like reference is the portrait repeat with 105 overruns, 27 long rasters, and four moving presentation intervals above 17 ms. The portrait drag and duel had 82 and 103 overruns. The replayed storm drag had one. Switching to CADisplayLink for one nominal flight yielded 17 overruns and one long raster. A minimal nominal flight with albedo, bars, markers and tone mapping had one overrun and no long rasters. Disabling only bloom on a fair run still left 138 overruns and 59 long rasters. These were diagnostic controls. The shipping build keeps the bloom, cloud deck and the display clock used by the regular app.

### Input check on D351

The simulator run used actual UIKit touches above a weekly game. A Buffalo tap selected the right bar. A pinch from 5.8× to 14.51× raised the rendered surface from 804 × 1748 to 1206 × 2622 when motion ended. Pinching back to 3.62× returned it to 804 × 1748. No resize occurred in a frame with a finger down. Back and a pan moved the map and the anchor list changed. Metal validation reported no errors. See the `c427636/simulator` stills and `idle.csv`, and the preceding `8ae1907/simulator/touch.mov` for the flight, snow, duel, return and pan. Simulator timings include debug and validation work and have no hardware presentation timestamps.

## Renderer changes

- [CityWeather.swift](../ios/Runner/CityWeather.swift) retires close cloud patches, precipitation particles and bar reactions when the camera moves or the [combined sheet signal](globe-channel.md) is active. The curtain remains in the scene and the camera follows the same path. The outgoing weight reaches zero in 140 ms. Returning uses a 65–480 ms ramp followed by the existing exponential smoothing. A stale thunder tap is cancelled.
- [FramePacing.swift](../ios/Runner/FramePacing.swift) reserves time for the Flutter layer when the game supplies its weekly lineup. A still planet may request 30 Hz while Flutter moves its sheet at display speed. The first camera command asks for the interactive rate. See [Automatic quality](automatic-quality.md#game-sheet-and-camera) for the resolution tradeoffs.
- [GlobeRenderer.swift](../ios/Runner/GlobeRenderer.swift) writes the moving planet once, then resolves depth for the bars. During motion it reduces HDR and depth together. [Earth.metal](../assets/shaders/Earth.metal) clamps every bloom and tone-mapping read to the written rectangle. When the map stops, a band of the retained lighting grid can be updated without re-shading the whole planet.
- Native CSV columns include `camera_moving`, `sheet_active`, `particles`, `local_clouds`, `weather_cells`, `scenery_rows`, `scenery_reused`, `hdr_width` and `hdr_height`. A skipped draw can leave rendering fields blank. `quality_zoom` describes the actual terrain lens, including the temporary comparison. In a duel the game uses the two-bar arc. Local storms are disabled in this treatment.

## Reproduce the paired measurements

Use a development-signed Release build on an iPhone. Leave Automatic and current reports enabled and keep the screen visible. Run the [game script](../test/game/tool/measure-screens.sh) for one route. Read the Metal trace **before** starting another route. Use the folder printed by the second command in place of `PHONE_RUN`.

```sh
cd app
route=drag
bash test/game/tool/measure-screens.sh "$DEVICE" "$route" .cache/screens
bash tool/measure-device.sh "$DEVICE" read
python3 tool/check-weather-cost.py ".cache/screens/screens-$route.json" "$PHONE_RUN/frames.csv"
```

Repeat with `route=fly` and `route=duel`. The game records real Flutter frame timings during the scripted actions. A 16-second native probe starts before the actions and includes the quiet tail. The gap counter includes intervals above 17 ms and below 100 ms. Flutter may deliberately stop drawing a stationary sheet. The Metal budget is the reciprocal of the request **on that frame**, including 8.33 ms at 120 Hz and 33.33 ms at 30 Hz. A GPU budget overrun does not necessarily skip a presentation. Do not compare the count with Flutter gaps one for one.

The trace classifier groups submitted frames by requested rate and by camera, then sheet alone, then close weather, then other. The last two apply when neither interaction is active. The on-device overrun total uses unrounded times. Per-group counts use rounded microseconds. The check uses the animation timestamps to detect close particles or a cloud that survives longer than 150 ms into continuous motion. For a reproducible wet control launch the same game route with `GLOBE_LOCAL_STUDY=reports` in the app environment. The storm replay uses dated airport reports. Compare its particle count with the current reports, since a dry city cannot exercise the close effect. Add `--wet` to require close particles at rest and at least two moving holds in which they retire. Moving presentation intervals include only consecutive presentation timestamps within one continuously moving span at one requested rate. The full native JSON includes rate transitions too.
