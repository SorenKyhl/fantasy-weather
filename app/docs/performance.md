# Frame measurements

## iPhone 18 Pro simulator

27 December 2026, 20:46–20:47 UTC. iOS 27.2, Flutter 3.50.4 debug, Xcode 27.3, M3 Ultra host. Native Metal at the simulator's full 1206 × 2622 drawable size. Low Power Mode was off. The reported thermal state stayed nominal. Each trace ran for 16 seconds after 1.5 seconds of warm-up. Screen recording was off during measurement.

**The simulator submitted 960 frames at 60 Hz on each of the three runs.** It has no usable per-drawable presentation timestamp. These numbers describe the simulator and host, including the host GPU. Actual display cadence, touch-to-display latency, haptic feel, sustained heat and ProMotion remain open on the iPhone.

| Run with report and samples | Display callback p50 / p95 | Start of draw p50 / p95 | CPU through commit p95 | GPU p95 | Skipped / committed late |
| --- | ---: | ---: | ---: | ---: | ---: |
| [Camera route](captures/simulator-benchmark.json) · [CSV](captures/simulator-benchmark.csv) | 16.666 / 16.752 ms | 16.666 / 16.753 ms | 0.388 ms | 0.283 ms | 0 / 0 |
| [Live touch](captures/simulator-touch.json) · [CSV](captures/simulator-touch.csv) | 16.667 / 16.740 ms | 16.669 / 19.744 ms | 0.410 ms | 0.304 ms | 0 / 0 |
| [Route with wind](captures/simulator-wind.json) · [CSV](captures/simulator-wind.csv) | 16.667 / 16.799 ms | 16.668 / 16.801 ms | 0.393 ms | 0.305 ms | 0 / 0 |

The fixed route orbits, pinches, pans at the horizon, flies to Europe and returns. Both route runs use the same UTC and the dated maps shipped in the app. The wind run adds the optional GFS pass. The live run includes NOAA refreshes and 164 movement events delivered through UIKit. It selects Buffalo, flies in, pinches to the upper limit, pans both ways, zooms out, double-taps, resets and throws the globe eastward.

### Reading the traces

- For the live trace, the latest native move reached Metal submission in **0.437 ms median, 9.457 ms p95, 16.484 ms max**. All 164 movement samples were submitted before the corresponding target, with at least 8.806 ms of submission headroom across the run. This starts at receipt by the native view. It excludes digitizer delay, iOS dispatch before receipt and display scanout.
- The display callback starts an opportunity to draw. During a drag the render loop can [wait briefly for that refresh's movement](rendering-route.md#comparing-input-timing). The CPU draw intervals accordingly have a wider spread. The longest gap between draw starts in the touch run was 23.516 ms. No run in the table had an interval longer than 1.5 requested frame periods.
- The GPU times are Metal command-buffer timestamps. They exclude Flutter's UI and display composition. The renderer stores intermediate HDR color in RGBA16F, extracts and blurs bloom at quarter width and height, keeps at most two frames in flight and caps detail residency at six tiles. Wind draws only when enabled.
- Each CSV row is one draw attempt. Times ending in `_us` are signed microseconds from the start of the measurement, except `gpu_us` which is a duration. The timeline covers callback, latest native movement receipt, draw, drawable request, acquisition, encoding, commit, target and presentation. A blank value means unavailable. No touch coordinates, identifiers or account data are recorded.
- The JSON includes measurements per phase, percentiles, worst intervals, count of failed submissions, GPU overages, moving input and presentation where available. Counts of long draw intervals and late commits describe different failure modes. The saved [manual measurement](captures/measured-gestures.jpg) shows a separate run of the on-screen tool.

### Earlier findings

An [initial connected drag](captures/first-connected-touch.json) had eight long intervals on the main thread. The [independent display loop](captures/independent-touch.json) removed them in the subsequent test. The [first wind trial](captures/first-wind-run.json) had a 64.238 ms gap during pinch and three late submissions. It preceded the split drawable, encoding and commit timers, so its exact cause is unknown. [Two](captures/repeat-wind-run.json) [repeats](captures/repeat-wind-2.json) and the instrumented wind run above each submitted 960 frames without a missed deadline. Keep testing the first zoom from a cold launch on device.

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
4. For controlled repeats on an already installed app, `tool/measure-device.sh "$DEVICE" benchmark` runs the fixed route with local maps. `tool/measure-device.sh "$DEVICE" gestures` launches with normal live data and times manual movement. These commands relaunch only the globe. The `read` mode leaves it running.
5. Check displayed intervals against 16.67 ms at 60 Hz or 8.33 ms at 120 Hz. Compare the first run and a warm repeat after sustained interaction. Record requested rates, actual presentation count, thermal states and any changes in Low Power Mode. The simulator cannot establish these limits. The device-copy path still needs its first hardware check.
