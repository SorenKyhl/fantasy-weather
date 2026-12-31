# Globe timing under the game screens

See the [city card and duel study](weather-cost.md) for the later weekly view, with per-frame weather counters and the camera and sheet state logged separately.

The release build used a development signature on iPhone 15 Pro, iOS 27.2.1. The hardware probe counts Metal drawable presentations separately from Flutter build and raster timings. An idle Flutter tree may send zero frames while the globe continues to present. A 120 Hz request alone is insufficient evidence of 120 fps.

## Cause

The old app sometimes asked for **60 Hz before the scripted animation began**. In the original Home, sheet and flight samples, every GPU window in the 1.5 s native warmup already carried a 60 Hz request. The 60 Hz mode gave the GPU more time and it could run more slowly. Even the idle median of 6.088 ms exceeded the old 5.3 ms recovery threshold. Retrying on touch only near 1× excluded the new 1.92× home and 5.8× cities.

Two launches on `99c6dc3` show how the lock-in started without a game overlay. The first eight 100× draws averaged 47.816 ms at Full and 39.427 ms at Efficient. Both lost the 120 Hz request for the rest of the run. Switching the sky alone did not restore it. On the revised policy a nominal 100× launch started with window means of 17.884, 14.959, 12.759 and 9.524 ms. Within 0.45 s it reached 7.619 ms. The measured interval then held at 8.335 ms.

[FramePacing.swift](../ios/Runner/FramePacing.swift) gives the GPU 64 submitted frames to ramp, averages all eight samples per window and ignores performance estimates from other refresh rates. Three consecutive windows with both their mean and the smoothed mean over 7.6 ms trigger the cheaper sky in Automatic. Thermal pressure can also switch immediately. After a quality change the GPU gets a fresh trial. A late window above 9.6 ms adds one to the fallback counter. An on-time one removes two. At nominal temperature, 16 late windows trigger a 60 Hz request. Nominal retries begin after four seconds and back off to 12, 36 and 60 seconds. Thirty healthy windows at nominal restore the short delay.

