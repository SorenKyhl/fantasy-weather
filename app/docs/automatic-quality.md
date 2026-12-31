# Adaptive rendering on iPhone

Open **League → Settings → Look development controls**, then **Layers → Camera → Rendering quality**. Automatic reserves time for Flutter in a weekly game. In the standalone globe it starts at full detail. Full keeps the device resolution. Efficient uses reduced sky and distant terrain, and restores the ground on approach. The map stays under the same finger in all three modes.

## Game sheet and camera

When Flutter supplies a weekly lineup, Automatic uses two pixels per point for the globe beneath the game. This reduces the iPhone 15 Pro globe drawable from 3.01 to 1.34 million pixels. Flutter text and controls remain at the device scale. The map coordinate system stays in UIKit points. A real exploration zoom to 7× or higher restores the native drawable after the camera settles. Zoom back to 6.4× or lower and it returns to the smaller surface when the motion ends. The temporary lens used to compare two bars does not resize the underlying layer. Full bypasses the game policy. The standalone studies below retain the original Automatic policy.

On a pan or flight at up to 5.9×, the lighting grid eases down to 1.25 pixels per point and the depth and HDR grid to 1.65 pixels per point over 48 ms without allocating a new texture. A 65 ms hold precedes the 320 ms return. A reversal continues from the current weight. The reduction tapers off between 5.9× and 6.4× in free exploration. During a duel it follows the whole flight. The moving planet, clouds, radar and Recent lightning share a lighting pass. The HDR pass draws the bars and local weather with matching depth. Bloom extraction and the final ACES pass sample only the written area. Stars and map markers resolve at the drawable scale throughout.

A stationary projection at 6× or less can keep its lighting between frames. Five horizontal bands update in turn, one every 30 ms or longer. A changed camera, new maps, changed lighting settings or a gap longer than 120 ms invalidates the saved result. A sheet moving on its own can leave the planet at the quiet rate. The [game timing study](weather-cost.md) measures camera and sheet motion separately.

## Standalone globe

| iPhone 15 Pro | Drawable, bars and radar | Ground | Sky and clouds |
| --- | --- | --- | --- |
| Full | 1179 × 2556 | 1179 × 2556 | 1179 × 2556 |
| Automatic, first response | 1179 × 2556 | 1179 × 2556 | 786 × 1704 |
| Continued pressure, distant | 1179 × 2556 | 786 × 1704 | 786 × 1704 |
| Continued pressure, close | 1179 × 2556 | 1179 × 2556 | 786 × 1704 |

### How the standalone view changes

