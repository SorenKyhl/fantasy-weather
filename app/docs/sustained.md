# Five minutes with City bars

## Final build · full resolution

**The iPhone 15 Pro went from 120 to 60 Hz in minute two, at 92.538 s.** The first 11,102 draws presented at 119.975 fps. When iOS changed from nominal to fair, the app's heat guard requested 60 Hz on the same draw. Actual intervals changed at 92.578 s. The remaining 12,446 draws presented at 59.988 fps. The GPU load guard was still allowing 120 Hz at the switch and changed state at 93.329 s. Low Power Mode stayed off.

The development-signed Flutter release build `b698264` used the 1179 × 2556 drawable on iOS 27.2.1. This is the unmodified default look plus City bars. Wind and Efficient rendering were off. The app had been closed for six minutes and iOS reported nominal before and after the warm-up. The screen stayed in portrait. The phone's weather cache at readback contained [global infrared, GOES, US radar and lightning density](data-sources.md#verification). iOS supplies a thermal category without a temperature in degrees.

| Minute | Thermal | Requested Hz | Presented | Actual fps | Interval p95 / max, ms | GPU p95, ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 1 | Nominal | 120 | 7,199 | 119.975 | 8.335 / 8.338 | 7.050 |
| 2 | Nominal → fair | 120 → 60 | 5,551 | 92.519 | 16.670 / 16.670 | 13.041 |
| 3 | Fair | 60 | 3,600 | 59.988 | 16.670 / 16.670 | 13.658 |
| 4 | Fair | 60 | 3,599 | 59.988 | 16.670 / 16.674 | 13.654 |
| 5 | Fair | 60 | 3,599 | 59.988 | 16.670 / 16.670 | 13.638 |

Across 300 seconds the app averaged 78.491 fps. All **23,548 draws** presented once. There were no skipped submissions, late commits or duplicate presentation times. The longest interval measured 16.674 ms. Sixteen individual GPU durations exceeded the requested budget. While requesting 120 Hz, GPU time was 6.365 ms at the median and 7.089 ms at p95. At 60 Hz those values were 9.392 and 13.654 ms. The CPU time through commit was 0.628 ms at p95 overall.

[Device report](captures/iphone-bars-full.json) · [Every draw as a compressed CSV](captures/iphone-bars-full.csv.gz) · [Open the chart](captures/iphone-bars-full.svg)

<img src="captures/iphone-bars-full.svg" width="480" alt="The iPhone reports fair at 92.54 seconds and the request falls to 60 Hz in the second minute.">

## Earlier full-resolution run on ee0cc5e

The earlier build also dropped to 60 Hz during minute two. The iPhone 15 Pro first reported `fair` at 79.346 s, and the app requested 60 Hz in that same draw. The first sustained change in display spacing began at 79.396 s. The GPU cost guard was still allowing 120 Hz. It switched off at 83.331 s as GPU times at the slower rate increased. The thermal state stayed fair to the end.