At fair, a window above 7.6 ms followed by one above the 8.333 ms budget goes directly to 60 Hz. Continuous motion gets another 120 Hz trial after at least 12 seconds and eight successive windows no slower than 12.5 ms. A further failure extends the minimum delay to 36 seconds and then to 60. When motion starts after idle the time limit alone applies, so downclocking still allows another trial. The [recorded inputs](automatic-quality.md#earlier-response-to-a-warm-overloaded-gpu) explain why 80 Hz is no longer used as an intermediate step. Low Power Mode and serious or critical heat have separate limits.

## Original measurements

The game scripts run for 16 measured seconds after assets load and the probe warms. These results include every scripted pause. GPU times are milliseconds. The original build was `fe47eee`, with the earlier 1× framing. All four runs reported nominal.

| Route | Requested Hz | Presented fps | Interval p99 / max | GPU p50 / p95 / max | GPU over budget |
| --- | ---: | ---: | ---: | ---: | ---: |
| Idle Home | 60 | 59.988 | 16.670 / 16.670 | 6.088 / 10.131 / 10.637 | 0 |
| Sheet drag | 60 | 59.988 | 16.670 / 16.670 | 12.430 / 15.210 / 18.585 | 14 |
| Fly-to | 60 | 59.988 | 16.670 / 16.670 | 13.308 / 16.288 / 24.424 | 43 |
| Tabs | 120 | 119.975 | 8.335 / 8.335 | 6.182 / 6.845 / 8.527 | 3 |

The closer home framing alone on `99c6dc3` reached 119.975 fps for idle, 59.988 for drag and 59.925 for fly-to. The drag and flight still requested 60 Hz throughout. This baseline separates the framing change from the fix.

## Joint build with label pointers

On `ce4603b` the same four scripts ran after a continuous 45 s nominal thermal preflight **before each launch**. The full-screen label painter now passes touches behind its leader lines. On a 402 × 874 simulator an injected UIKit tap at (383, 367) selected Bangor with 4.19 inches, Back restored all 16 projected cities and a 100 pt pan moved the globe. A pill tap alone would not have exposed the intercepted touch.

| Route | Requested Hz | Presented fps | Interval p99 / max | GPU p50 / p95 / max | GPU over budget |
| --- | ---: | ---: | ---: | ---: | ---: |
| Idle Home | 120 | 119.975 | 8.335 / 8.335 | 6.453 / 6.839 / 7.179 | 0 |
| Sheet drag | 120 | 119.975 | 8.335 / 8.335 | 6.532 / 7.663 / 9.720 | 5 |
| Fly-to | 120 | 119.975 | 8.335 / 8.335 | 6.351 / 6.907 / 9.150 | 6 |
| Tabs | 120 | 119.975 | 8.335 / 8.335 | 6.449 / 6.845 / 8.246 | 0 |

The device recorded 7,679 presentations, 0 missing presentations and 0 late commits. Thermal readings during measurement were nominal. These measurements precede the rest policy. In particular, Flutter submitted no frames on idle Home. This version of the globe still drew at the interactive rate even with a stationary camera.

On the flight, Flutter reported one 24.994 ms vsync interval. Its p99 was 8.439 ms. The longest build was 6.353 ms and the longest raster duration was 3.598 ms. This report counts gaps between Flutter callbacks up to 100 ms, including brief pauses. It cannot distinguish a pause from a missed frame. The Metal drawable timestamps showed no corresponding delay. The screens lane [repeated the test with the card laid out before the first tap](screens/README.md) on `d00c8e0`.

The first preflight for fly-to was cancelled by contact before measurement started. The complete replacement passed its own nominal preflight. The two copies of every game report matched byte for byte. For each script the separately saved native report matched the in-app date and totals. Recomputing intervals from the Metal timestamps reproduced all percentiles within rounding tolerance.

## Matched camera comparison

The diagnostic build on `e14d079` recorded the scripted lens, orientation, tilt, screen offset and selected bar for every camera sample. Replaying those states in a second launch removes the game widgets, label pointers, scrim, animations and prototype controls together. Both launches retain the Flutter engine, the platform view and sixteen drafted cities. They use a 1179 × 2556 ground and a 786 × 1704 sky. All reported fair thermal state. Live observations, upload order and GPU clocks can differ between launches.

| Route | Shell mean GPU ms | Bare mean GPU ms | Difference | Shell / bare fps |
| --- | ---: | ---: | ---: | ---: |
| Home | 6.395 | 6.275 | +0.120 | 119.975 / 119.975 |
| Drag | 6.421 | 6.260 | +0.161 | 119.975 / 119.913 |
| Flight repeat | 6.073 | 6.312 | −0.239 | 119.975 / 119.850 |

At 5.8× during sheet drag, 866 samples averaged 6.709 ms with the shell and 6.280 ms bare. The energy spent by Flutter and the system compositor falls outside the globe’s command buffer. These differences estimate contention for the same GPU. They cannot isolate Core Animation cost or assign a separate number to one opacity layer. No Flutter change was necessary to recover the refresh request.

A first warm flight slowed sharply around 12 s, with 141 skipped submissions and a maximum 91.686 ms interval. The GPU reached 84.098 ms. The complete result was 103.157 fps. A separate native City bars run without the game also slowed at about 12 s, reaching 70.902 ms GPU time. Neither trace proves the source of the excursion. Forcing Full under fair heat repeatedly missed the budget on the 100× stress route, which led to the longer retry intervals above. Both first passes and repeats are retained.

## Rendering costs

- In the rotating omission study, removing the bars and depth attachment saved a median 0.158 ms across 87 bracketed samples with a 2× sky at a 120 Hz request. The median absolute control error was 0.089 ms. Clouds saved 0.599 ms and air saved 0.374 ms. The older 60 Hz study measured 0.388 ms for bars, 2.683 ms for clouds and 1.810 ms for air. Clock rates differed between the two studies.
- On the bare flight, the 1.92× portion averaged 6.301 ms and the 5.8× portion 6.405 ms. The run reached 176 resident pages and made 622 uploads. Replaying the same 1,920 camera samples with network imagery disabled and zero pages averaged 6.264 and 6.387 ms in those portions. Across the whole flight the difference was 0.011 ms. This is within run-to-run variation. Tiles are decoded off the render thread. The separate [100× measurements](sharpness.md#frame-and-texture-measurement) cover heavier uploads.

### How to repeat the checks

Use a development-signed release build on the selected phone. Keep Low Power Mode off and the phone in portrait. Start each run from nominal. Do not touch the phone during the scripts.

```sh
for route in idle drag fly tabs
do
    bash test/game/tool/measure-screens.sh "$DEVICE" "$route" .cache/screens
    bash tool/measure-device.sh "$DEVICE" read
done
bash tool/compare-shell.sh "$DEVICE" drag
bash tool/compare-shell.sh "$DEVICE" fly
GLOBE_DISABLE=network bash tool/measure-device.sh "$DEVICE" replay
bash tool/measure-device.sh "$DEVICE" costs
```

The A/B script opts into a local recording for one synthetic route. The comparison file contains camera state, relative times and a sample roster index. Normal launches record no camera path. A replay uses the nearest recorded pose on the current display clock. It retains the platform view and hides the game and debugging controls. Use `python3 tool/check-bars.py PATH/metrics.json` for the bracketed omission study.

### Evidence on the Mac

All paths below are relative to the [media folder](captures/README.md#media-folder).

| Folder | Contents |
| --- | --- |
| `screens/phone-joint/` | Four unchanged `screens-*.json` reports for ce4603b |
| `globe/pacing/joint/` | Matching independent Metal reports and losslessly compressed CSVs |
| `globe/pacing/before/` and `globe/pacing/h1/` | Earlier 1× and 1.92× game runs |
| `globe/pacing/idle/`, `drag/`, `fly-first/` and `fly/` | Shell, replay and fixture reports from the diagnostic build on e14d079 |
| `globe/pacing/diagnostics/` | `pre-h1-*` for the 99c6dc3 runs, `p1-*` for the first new pacing trials, `p3-no-network` for the matched replay on 9105a8c |
| `globe/pacing/touch/` | Simulator Home, Bangor, pan and native event trace |

The 99c6dc3 diagnostic sheet test with a null globe result in `globe/pacing/p1/` has no native sample. It is excluded from the timing table.