1. [FramePacing.swift](../ios/Runner/FramePacing.swift) watches the thermal state and the [GPU budget](game-pacing.md#cause). Leaving nominal or exceeding the budget for three consecutive windows starts a 360 ms fade to a 2× sky. A new GPU trial runs with the cheaper sky.
2. One continuous second of elevated heat after the sky settles, or renewed GPU pressure, triggers a separate 300 ms fade on the ground. Serious heat skips the extra second. At 2×, the sky and distant ground each shade 44% as many pixels as at 3×.
3. Crossing 7× toward a city restores full terrain. A second limit on blend weight guarantees native ground by 11× even on a fast zoom. Zoom back below 6.4× for the cheaper ground again. This gap prevents a stationary view near 7× from running both paths indefinitely. [Network tile selection](sharpness.md) follows the native projection. Full starts bringing in streamed detail at 3.5× and reaches full weight at 6×. On the reduced grid, the local 12K mosaic carries distant views. The remote blend starts at 6× and reaches full weight by 8.5×. The current ground blend interpolates between these curves.
4. After 45 continuous nominal seconds free of GPU pressure, ground returns first and the sky follows. A new warm interval restarts the clock. Manual choices bypass the timer. A reversal starts from the displayed blend.
5. When the camera, sheet, bars and quality transitions settle, a short 800 ms grace period lets a second touch continue at speed. The globe then requests 30 Hz for quiet weather and drift. A touch down, a new sheet offset or a flight command asks for the interactive rate immediately. A passive timing probe leaves this policy in effect. The five-minute route remains an active animation through its scripted pauses.

[Earth.metal](../assets/shaders/Earth.metal) shades both resolutions at the current pose. The sky pass retains linear cloud light, air light and transmittance. Once the ground uses the same grid, one pass shades air and terrain together. A five-tap cubic filter reconstructs the light. Radar, Recent lightning, wind, bar geometry, the depth test, bloom and the final tone map still use the native drawable. A narrow band of analytic rays around the limb keeps bright clouds from crossing the horizon. Changes mix in linear light, before tone mapping.

The two half-float targets and one 8-bit target use about 25.5 MiB on the iPhone 15 Pro. The brief ground transition needs a separate cloud layer of about 10.2 MiB. It is released at either endpoint. Full releases all three remaining targets. A display at 2× or lower needs no additional buffers. Allocation failure falls back to inline shading.

A fair phone can continue to request 120 Hz. If the cost continues to climb through the 120 Hz budget, the [governor](game-pacing.md#cause) now requests 60 Hz directly. A transition allows eight windows of eight submitted frames for clock changes and the fade. Low Power Mode and serious heat cap active motion at 60 Hz. Critical heat requests 30 Hz in motion and 15 Hz at rest. The [rate policy](rendering-route.md#rendering-quality) separates these requests from measured presentations.

## Simulator checks

On the iPhone 18 Pro simulator (iOS 27.2, Metal validation, nominal), two 16-second, 16-city runs with **simulated** pressure reduced the sky first, then distant ground. Both submitted every callback. The first had 956 draws (59.75 fps), a 76.499 ms maximum draw interval and two false local tile failures. With the generated ocean coverage index, the repeat had 960 draws (59.99 fps), a maximum of 18.666 ms and no load failures. The separate active budget window includes startup before the route CSV begins and reported a 28.161 ms maximum with one estimated miss on the repeat. Neither window reported a GPU overrun. The timing difference cannot be attributed to the index. See `globe/quality/dcdebb0-replay/` and `globe/quality/0f1e38f-coverage/` in the media folder for both traces and all four fade endpoints per run. The hardware result below still stands.

Use `bash tool/capture-quality.sh "$SIM"` on the iPhone 18 Pro simulator. Compare the original PNG frames in the command output. The [media folder](captures/README.md#media-folder) under `globe/quality/` contains the full-size JPEGs with credit intact. The current pairs include [cloud, light and texture changes](photographic-detail.md), with the two earlier sets under `globe/quality/before-astc/` and `globe/quality/before-distance-fade/`. On `92c1392` the 100× pairs finished with 148 pages per frame in both modes. The 4.9× and 5.4× bar scenes loaded 148 pages in Full and zero in Efficient. No requested page was unavailable.

| Full and Efficient at the same pose | Mean absolute RGB difference on 0–255 scale | 99th percentile |
| --- | ---: | ---: |
| San Francisco, 100× day • `sf-*.jpg` | 0.1703 | 3 |
| New York, 100× night • `ny-*.jpg` | 0.0245 | 1 |
| San Francisco without clouds or air • `ground-*.jpg` | 0 | 0 |
| Orbit • `orbit-*.jpg` | 0.8187 | 16 |
| Daytime columns, 4.9× • `day-bars-*.jpg` | 1.9915 | 15 |
| Nighttime columns, 5.4× • `night-bars-*.jpg` | 2.9509 | 32 |

The matched 1206 × 2622 frames use [the same poses and sun](sharpness.md#two-places-three-zooms) at 100×. The comparison covers all columns and rows 160–2369, excluding the cutout and attribution. The ground-only control had zero changed RGB values. At distance, the difference is most visible in small lights. The silhouettes and the bars retain the same framing.

Run `SIMCTL_CHILD_GLOBE_REHEARSE_SKY=1 SIMCTL_CHILD_MTL_DEBUG_LAYER=1 bash tool/measure-simulator.sh "$SIM" bars` to inject a fair state **on the simulator only**. The report records the synthetic input and the actual system state separately. The 16-city rehearsal (`rehearsal-ground`) submitted all 960 frames at 60.000 fps. Draw intervals were 16.667 ms median, 16.803 ms p95 and 18.382 ms maximum. The sky cross-fade ran from 4.358 to 4.725 s. The ground followed from 5.725 to 6.041 s. Four JPEGs show those exact draws. The native drawable stayed at 1206 × 2622. The reduced passes used 804 × 1748. No command missed its deadline. Simulator timestamps measure submissions only.

On the simulator, direct UIKit touches in Automatic and Efficient both raised the request from 30 to 60 Hz before selecting Bangor. Back restored all 16 projected cities. A second wake on the initial contact preceded the pan. See `globe/quality/touch/` for the screenshots and event order. The simulator screen advertised a 60 Hz maximum.

The real quality picker switched from Automatic to Efficient and then Full (`combined-taps`). The paired Efficient pinch trace (`combined-limits`) includes five UIKit pinches with 339 moving intervals and two limit haptics requested. The measured ground blend began falling at 7.05×. Terrain was fully native by 8.99× and stayed native through the 128.32× overtravel. The slower requests in this trace occurred while stationary at 1× before the first pinch. The gesture driver uses the same start time for every scheduled event.

EOxCloudless [https://cloudless.eox.at](https://cloudless.eox.at) by [EOX IT Services GmbH](https://eox.at) (Contains modified Copernicus Sentinel data 2016 & 2017). Color and lighting adapted under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

## One-minute warm check

For a short check following game interactions run
`GLOBE_WARM_CHECK=1 bash tool/measure-device.sh "$DEVICE" sustained` and
validate its report with `python3 tool/check-bars.py --warm-check path/to/metrics.json`.
The first 60 seconds use the same continuous City bars route, default effects and
1.5-second warm-up. The check records the actual starting thermal state and
does not wait for cooling or force heat. For a simulator rehearsal set
`SIMCTL_CHILD_GLOBE_WARM_CHECK=1` with `tool/measure-simulator.sh`.
The ordinary five-minute checker rejects short reports.

## Five-minute hardware protocol

Use a phone with Low Power Mode off. Run `GLOBE_COOL_START=1 bash tool/measure-device.sh "$DEVICE" sustained`. The optional preflight pauses the renderer until 45 consecutive nominal seconds have elapsed. It cancels if the phone has not cooled within six minutes. The rest time is separate from the 1.5 s warmup and 300 s study. Without this flag the test begins immediately. It loops the camera, both periods and three metrics with City bars and the live layers. Use `python3 tool/check-bars.py "$RUN/metrics.json" --timeline "$RUN/thermal.svg"`.

The CSV records requested refresh, actual presentation time, thermal state, power, camera zoom, quality, both blend weights and actual dimensions. The original `surface_width` and `surface_height` describe the native drawable. `ground_width` and `ground_height` describe the terrain shading grid. The sustained launch copies the app’s finished Metal layer at both endpoints of each reduction. These draws are included in the timings. JPEG encoding and the credit footer happen after the run. Normal launches use framebuffer-only drawables. A run with no quality change has no pair. Compare the recorded thermal and sky events, since the GPU budget can also trigger a switch. The device timing uses presentation timestamps, and the simulator can only measure draw cadence.

### iPhone 15 Pro on 30 December 2026

**Automatic missed the strict 60 fps floor.** All five minute averages exceeded 60 fps. The worst rolling second contained 21 presentations and the worst five seconds averaged 50.8 fps. There were 135 display gaps over 17 ms. The first request for 60 Hz came in **minute two, at 89.202 s**.

The single 300 s study used development-signed release `02720a8` on iOS 27.2.1 with all default layers, live network updates and 16 City bars. The route ran with no Flutter game panels. The phone reported 100% battery and nominal temperature immediately beforehand. Low Power Mode was off. The checker reconciled the CSV with the report, including all five minutes, every camera phase, both periods, three metrics and all four quality captures. Every presented frame had at least one city in view. No presentation timestamps were duplicated.

| Minute | Thermal state | Requested Hz | Presented fps | Display mean / p95 / p99 / max, ms | GPU p95, ms | Gaps >17 ms |
| ---: | --- | --- | ---: | ---: | ---: | ---: |
| 1 | nominal | 120 | 119.275 | 8.384 / 8.335 / 8.335 / 20.838 | 7.922 | 2 |
| 2 | nominal → fair | 120 / 80 / 60 | 94.587 | 10.572 / 16.670 / 29.173 / 91.686 | 12.967 | 85 |
| 3 | fair | 60 / 120 / 80 | 75.355 | 13.270 / 16.670 / 16.670 / 20.838 | 13.283 | 1 |
| 4 | fair | 60 / 120 | 76.227 | 13.119 / 16.670 / 16.670 / 16.674 | 13.072 | 0 |
| 5 | fair | 120 / 80 / 60 | 67.881 | 14.732 / 16.670 / 20.838 / 33.340 | 13.850 | 47 |

Intervals compare successive presentations within each minute. The full trace also includes the four minute boundaries. Requested rates are listed in order of first use within each minute.

After 45.005 s of preflight and a 1.5 s warmup, the phone presented 26,000 frames at 86.665 fps across the five minutes. There were 296 skipped submissions, 15 submissions without a presentation timestamp and 2 late commits.

#### What changed on screen

* GPU pressure triggered the first transition while the phone was still nominal. The sky moved from 1179 × 2556 to 786 × 1704 between 5.668 s and 6.035 s. Distant ground followed between 8.044 s and 8.344 s. The full drawable, markers and bars stayed native. The paired captures show the lit coasts and the same depth ordering throughout a moving camera pass.
* After a cool interval the ground and sky returned to full by 53.736 s. Pressure triggered another reduction at 54.195 s. Both passes were back at 2× by 56.195 s. The thermal state became fair at 66.706 s and stayed there. It never reached serious.
* The first of eight consecutive display intervals slower than 80 Hz ended at 87.635 s. Automatic first requested 80 Hz at 87.652 s, then 60 Hz at 89.202 s. It tried 120 Hz again four times. The final 60 Hz request began at 248.468 s. The worst second started at 87.802 s and the worst five seconds at 94.695 s.
* The largest gap, 91.686 ms, occurred on the return from the close view around 95.05 s. Of 296 skipped submissions, 241 coincided with an 80 Hz request. None coincided with a 60 Hz request. The slowdown began before the first 80 Hz request, so the trace alone cannot assign the stall to that request. The season pass accounted for 84 of the 135 intervals over 17 ms.

The [paired layer test](sustained.md) found atmosphere and clouds tied within measurement noise at roughly 1.21 ms each on the earlier full-resolution build. No layer was omitted in this study. **Efficient** starts with a reduced sky and distant ground while retaining sharp terrain on approach. The subsequent policy and its offline check are below.

The [media folder](captures/README.md#media-folder) contains `media/globe/acceptance/02720a8/sustained/`. Open `thermal.png` or `thermal.svg` for the timeline, `sky-before.jpg` and `sky-after.jpg` for the sky transition, and `sky-ground-before.jpg` and `sky-ground-after.jpg` for the terrain transition. Use `metrics.json` and `frames.csv` together to rerun the checker above. All times in this section are relative to the first measured frame.

### Earlier response to a warm, overloaded GPU

The **measured build is still 02720a8**. The current policy changes the rate request only. Its image quality, layer fades, thermal safety limits, interaction clock and close detail are unchanged. A new five-minute hardware run is needed to determine the actual presentation floor.

The CSV has 446 draw attempts at a requested 80 Hz. Of those, 241 had no submission. At 60 Hz, all 9,599 attempts submitted. All 54 presentation gaps above 17 ms in those 60 Hz intervals came within 1.926 s of stepping down. Among the 9,015 presentations at least two seconds into a 60 Hz interval, none exceeded 17 ms. The first stalled frames began at 120 Hz. This pattern argues for intervening earlier and leaving recovery time. It cannot show that the intermediate request caused the stalls.

While fair, keep 120 Hz when the GPU can sustain it. After the 64-frame startup allowance, a window above 7.6 ms followed immediately by one above the 8.333 ms display budget now goes straight to 60 Hz. For continuous movement wait at least 12 seconds and eight consecutive 60 Hz windows at or below 12.5 ms each before another trial. That leaves a quarter of the interval for composition. Repeated failures increase the wait to 36, then 60 seconds. A new touch after a rest can retry once the delay expires. A changed quality tier starts its own trial. The nominal-temperature policy stays unchanged.

#### Offline replay

The tool below uses the same Swift policy and eight-frame accumulator as the app. Each fair 120 Hz segment starts independently. Its replay stops at the first decision to switch away from 120. There is no assumption that the following samples would have occurred after a different choice. The CSV lacks the window position, so each segment is evaluated at all eight offsets. Times are seconds from the start of the existing study.

| Recorded 120 Hz segment while fair | Last draw feeding the earlier decision, range | First skipped submission |
| --- | --- | --- |
| 66.706–87.643 | 87.452–87.510 | 87.552 |
| 91.761–94.686 | 94.546–94.628 | 94.553 |
| 106.814–112.432 | 112.265–112.323 | 112.407 |
| 148.556–163.709 | 163.592–163.651 | 163.701 |
| 223.755–247.985 | 247.727–247.785 | 247.902 |

All 40 alignments produced a decision. The first segment supplied the inputs 42–100 ms before the first skip. The second segment began only 2.56 seconds into the old recovery, earlier than the new minimum delay. Some offsets there would have detected the pressure after a skip. Times refer to the draw that supplied the input. The real decision also waits for GPU completion and the next display callback. No replay value is a measured improvement in frame rate.

The same sensitivity test used the five [short device traces](weather-cost.md) from c427636, including the wet drag and repeated flight. Treating them as fair with **no startup grace**, none of the 18 recorded 120 Hz segments triggered a fallback at any of the eight offsets.

From `app/` on the Mac, set `MEDIA` to the local media folder and run the following commands. Columns show filename, start, end, offsets with a decision, earliest and latest input, and first draw lacking a GPU sample. All missing GPU samples in this sustained trace match absent submissions.

```sh
mkdir -p .cache
xcrun swiftc -O -parse-as-library ios/Runner/GlobeMath.swift ios/Runner/FramePacing.swift \
  tool/replay-pacing.swift -o .cache/replay-pacing
.cache/replay-pacing "$MEDIA/globe/acceptance/02720a8/sustained/frames.csv"
.cache/replay-pacing --fair-control "$MEDIA/globe/weather-cost/c427636"/{live/{drag,fly,duel},wet/drag,repeat/fly}.csv
```

### Earlier exploratory runs

On 29 December, the battery had just been charged from empty. Only the [short routes](performance.md#short-measurements-while-charging) ran on that build after reconnection.

Two earlier exploratory runs preceded the change to distant network detail and the new 80 Hz fallback in `ce80eed`. Neither establishes a 60 fps floor.

| Minute | `c4b025b` thermal · request | fps · longest gap, ms | `9cd97a9` thermal · request | fps · longest gap, ms |
| ---: | --- | ---: | --- | ---: |
| 1 | nominal · 120 Hz | 119.542 · 25.005 | nominal · 120 / 60 Hz | 72.422 · 58.345 |
| 2 | nominal → fair · 120 / 60 Hz | 87.718 · 66.681 | nominal → fair · 120 / 60 Hz | 54.330 · 79.183 |
| 3 | fair · 120 / 60 Hz | 80.906 · 29.173 | fair · 120 / 60 Hz | 45.812 · 104.188 |
| 4 | fair · 120 / 60 Hz | 67.350 · 45.843 | fair · 120 / 60 Hz | 46.016 · 70.848 |
| 5 | fair · 60 Hz | 65.021 · 45.843 | fair · 120 / 60 Hz | 40.036 · 79.183 |

The first trial rested for 45.008 s. It reached fair at 64.615 s and first requested 60 Hz at 79.142 s in minute two. Its worst rolling second had only 22 presentations. The next trial rested for 145.623 s. It first requested 60 Hz at 11.311 s in minute one, reached fair at 103.505 s and had a low of 14 presentations in one second. The battery emptied shortly afterward. The traces do not isolate the effect of battery state. Original reports and traces are in `media/globe/acceptance/c4b025b/sustained/` and `media/globe/acceptance/9cd97a9/sustained2/`.

The second trial also missed the fully reduced sky capture when a callback skipped submission. The checker rejected the incomplete pair. On `92c1392` an endpoint is consumed only after Metal has encoded the copy. The strict checker still rejects a missing image. On the `9a7aa96` simulator rehearsal, 960 frames submitted in 16 seconds. Draw intervals were 16.667 ms median, 16.984 ms p95 and 17.257 ms maximum. All four images passed inspection. The sky changed from 4.360 to 4.727 s, the ground from 5.727 to 6.044 s. This uses synthetic pressure on a nominal simulator.

The [earlier five-minute evidence](sustained.md) covers the whole-drawable renderer. The first attempt with a separate sky is recorded below.

## First automatic run on iPhone 15 Pro

**The 2× sky by itself failed the sustained test.** With a development-signed release build of `9105a8c`, iOS 27.2.1 reported 45 consecutive nominal seconds after a total rest of 152.76 s. Low Power Mode was off. The 300-second camera loop included all default layers, live weather and the 16-city draft. The game panels were absent.

At **43.460 s** the phone changed from nominal to fair. The app captured the last 1179 × 2556 sky on that draw. The first 786 × 1704 sky at full blend arrived at **43.826 s**. Ground, bars and weather overlays stayed at 1179 × 2556. The camera continued moving between these two captures. Use the matched simulator shots for a fixed-camera sharpness comparison.

| Minute | Presentations | Presented fps | Display median / p95 / max, ms | GPU p95 / max, ms |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 7,197 | 119.942 | 8.335 / 8.336 / 16.670 | 7.590 / 12.160 |
| 2 | 6,773 | 112.890 | 8.335 / 12.503 / 45.843 | 7.711 / 78.389 |
| 3 | 5,362 | 89.356 | 8.335 / 16.671 / 145.864 | 23.041 / 142.542 |
| 4 | 3,150 | 52.494 | 16.670 / 33.341 / 83.351 | 24.083 / 142.098 |
| 5 | 1,800 | 29.994 | 33.340 / 33.341 / 33.341 | 23.381 / 26.186 |

The first eight consecutive display intervals slower than 80 Hz began at 105.818 s. **The first request for 60 Hz came in minute two, at 108.098 s.** Several attempts to restore 120 Hz recovered briefly. At 203.460 s, in minute four, the system reported serious heat and the renderer requested 30 Hz. It stayed there until the end.

The phone displayed 24,282 frames at 80.936 fps overall. There were 1,409 skipped submissions, 34 submitted frames without a presentation timestamp and one late commit. During the transition, all 43 measured draws in the next 360 ms submitted. GPU time rose from a median 6.883 ms just before it to 8.842 ms during the blend and settled at 6.096 ms immediately after. The much larger stalls started a minute later, near the end of the close passes. Reducing sky resolution saved time but left too much sustained work at native size.

[Device report](captures/iphone-adaptive.json.gz) · [Frame trace](captures/iphone-adaptive.csv.gz). The corresponding `iphone-adaptive.svg` timeline, `iphone-adaptive-before.jpg` and `iphone-adaptive-after.jpg` are under `media/globe/quality/` in the [media folder](captures/README.md#media-folder). The images include a credit strip below the measured drawable.