The phone had been at idle for roughly ten minutes after the previous tests. Thermal state was nominal before warm-up and at the start of measurement. Low Power Mode was off throughout. The development-signed Flutter release build ran at **1179 × 2556** in portrait on iOS 27.2.1, with the default effects, live weather and City bars. Optional wind stayed off. The shader includes all six lighting changes and the [optimized sampling](performance.md#shading-work-per-frame).

| Minute | Thermal | Requested Hz | Presented | Actual fps | Interval p95 / max, ms | GPU p95, ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 1 | Nominal | 120 | 7,198 | 119.975 | 8.335 / 8.340 | 7.163 |
| 2 | Nominal → fair | 120 → 60 | 4,761 | 79.339 | 16.670 / 16.670 | 13.253 |
| 3 | Fair | 60 | 3,599 | 59.988 | 16.670 / 16.670 | 13.599 |
| 4 | Fair | 60 | 3,600 | 59.988 | 16.670 / 16.670 | 13.665 |
| 5 | Fair | 60 | 3,599 | 59.988 | 16.670 / 16.670 | 13.588 |

Every draw produced a distinct presentation, **22,757 in total**, with zero skipped or late submissions. Every frame had a city in view. Fourteen GPU durations exceeded their individual budgets. The longest display interval was 16.670 ms. Overall 75.854 fps combines two different cadences. The 9,519 draws requesting 120 Hz had a median GPU time of 6.377 ms and a p95 of 7.215 ms.

[Device report](captures/iphone-bars-sustained.json) · [Every draw as a compressed CSV](captures/iphone-bars-sustained.csv.gz) · [Open the chart](captures/iphone-bars-sustained.svg)

<img src="captures/iphone-bars-sustained.svg" width="480" alt="The thermal state turns fair at 79.35 seconds. The request drops to 60 Hz and actual display spacing changes to 16.67 ms.">

## Where GPU time goes

**Atmospheric scattering** saved the most time in a separate [warm run](captures/iphone-bars-costs-fair.json) at 60 Hz immediately afterward. Clouds came second. [All 960 observations](captures/iphone-bars-costs-fair.csv) include the omitted layer and timings. These estimates cover complete effects. They cannot identify the contribution of an individual shader change to heating.

| Effect omitted | Pairs | Median saving, ms | Median share |
| --- | ---: | ---: | ---: |
| Atmosphere | 43 | 2.445 | 23.83% |
| Clouds including shadows | 44 | 1.894 | 20.83% |
| Detail tiles | 43 | 0.518 | 5.75% |
| US radar | 42 | 0.428 | 4.60% |
| Bloom | 43 | 0.351 | 3.79% |
| Cloud shadows alone | 43 | 0.323 | 3.49% |
| Ocean reflection | 43 | 0.278 | 2.99% |
| City bar geometry and depth | 44 | 0.249 | 3.01% |
| City lights | 43 | 0.232 | 1.88% |
| Terrain normal strength | 43 | 0.091 | 1.28% |
| Unchanged control | 42 | 0.052 | 0.64% |

The control's median absolute error was 0.152 ms. Small differences near that scale are inconclusive. Savings in milliseconds and percentages are medians of the individual pairs. The time spent in each pair varies with the view and the GPU clock.

### How to reproduce the long test

Start with the development build in portrait on a cool iPhone. Keep Low Power Mode off, leave the app visible and avoid touching the screen. Each command writes to a new ignored folder. Use the printed JSON path to analyze that run.

```sh
tool/measure-device.sh "$DEVICE" sustained
python3 tool/check-bars.py --timeline .cache/minutes.svg "$RUN/metrics.json"
tool/measure-device.sh "$DEVICE" costs
python3 tool/check-bars.py "$COST_RUN/metrics.json"
python3 tool/test_bar_study.py
```

To repeat the [full-resolution result](captures/iphone-bars-full.json) from this branch, run `python3 tool/check-bars.py --timeline .cache/full.svg docs/captures/iphone-bars-full.json`. The checker reads the accompanying compressed CSV directly. Hardware timestamps in JSON come from the phone, whose clock ran about 53 seconds ahead of the Mac. Timing differences use the monotonic display clock. The other tests above are independent launches.

The [five-minute mode](../ios/Runner/FrameProbe.swift) loops the same 16-second City bars route 18 times, then keeps 12 seconds of the next pass. It does not relaunch, pause or reset the GPU load estimator between visits. The globe starts at full draft view, approaches the Gulf, changes to snow, switches from Week to Season, shows temperature departure and season rain, then flies home. Live weather remains enabled. Each test starts after a 1.5-second warm-up. The long test temporarily keeps the display awake until completion, cancellation or suspension.

The report records the system's thermal category before warm-up and again with every draw, alongside the requested rate, Low Power Mode and GPU governor state. The CSV's `hz` column is the request to the display link. Differences of successive Metal `presented_us` timestamps measure actual display intervals. A change can take several draws to reach the screen. The [analysis](../tool/bar_study.py) also finds the first of eight consecutive intervals over 12.5 ms to distinguish an isolated long interval from sustained slowdown. Minute summaries use contiguous 60-second groups of draws. The plot retains intervals across those boundaries. Time zero is the end of warm-up.

For the separate 16-second cost study, every other frame omits one effect behind an opaque cover. The adjacent full frames bracket the changing viewpoint and GPU clock. Each pair compares the middle GPU duration to the mean of its two neighbors. The script rejects triples crossing a metric, period, camera phase, power, thermal or refresh-rate transition, missing a GPU timestamp or spanning more than three requested intervals. A control omits nothing. Savings overlap between effects, so they cannot be summed. These are estimates for the measured scenes and illumination. Each estimate covers the entire effect, including work present before the look changes.
