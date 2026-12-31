# Frame measurements

Paths starting with `media/` refer to the [media folder](captures/README.md#media-folder) at `~/orchestrate/fantasy-weather/media/` on the host Mac.

For the current build see [game screen timing](game-pacing.md), the [five-minute automatic run](automatic-quality.md) and [100× tile arrivals](sharpness.md#frame-and-texture-measurement). The measurements below cover the earlier whole-drawable settings.

## Physical iPhone 15 Pro

### Short measurements while charging

On 29 December 2026, `92c1392` ran on the iPhone 15 Pro with iOS 27.2.1. The battery had emptied and the phone was charging. The [city weather tables](city-weather.md#iphone-15-pro) separate measured station intensity, thermal state, local detail, actual frame intervals and GPU cost.

| Route | Thermal state · request | Observed fps | Display p95, ms |
| --- | --- | ---: | ---: |
| 18 weather views off / on | fair · 120 Hz | 119.920 / 119.753 | 8.335 / 8.335 |
| Moving off / on | serious · 60 Hz | 59.487 / 45.964 | 20.838 / 29.173 |
| [100× San Francisco and New York](sharpness.md#frame-and-texture-measurement) | serious · 60 Hz | 59.988 each | 16.671 each |
| [18 s camera study](camera-motion.md#physical-iphone-15-pro) | serious · 60 Hz | 59.988 | 16.670 |

Weather detail reduced during the first set and the hot moving test drew only curtains. **The moving weather test fell below 60 fps.** The separate five-minute [Automatic study](automatic-quality.md#iphone-15-pro-on-30-december-2026) started at 100% and nominal temperature. Minute averages stayed above 60 fps, with brief drops to 21 presentations in a rolling second.

### Before the 100× extension

**[Five minutes with City bars](sustained.md)** started at 120 Hz. The app requested 60 Hz in minute two, at 92.538 seconds on `beb8f82` and 79.346 seconds on `c61563b`, when the iPhone reported `fair`. The [full-resolution chart](captures/iphone-bars-full.svg) shows the transition. With [Efficient rendering](captures/iphone-bars-efficient.svg) on `beb8f82`, the phone stayed nominal with a 120 Hz request throughout and presented all 35,992 frames at 119.972 fps. Two intervals reached 12.503 ms. [Compare the complete traces and cost by effect](sustained.md).

### Previous short routes

The following three tests used normal 3× rendering on the installed `beb8f82` release build. They ran after the lower-resolution test. Each requested a single refresh rate. All draws presented exactly once, with zero missed or late commits.

| 16-second test | Thermal | Requested | Presented | fps | Interval p95 / peak, ms | GPU p95 / peak, ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| [Pinch limits and coast](captures/iphone-motion-optical.json.gz) · [CSV](captures/iphone-motion-optical.csv.gz) · [Graph](captures/iphone-motion-optical.svg) | Nominal | 120 Hz | 1,919 | 119.913 | 8.335 / 12.503 | 6.866 / 8.030 |
| [Paired effect costs](captures/iphone-bars-costs.json.gz) · [CSV](captures/iphone-bars-costs.csv.gz) | Nominal | 120 Hz | 1,919 | 119.975 | 8.335 / 8.335 | 7.023 / 9.139 |
| [City bars and wind](captures/iphone-bars-optical-wind.json.gz) · [CSV](captures/iphone-bars-optical-wind.csv.gz) | Fair | 60 Hz | 960 | 59.988 | 16.670 / 16.670 | 13.691 / 16.870 |

During the camera's return home, two presentation gaps reached 12.503 ms at 14.907 and 14.928 seconds. The three pinch phases remained continuous. The first launch with wind produced no new report. The table includes its successful repeat with wind enabled and the phone at fair. The [cost diagnostic](sustained.md#where-gpu-time-goes) uses an opaque cover during alternating effects and measures GPU time only for comparison. It is separate from the sustained, fully visible runs.

### Earlier measurements

A [City bars run with all six visual changes](#lighting-and-terrain-update) held **119.975 fps** on a cool phone. On a warmer phone the app requested 60 Hz. Earlier [camera and City bars tests](#city-bars) include the combined wind and columns run.

Each device JSON identifies the hardware alongside its matching raw CSV. The first 19 reports through `8593020` gained `deviceModel` and `hardwareModel` after capture, verified against Xcode's record for the measured phone (iPhone 15 Pro, `iPhone16,1`). All frame samples and timing values are unchanged. New reports include the hardware class at capture time. Other hardware keeps its model code until verified.

27–28 December 2026 UTC. Development-signed Flutter release build, iOS 27.2.1, native 1179 × 2556 drawable unless specified. These measurements use Metal's per-drawable [presented time](https://developer.apple.com/documentation/metal/mtldrawable/presentedtime). Each short route ran for 16 seconds after a 1.5-second warm-up. Low Power Mode was off. Unless labeled otherwise, the thermal state was nominal. These are short runs. Sustained gameplay in heat or while charging can produce different results.

### Lighting and terrain update

After the six visual changes, `0f2c19a` rendered the full City bars route at **119.975 fps** on a cool iPhone 15 Pro. The preceding run at nominal temperature went to 60 Hz late in the skyline. At a thermal state of `fair` the frame governor requested 60 Hz throughout. All six 16-second traces below used live weather or the [scripted camera](camera-motion.md) and the native 1179 × 2556 drawable. Low Power Mode was off.

| Run in order | Thermal state | Presented | fps | Display p95 / max, ms | GPU p95 / max, ms |
| --- | --- | ---: | ---: | ---: | ---: |
| [City bars](captures/iphone-bars-look-fair.json.gz) · [CSV](captures/iphone-bars-look-fair.csv.gz) | Fair | 960 | 59.988 | 16.670 / 20.838 | 16.733 / 25.876 |
| [Repeat](captures/iphone-bars-look-fair-repeat.json.gz) · [CSV](captures/iphone-bars-look-fair-repeat.csv.gz) | Fair | 960 | 59.988 | 16.670 / 16.670 | 13.629 / 17.853 |
| [Camera](captures/iphone-motion-look-fair.json.gz) · [CSV](captures/iphone-motion-look-fair.csv.gz) · `media/iphone-motion-look-fair.svg` | Fair | 960 | 59.988 | 16.670 / 16.670 | 13.325 / 14.700 |
| [City bars after rest](captures/iphone-bars-look-transition.json.gz) · [CSV](captures/iphone-bars-look-transition.csv.gz) | Nominal | 1,738 | 108.653 | 16.670 / 16.670 | 7.750 / 16.789 |
| [City bars repeat](captures/iphone-bars-look.json.gz) · [CSV](captures/iphone-bars-look.csv.gz) | Nominal | 1,919 | 119.975 | 8.335 / 8.336 | 7.526 / 9.088 |
| [Camera repeat](captures/iphone-motion-look-fair-repeat.json.gz) · [CSV](captures/iphone-motion-look-fair-repeat.csv.gz) | Fair | 960 | 59.988 | 16.670 / 16.670 | 13.675 / 16.155 |

The initial launch produced no fresh report and is excluded. Every recorded draw presented once. No submission was skipped or late. The first warm run had 49 GPU times beyond the 16.67 ms budget. Three presentation intervals exceeded 20 ms with a maximum of 20.838 ms. The first cool run switched from 120 to 60 Hz at 12.96 s after several eight-frame windows approached 7.9 ms. The 120 Hz repeat had six individual GPU times above 8.33 ms without a display gap. A single run cannot establish sustained ProMotion performance.

### Earlier globe routes

The three original display runs below precede the elastic camera update. The [new motion run](camera-motion.md) presented 1,920 frames at 119.975 fps on the same device while testing both zoom limits and velocity handoffs.

| Run with report and samples | Presented | Mean fps | Display p50 / p95 / max | GPU p50 / p95 | CPU through commit p95 |
| --- | ---: | ---: | ---: | ---: | ---: |
| [Saved maps](captures/iphone-camera.json.gz) · [CSV](captures/iphone-camera.csv.gz) | 1,920 | 119.975 | 8.335 / 8.335 / 8.335 ms | 6.565 / 6.920 ms | 0.450 ms |
| [With wind](captures/iphone-wind.json.gz) · [CSV](captures/iphone-wind.csv.gz) | 1,244 | 77.671 | 16.670 / 16.670 / 16.670 ms | 6.806 / 13.587 ms | 0.518 ms |
| [Live weather](captures/iphone-live.json.gz) · [CSV](captures/iphone-live.csv.gz) | 1,919 | 119.975 | 8.335 / 8.335 / 8.335 ms | 6.510 / 6.935 ms | 0.442 ms |

All 5,083 frames were submitted and presented. The three traces contain zero missed submissions, zero late commits and zero GPU durations over the requested frame budget. The live run spans 1,918 successive intervals of 8.335 ms between its first and last displays. The first sample's position within the measurement window accounts for a one-frame difference in count. The wind run spans 566 intervals of 8.335 ms and 677 of 16.67 ms. Its mean describes the switch between two refresh rates.

**Responsiveness.** Median display callback to presentation was 24.884 ms with the saved maps, 24.879 ms with live weather and 32.813 ms with wind. Several frames can be in the display pipeline at once. The automatic route feeds camera motions directly. Finger-to-display latency and haptic feel need a hands-on check. The [simulator gesture trace](#reading-the-traces) isolates time from UIKit movement receipt to submission. To measure a person's input on the phone, use **Layers → Camera → Measure my gestures**.

### Initial hardware tests

| Run and frame samples | Presented | Display p50 / p95 / max | GPU p50 / p95 | Callback to display p50 |
| --- | ---: | ---: | ---: | ---: |
| [Camera route](captures/iphone-initial-camera.json.gz) · [CSV](captures/iphone-initial-camera.csv.gz) | 960 at 59.988 fps | 16.67 / 16.67 / 33.34 ms | 13.33 / 14.93 ms | 33.22 ms |
| [Live data](captures/iphone-initial-live.json.gz) · [CSV](captures/iphone-initial-live.csv.gz) | 960 at 59.988 fps | 16.67 / 16.67 / 33.34 ms | 11.17 / 11.40 ms | 33.23 ms |

The very first launch produced no report. The next camera route used the same dated maps as the simulator. All 960 submissions beat the display link's CPU deadline. All 540 presentations across orbit, pinch and horizon pan stayed at a regular cadence. Two flight intervals reached 25.005 ms and one return interval reached 33.34 ms, followed or preceded by shorter intervals. The second window exercised the live map loads with the camera still. It recorded zero finger movements, one 25 ms gap and one 33 ms gap.

The initial GPU times exceed an 8.33 ms frame period. The governor requested 60 Hz throughout each sample. A typical frame took two refresh intervals from callback to presentation, including GPU and composition. This explains why checking submission times alone misses a latency cost. The device clock ran about 53 seconds ahead of the host. Saved JSON timestamps come from the phone and all durations use monotonic clocks.

### Display link comparison

With the Metal display link and the same full-size drawable, the [camera test](captures/iphone-metal-camera.json.gz) ([CSV](captures/iphone-metal-camera.csv.gz)) presented 1,238 frames. It held 119.98 fps throughout the opening orbit, then switched to 59.99 fps during the pinch. Of the 1,237 measured intervals, 556 were 8.335 ms and 681 were 16.67 ms. The longest was 16.671 ms. Median callback-to-display time measured 24.91 ms at 120 Hz and 32.95 ms at 60 Hz.

The [live camera test](captures/iphone-metal-live.json.gz) ([CSV](captures/iphone-metal-live.csv.gz)) used current maps and UTC. It stayed at 59.99 fps throughout. All 960 frames were presented, with 16.671 ms maximum spacing. The [rendering decision](rendering-route.md#which-display-clock) explains the simulator difference and the subsequent change to test for ProMotion again after idle.

## City bars

The iPhone 15 Pro presented **7,679 of 7,679 frames at 119.975 fps** in four consecutive 16-second tests of `8593020`. The first two runs exercised City bars with the default weather layers. The third exercised both zoom limits. The last combined City bars with optional wind. The phone remained in portrait, with nominal thermal state and Low Power Mode off. The full-resolution 1179 × 2556 drawable and requested 120 Hz rate remained constant.

| Hardware route | Presented | Display p95 / max, ms | GPU p50 / p95 / max, ms | CPU p95, ms |
| --- | ---: | ---: | ---: | ---: |
| [City bars](captures/iphone-bars.json.gz) · [CSV](captures/iphone-bars.csv.gz) | 1,919 | 8.335 / 8.335 | 6.467 / 7.296 / 8.773 | 0.580 |
| [Repeat](captures/iphone-bars-warm.json.gz) · [CSV](captures/iphone-bars-warm.csv.gz) | 1,920 | 8.335 / 8.335 | 6.411 / 7.363 / 8.474 | 0.581 |
| [Camera](captures/iphone-motion-final.json.gz) · [CSV](captures/iphone-motion-final.csv.gz) · `media/iphone-motion-final.svg` | 1,920 | 8.335 / 8.335 | 6.487 / 6.928 / 7.799 | 0.562 |
| [City bars with wind](captures/iphone-bars-wind.json.gz) · [CSV](captures/iphone-bars-wind.csv.gz) | 1,920 | 8.335 / 8.339 | 6.509 / 7.658 / 9.008 | 0.607 |

Each timestamp is distinct within its run. The renderer committed on time in every case. Eleven individual GPU durations exceeded 8.33 ms across the three City bars runs, without a missed display. Frame spacing in the table uses the original high-precision timestamps. The CSV rounds each timestamp to the nearest microsecond before subtraction, which can shift individual gaps by 0.001 ms. The first GPU window of the repeat averaged 10.410 ms. The next two were 4.566 and 4.478 ms. The phone clock was ahead of the host, so the reports retain the device UTC and use monotonic time for all intervals.

Compare the earlier rate change to both revised launches (`media/iphone-bars.svg`). The teal line shows actual display spacing and the amber line shows the corresponding GPU time. Both use every recorded frame. Run `python3 tool/check-bars.py --plot comparison.svg docs/captures/iphone-bars-transition.json.gz docs/captures/iphone-bars.json.gz docs/captures/iphone-bars-warm.json.gz` from `app/` to reproduce it.

The corresponding simulator repeats each submitted 960 frames. City bars (`media/simulator-bars-ramp.json` and `media/simulator-bars-ramp.csv`), camera (`media/simulator-motion-ramp.json` and `media/simulator-motion-ramp.csv`) and City bars with wind (`media/simulator-bars-wind-ramp.json` and `media/simulator-bars-wind-ramp.csv`) ran at the simulator's 60 Hz. The combined test had Metal API Validation on.

### Route and earlier runs

The [16-second test](../ios/Runner/GlobeScene.swift) moves from all eight stations to a tilted skyline, switches to snow, changes periods, shows temperature departure, returns to season rain and flies back to the draft. The [layer](city-bars.md) uses the bundled scoring snapshot and live weather imagery. Wind stays off. The path tests the actual Metal scene and emits metric changes to Flutter. Use the touch recording (`media/bars.mp4`) to see the same controls operated through UIKit.

The [first run](captures/iphone-bars-rotation.json.gz) ([CSV](captures/iphone-bars-rotation.csv.gz)) changed orientation during the approach. Of 1,215 submitted frames, 1,211 had presentation times and two shared a timestamp. The longest gap was 33.34 ms. The [portrait repeat](captures/iphone-bars-baseline.json.gz) ([CSV](captures/iphone-bars-baseline.csv.gz)) presented all 1,307 frames at 81.608 fps overall. It maintained 119.975 fps through the approach, then the 7 ms governor lowered the request to 60 Hz. GPU time at the approach's 95th percentile was 7.105 ms with a peak of 7.282 ms.

Build `27320b6` increased the sustained cutoff to 7.58 ms, retaining a 9% reserve at 120 Hz, thermal and Low Power Mode limits. It also staggered retraction to avoid a momentary gap between columns as the comparison changes.

With that governor, the [next test](captures/iphone-bars-transition.json.gz) ([CSV](captures/iphone-bars-transition.csv.gz)) held 119.975 fps through the temperature comparison but switched to 60 Hz at 12.924 seconds. It averaged 108.409 fps. Two consecutive repeats held 119.975 fps throughout, with [1,920](captures/iphone-bars-repeat.json.gz) ([CSV](captures/iphone-bars-repeat.csv.gz)) and [1,919](captures/iphone-bars-confirm.json.gz) ([CSV](captures/iphone-bars-confirm.csv.gz)) distinct presentation timestamps. All three runs used build `5089bea` on the same phone.

The governor used to inspect only every eighth GPU duration. Starting one frame earlier could put a different set of brief spikes into the estimate. In the first run's 120 Hz portion, shifting the sample offset between 0 and 7 moved the peak smoothed estimate from 7.17 to 7.69 ms, enough to cross the threshold. The [updated measurement](../ios/Runner/FramePacing.swift) averages every frame in each eight-frame window, resetting on a rate change. The smoothing weight for each window is 0.2. Replaying those same durations at all eight offsets produced peaks from 7.19 to 7.29 ms. The governor still drops to 60 Hz on a single frame over 12 ms, a full window over 8.33 ms after warm-up or sustained load above 7.58 ms.

Two launch tests of `42301d0` revealed a second issue. In the [first](captures/iphone-bars-cold.json.gz) ([CSV](captures/iphone-bars-cold.csv.gz)) and [repeat](captures/iphone-bars-cold-repeat.json.gz) ([CSV](captures/iphone-bars-cold-repeat.csv.gz)) the app already requested 60 Hz by the first measured frame. All 959 and 960 frames presented at 59.988 fps. The reports show nominal thermal state and Low Power Mode off. They do not include the preceding warm-up costs.

During the initial clock ramp, a lone slow frame could bypass the averaging window. The updated code measures the first 24 frames in complete groups of eight. It still backs off when a whole group reaches 12 ms on average. After that ramp the single-frame safeguard applies as well. Results from the previous refresh rate cannot lower a new request. The JSON now includes `warmupGPUWindows` with the rate, cost and time before the measured route to make startup decisions visible.

The initial simulator route (`media/simulator-bars.json` and `media/simulator-bars.csv`) recorded 960 of 960 submissions at 60.000 fps, with at least one station in frame throughout. Median, p95 and maximum draw spacing were 16.667, 17.215 and 18.134 ms. Host GPU p95 was 0.277 ms. Only physical device measurements can establish presentation cadence.

### Wind and City bars together

Turning on both layers exposed a nil depth state in the wind pass. Metal API Validation flagged the first combined draw. The wind vertices now use the read-only depth state and leave the planet depth available to the columns. A second simulator test (`media/simulator-bars-wind.json` and `media/simulator-bars-wind.csv`) with validation enabled submitted 960/960 frames, with no assertions, failed frames or missed deadlines. This test exercises both vertex paths and retains the default weather layers. Run it with `SIMCTL_CHILD_MTL_DEBUG_LAYER=1 SIMCTL_CHILD_GLOBE_ENABLE=wind tool/measure-simulator.sh "$SIM" bars`. The script checks that validation started and the wind texture arrived.

In a separate test, eight UIKit taps selected all eight cities in draft order from orbit. With New Orleans in focus (`media/bars-wind.jpg`), switching to snow left a selected dot (`media/bars-missing.jpg`) and explicitly reported the missing comparison. Changing metrics rapidly during retraction still arrived at the chosen period and metric.

### Simulator verification of 42301d0

The iPhone 18 Pro simulator submitted all 2,880 frames across the three repeats, without a late commit. Metal API Validation was enabled for the second and third routes. Both City bars runs had projected stations in frame for all 960 samples.

| Test and report | Submitted | Draw spacing p50 / p95 / max | Host GPU p95 |
| --- | ---: | ---: | ---: |
| City bars (`media/simulator-bars-final.json`) · `media/simulator-bars-final.csv` | 960 | 16.667 / 16.836 / 18.319 ms | 0.282 ms |
| Camera (`media/simulator-motion-final.json`) · `media/simulator-motion-final.csv` | 960 | 16.667 / 16.837 / 18.182 ms | 0.355 ms |
| City bars with wind (`media/simulator-bars-wind-final.json`) · `media/simulator-bars-wind-final.csv` | 960 | 16.667 / 16.829 / 18.431 ms | 0.373 ms |

### Check a City bars measurement

Run the following from `app/` on a specific unlocked phone. The measurement command prints the path to a new `metrics.json`. The checker reads the neighboring CSV and recalculates rates and intervals for each phase. Its optional `--require-120` check requires distinct presentations for every frame, columns throughout the route, no missed commit deadlines and no presentation interval exceeding 1.5 refresh periods.

```sh
tool/measure-device.sh "$DEVICE" bars
python3 tool/check-bars.py --require-120 /path/to/metrics.json
tool/measure-simulator.sh "$SIM" bars
python3 tool/check-bars.py "$HOME/orchestrate/fantasy-weather/media/simulator-bars.json"
```

## iPhone 18 Pro simulator

### Sustained route and quality changes

With Metal API Validation on, the five-minute simulator run (`media/simulator-bars-sustained.json`) submitted 18,000 of 18,000 draws (`media/simulator-bars-sustained.csv.gz`). At least one city was in frame on every draw. The draw interval was 16.667 ms at the median, 16.820 ms at p95 and 18.288 ms at worst. Compare the [iPhone test](sustained.md) for actual presentation timing. The simulator does not model the phone's thermal response.

The quality switch test (`media/simulator-quality-touch.json`) tapped Buffalo at 2×, flew to the Gulf, selected New Orleans and returned home to select Buffalo again at 3×. The runner logged both drawable sizes, 804 × 1748 and 1206 × 2622. All 960 draws (`media/simulator-quality-touch.csv`) submitted on time. The [touch driver](../tool/drive-touch.py) checks both switch transitions through UIKit accessibility. With an existing fb-idb socket configured, run the following from `app/`.

```sh
SIMCTL_CHILD_MTL_DEBUG_LAYER=1 tool/measure-simulator.sh "$SIM" sustained
SIMCTL_CHILD_MTL_DEBUG_LAYER=1 SIMCTL_CHILD_GLOBE_ENABLE=cityBars GLOBE_GESTURES=quality \
  tool/measure-simulator.sh "$SIM" gestures tool/drive-touch.py
```

### Final simulator checks

The full-resolution run with wind and City bars (`media/simulator-bars-full-wind.json`) and the 2× version (`media/simulator-bars-efficient-wind.json`) both submitted 960 of 960 frames with Metal API Validation enabled and zero late commits. Draw intervals at p95 were 16.875 and 16.813 ms. Both use the [same controls and camera path](city-bars.md). 3× frames (`media/simulator-bars-full-wind.csv`) · 2× frames (`media/simulator-bars-efficient-wind.csv`).

One scripted camera run (`media/simulator-motion-optical.json`) on `beb8f82` had one late commit during free coast, 5.367 seconds into the trace (`media/simulator-motion-optical.csv`). It waited 28.717 ms for the drawable and the next draw started 29.059 ms after the previous one. The repeat (`media/simulator-motion-optical-repeat.json`) submitted all 960 frames (`media/simulator-motion-optical-repeat.csv`) on time, with a maximum draw interval of 18.226 ms. The motion checker found continuous zoom and velocity at all 16 input transitions in both runs. The simulator uses CADisplayLink and requests a drawable. The iPhone receives one from CAMetalDisplayLink and reports individual presentation timestamps.

### Lighting and terrain verification

The 23:12–23:14 UTC runs of `0f2c19a` each submitted 960 of 960 frames without a late commit, failed callback or missed submission. The simulator reports submission and draw times only. Its GPU runs on the Mac.

| Route | Submit fps | Draw intervals p50 / p95 / max, ms | CPU p95, ms | GPU p95, ms |
| --- | ---: | ---: | ---: | ---: |
| City bars (`media/simulator-bars-look.json`) · `media/simulator-bars-look.csv` | 60.000 | 16.667 / 16.803 / 18.054 | 0.586 | 0.352 |
| Camera (`media/simulator-motion-look.json`) · `media/simulator-motion-look.csv` | 60.000 | 16.662 / 17.785 / 18.173 | 0.591 | 0.351 |
| City bars with wind and Metal API Validation (`media/simulator-bars-look-wind.json`) · `media/simulator-bars-look-wind.csv` | 59.996 | 16.664 / 17.753 / 18.141 | 1.091 | 0.350 |

### Earlier live gesture routes

27 December 2026, 21:18–21:20 UTC. iOS 27.2, Flutter 3.50.4 debug, Xcode 27.3, M3 Ultra host. Native Metal at the simulator's full 1206 × 2622 drawable size. Low Power Mode was off. The reported thermal state stayed nominal. Each trace ran for 16 seconds after 1.5 seconds of warm-up. Screen recording was off during measurement.

**The simulator submitted 960 frames at 60 Hz on each of the three runs.** It has no usable per-drawable presentation timestamp. These numbers describe the simulator and host, including the host GPU. Use hardware traces for actual display cadence.

| Run with report and samples | Display callback p50 / p95 | Start of draw p50 / p95 | CPU through commit p95 | GPU p95 | Skipped / committed late |
| --- | ---: | ---: | ---: | ---: | ---: |
| Camera route (`media/simulator-benchmark.json`) · `media/simulator-benchmark.csv` | 16.666 / 16.824 ms | 16.667 / 16.826 ms | 0.590 ms | 0.325 ms | 0 / 0 |
| Live touch (`media/simulator-touch.json`) · `media/simulator-touch.csv` | 16.667 / 16.828 ms | 16.672 / 21.062 ms | 0.480 ms | 0.336 ms | 0 / 0 |
| Route with wind (`media/simulator-wind.json`) · `media/simulator-wind.csv` | 16.667 / 16.839 ms | 16.666 / 16.838 ms | 0.529 ms | 0.344 ms | 0 / 0 |

The fixed route orbits, pinches, pans at the horizon, flies to Europe and returns. Both route runs use the same UTC and the dated maps shipped in the app. The wind run adds the optional GFS pass. The live run includes NOAA refreshes and 164 movement events delivered through UIKit. It selects Buffalo, flies in, pinches to the upper limit, pans both ways, zooms out, double-taps, resets and throws the globe eastward.

### Reading the traces

- For the live trace, the latest native move reached Metal submission in **0.422 ms median, 9.269 ms p95, 10.567 ms max**. All 164 movement samples were submitted before the corresponding target, with at least 7.896 ms of submission headroom across the run. This starts at receipt by the native view. It excludes digitizer delay, iOS dispatch before receipt and display scanout.
- The display callback starts an opportunity to draw. During a drag the render loop can [wait briefly for that refresh's movement](rendering-route.md#comparing-input-timing). The CPU draw intervals accordingly have a wider spread. The longest gap between draw starts in the touch run was 24.242 ms. No run in the table had an interval longer than 1.5 requested frame periods.
- The GPU times are Metal command-buffer timestamps. They exclude Flutter's UI and display composition. The renderer stores intermediate HDR color in RGBA16F, extracts and blurs bloom at quarter width and height, keeps at most two frames in flight and caps detail residency at six tiles. Wind draws only when enabled.
- Each CSV row is one draw attempt. Times ending in `_us` are signed microseconds from the start of the measurement, except `gpu_us` which is a duration. The timeline covers callback, latest native movement receipt, draw, drawable request, acquisition, encoding, commit, target and presentation. A blank value means unavailable. No touch coordinates, identifiers or account data are recorded.
- The JSON includes measurements per phase, percentiles, worst intervals, count of failed submissions, GPU overages, moving input and presentation where available. Counts of long draw intervals and late commits describe different failure modes. The saved manual measurement (`media/measured-gestures.jpg`) shows a separate run of the on-screen tool.

### Earlier findings

An initial connected drag (`media/first-connected-touch.json`) had eight long intervals on the main thread. The independent display loop (`media/independent-touch.json`) removed them in the subsequent test. The first wind trial (`media/first-wind-run.json`) had a 64.238 ms gap during pinch and three late submissions. It preceded the split drawable, encoding and commit timers, so its exact cause is unknown. Two (`media/repeat-wind-run.json`) repeats (`media/repeat-wind-2.json`) and the instrumented wind run above each submitted 960 frames without a missed deadline. Keep testing the first zoom from a cold launch on device.

## Rendering cost

The [renderer](../ios/Runner/GlobeRenderer.swift) draws one opaque full-screen triangle for the Earth and one for the final tone mapping pass. At home, the disc occupies about 32% of this portrait screen. Pixels outside the atmosphere return before reading the surface textures or integrating the air. The two cloud heights, shadows, night emission and weather share the Earth pass. With bloom on, three more passes at one quarter width and height bring the total to about **2.19 screen areas** of color writes before markers, optional wind and Flutter composition. This counts target pixels, not texture reads or GPU time.

The compressed assets occupy about 20.6 MiB including the [sharpened land tiles](captures/look/#09--land-detail). The following are calculated uncompressed texture sizes at 1206 × 2622, including the mip chains. They exclude the display drawable pool, transient decode and upload buffers, driver alignment, Flutter and the rest of the process.

| Allocation | MiB |
| --- | ---: |
| Day, relief, ocean mask, night, cloud variation and solar table | 121.6 |
| Global IR, US satellite and radar | 24.0 |
| Linear HDR scene and two bloom targets | 27.1 |
| Six close-up tiles, including their light channel | 33.0 |
| Optional surface wind | 0.25 |

That gives about 173 MiB at startup after the maps load and 206 MiB with all six pages plus wind. The [streamer](../ios/Runner/DetailTiles.swift) releases close-up pages after eight seconds back at orbit. A memory warning clears them and pauses detail reads for 15 seconds. Returning to the base map keeps the view usable.

### Shading work per frame

The [Earth shader](../assets/shaders/Earth.metal) in `66f59e9` skips the global infrared sample where the regional image has full weight. The blend zone still uses both. Where even the largest possible detail perturbation would leave a column transparent, the shader skips its fine lighting. It still projects ground shadows and checks radar there. For a ray entirely within the Earth's shadow, the shader accumulates optical depth once and skips direct solar illumination.

Across eight fixed views (`media/simulator-shader-delta.json`), **53 of 23,753,376 pixels** changed relative to the previous shader. The maximum difference in any channel was one 8-bit level. This compares the simulator's RGB PNGs at 1206 × 2622, excluding the first 160 rows for the cutout. The Pacific gradient measurements (`media/look/06-final.json`) were unchanged at all three zooms. The combined wind and City bars check (`media/simulator-bars-fast-wind.json`) with Metal API Validation submitted all 960 frames (`media/simulator-bars-fast-wind.csv`). The simulator's p95 time to commit was 0.923 ms.

## Image stability under small rotations

The lighting revision (`media/simulator-stability-look.json`) and `66f59e9` produced identical reports. The test repeats the three views below and adds Pacific cloud ridges and the sharpened Southwest. Two stationary captures plus nine positions sharing the second capture give **50 renders**. All five stationary pairs matched pixel for pixel below the 160 rows occupied by the simulator cutout. Of 67,875,150 local luma comparisons, one exceeded 16 codes, a single peak in the Americas view. At that pixel the sequence was 54.7, 77.7, 99.3, 80.9, 56.7, 38.3, 25.9, 20.7, 20.0.

| View | Center step | Samples | Excursion p99.9 / max |
| --- | ---: | ---: | ---: |
| Americas at dusk, 1× | 0.18 px | 7,149,968 | 1.72 / 18.35 |
| Italy at night, 5.7× | 0.23 px | 14,883,400 | 1.57 / 11.65 |
| Pacific glint, 2.3× | 0.22 px | 16,538,284 | 2.00 / 10.92 |
| North Pacific clouds, 6.33× | 0.13 px | 14,618,954 | 1.93 / 9.07 |
| Southwest terrain, 6.28× | 0.14 px | 14,684,544 | 1.00 / 15.92 |

The first pass used a fixed 1.8-second delay. That could catch two views at different phases of the tile fade and produced 167 excursions above 16 near the Pacific islands. The [capture tool](../tool/capture-simulator.sh) now waits for the simulator GPU to complete a draw with all requested pages at full weight. The timing change applies only to fixed simulator captures. It does not hold back frames during direct interaction. The counts above measure settled frames and steady camera steps.

### Efficient rendering

At 2× the same five views (`media/simulator-stability-efficient.json`) gave identical stationary pairs. None of 67,899,461 local luma comparisons exceeded 16 levels. The largest excursion was 12.405 over the Southwest. The phone display composites the 2× layer into the 3× viewport, which softens fine detail and reduces pixel-to-pixel variation. This test uses settled views, so it does not establish stability during a page swap or a rapidly moving gesture. Reproduce it with `python3 tool/measure-stability.py "$SIM" --efficient`.

The 2× correction keeps stars and bloom closer to their native apparent size. The full-resolution RGB output before and after that correction was identical below the simulator cutout for both [City bars views](captures/README.md#rendering-quality), the [Pacific dawn](captures/look/06-twilight-b.jpg) and the [cloud and night reference poses](captures/README.md#photographic-comparisons) numbered 04 and 03.

### Original three views

For each view I captured the same position twice, then moved east in eight small steps. All 30 renders use fixed UTC, cloud drift time and weather, with the full HDR and bloom passes. The two stationary frames in each set were **pixel-identical** below the first 160 rows. Those rows contain the simulator's Dynamic Island mask, which varied between launches.

| View | Motion at center per step | Samples | Local brightness change p99.9 / max |
| --- | ---: | ---: | ---: |
| Americas at dusk, 1× | 0.18 px | 7,121,751 | 1.21 / 12.07 |
| Italy at night, 5.7× | 0.23 px | 14,483,553 | 2.28 / 19.89 |
| Pacific glint, 2.3× | 0.22 px | 16,538,627 | 1.00 / 8.21 |

At each pixel, track the luma of three consecutive positions on a 0–255 scale. A monotonic change scores zero. For a local peak or trough, measure the smaller difference from its neighbors. Use pixels brighter than 5 in the middle view. Six samples exceeded 16, all in the night view. Their traces each showed one trough as a dark gap between lights passed the pixel. This test isolates the renderer from video compression. It cannot detect every motion artifact, especially during changing weather, page loading or abrupt changes of speed.

Detailed results (`media/simulator-stability.json`) list the latitude, longitude, zoom, step in degrees and UTC for each pass. Reproduce on the booted simulator with `tool/measure-stability.py "$SIM"` from `app/` in a Python environment with NumPy and Pillow. It analyzes the original PNGs from the capture helper.

## Repeat on a simulator

Run from `app/`. Supply the ID of a specific booted iPhone 18 Pro simulator with this build installed. The scripts do not boot, erase or shut down devices. To reproduce the touch sequence, the optional driver needs an existing local fb-idb companion connected to that simulator and a Python environment containing its client. Without the optional third argument, exercise the globe by hand.

```sh
tool/measure-simulator.sh "$SIM" benchmark
SIMCTL_CHILD_GLOBE_ENABLE=wind tool/measure-simulator.sh "$SIM" benchmark
IDB_SOCKET=/path/to/companion.sock tool/measure-simulator.sh "$SIM" gestures tool/drive-touch.py
```

## Repeat on the iPhone

Use an unlocked, trusted development device with Developer Mode enabled and a development-signed release build. Start with Low Power Mode off and the device cool. The release build's app name, ID and team come from [Identity.xcconfig](../ios/Flutter/Identity.xcconfig). No App Store record or archive is needed.

1. Open **Layers → Camera → Measure frame times**. Let the route finish. Tapping Earth cancels. The display result takes priority when the hardware supplies it.
2. Before another run, copy the JSON and CSV with `tool/measure-device.sh "$DEVICE" read`. The app replaces the previous pair in its own Library/Caches each time. The script creates a separate local directory per copy.
3. Choose **Measure my gestures** and pan, pinch and double-tap for 16 seconds. Read the files again. Also check the two light haptic events by selecting a marker and crossing each zoom limit.
4. For controlled repeats on an already installed app, `tool/measure-device.sh "$DEVICE" benchmark` runs the fixed route with local maps. `tool/measure-device.sh "$DEVICE" gestures` launches with normal live data and times manual movement. `tool/measure-device.sh "$DEVICE" liveRoute` exercises the camera automatically with live sources and leaves the current globe open. These commands relaunch only the globe. The `read` mode leaves it running.
5. Check displayed intervals against 16.67 ms at 60 Hz or 8.33 ms at 120 Hz. Compare the first run and a warm repeat after sustained interaction. Record requested rates, actual presentation count, thermal states and any changes in Low Power Mode. The simulator cannot establish these limits. The readback script was verified over Wi-Fi on the iPhone 15 Pro.
