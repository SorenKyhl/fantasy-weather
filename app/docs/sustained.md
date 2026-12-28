# Five minutes with City bars

Full resolution dropped to 60 Hz in **minute two**. Efficient rendering requested 120 Hz for all five minutes. For extended play on an iPhone 15 Pro, I recommend **Layers → Camera → Efficient rendering**. Keep the full-resolution default for judging fine cloud, city and coastline detail. The [side-by-side views](captures/README.md#rendering-quality) show the tradeoff.

| Development build | First 60 Hz request | Display fps over five minutes | Peak gap |
| --- | --- | ---: | ---: |
| [Final · native 3×](captures/iphone-bars-full.svg) | 92.538 s · minute 2 | 78.491 | 16.674 ms |
| [Final · efficient 2×](captures/iphone-bars-efficient.svg) | Never | 119.972 | 12.503 ms |
| [Earlier · native 3×](captures/iphone-bars-sustained.svg) | 79.346 s · minute 2 | 75.854 | 16.670 ms |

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

## Final build · efficient rendering

**The rate never fell to 60 Hz.** On the same signed `b698264` build, the phone remained nominal and requested 120 Hz for the entire five minutes. It presented **35,992 frames at 119.972 fps**. All submissions were on time and each presented once. The 95th percentile display interval was 8.335 ms. Low Power Mode stayed off.

The only feature difference was [Efficient rendering](captures/efficient-control.jpg). The Metal surface used 786 × 1704 pixels. All default weather layers and City bars stayed enabled, with a station visible on every draw. The app was closed for just under seven minutes beforehand, including the time to unlock the phone. iOS reported nominal both before and after warm-up.

| Minute | Thermal | Requested Hz | Presented | Actual fps | Interval p95 / max, ms | GPU p95, ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 1 | Nominal | 120 | 7,199 | 119.975 | 8.335 / 8.335 | 6.913 |
| 2 | Nominal | 120 | 7,197 | 119.958 | 8.335 / 12.503 | 6.904 |
| 3 | Nominal | 120 | 7,199 | 119.975 | 8.335 / 8.335 | 6.872 |
| 4 | Nominal | 120 | 7,198 | 119.975 | 8.335 / 8.335 | 6.898 |
| 5 | Nominal | 120 | 7,199 | 119.975 | 8.335 / 8.335 | 6.900 |

There was one brief irregularity during the fifth return to orbit. At 78.607 and 78.636 seconds, two presentation gaps were **12.503 ms**. All other 35,989 gaps were 8.334–8.336 ms in the CSV. The [strict checker](../tool/check-bars.py) correctly fails `--require-120` because it requires every gap to be below 12.500 ms. It also checks requested rate, average fps, visibility and counts. Its thresholds are unchanged. There was no persistent change in cadence. The GPU took 6.037 ms at the median and 6.898 ms at p95. Individual GPU durations exceeded 8.33 ms on 81 draws. Several frames can be in flight at once. CPU through commit was 0.545 ms at p95.

[Device report](captures/iphone-bars-efficient.json) · [Every draw as a compressed CSV](captures/iphone-bars-efficient.csv.gz) · [Open the chart](captures/iphone-bars-efficient.svg)

<img src="captures/iphone-bars-efficient.svg" width="480" alt="Thermal state stays nominal, the request stays at 120 Hz and two isolated intervals peak at 12.503 ms.">

These tests each used one phone with its live weather and current UTC illumination. The app did not pin GPU clocks or measure watts. The 2× run began later and after a slightly longer rest. A thermal category does not establish identical starting temperatures. Comparing the two runs is useful for choosing a setting on this phone. It cannot guarantee a particular duration on another phone or in different ambient conditions.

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

**Atmosphere and clouds were the two largest costs.** In the [final 120 Hz diagnostic](captures/iphone-bars-costs.json) at nominal temperature, removing either saved about 1.21 ms. Their difference is below the measured control noise. In the [earlier 60 Hz diagnostic](captures/iphone-bars-costs-fair.json) at fair temperature, atmospheric scattering was the largest cost, followed by clouds. These are full-resolution comparisons of complete effects. The tests cannot assign the thermal transition to any single look revision.

The device rendered [1,919 diagnostic frames at 120 Hz](captures/iphone-bars-costs.csv) and [960 at 60 Hz](captures/iphone-bars-costs-fair.csv). The table gives the median GPU time saved when omitting a layer, followed by the median percentage of the reference frame. Each column uses the matching reference frames from its own run.

| Effect omitted | Pairs at 120 Hz | Saved at 120 Hz | Pairs at 60 Hz | Saved at 60 Hz |
| --- | ---: | ---: | ---: | ---: |
| Atmosphere | 86 | 1.213 ms · 19.56% | 43 | 2.445 ms · 23.83% |
| Clouds with shadows | 86 | 1.213 ms · 19.18% | 44 | 1.894 ms · 20.83% |
| Detail tiles | 86 | 0.308 ms · 5.04% | 43 | 0.518 ms · 5.75% |
| US radar | 86 | 0.260 ms · 4.08% | 42 | 0.428 ms · 4.60% |
| Bloom | 87 | 0.232 ms · 3.55% | 43 | 0.351 ms · 3.79% |
| City bar geometry and depth | 87 | 0.157 ms · 2.47% | 44 | 0.249 ms · 3.01% |
| City lights | 86 | 0.124 ms · 1.99% | 43 | 0.232 ms · 1.88% |
| Ocean reflection | 87 | 0.093 ms · 1.34% | 43 | 0.278 ms · 2.99% |
| Cloud shadows alone | 87 | 0.068 ms · 1.02% | 43 | 0.323 ms · 3.49% |
| Terrain normal strength | 87 | 0.020 ms · 0.33% | 43 | 0.091 ms · 1.28% |
| Unchanged control | 88 | 0.005 ms · 0.07% | 42 | 0.052 ms · 0.64% |

The control's median absolute error was 0.077 ms at 120 Hz and 0.152 ms at 60 Hz. Small differences near those scales are inconclusive. Savings overlap. For example, turning off clouds includes the shadow calculation.

## How to reproduce the long test

Start with the development build in portrait on a cool iPhone. Keep Low Power Mode off, leave the app visible and avoid touching the screen. Each command writes to a new ignored folder. Use the printed JSON path to analyze that run.

```sh
tool/measure-device.sh "$DEVICE" sustained
python3 tool/check-bars.py --timeline .cache/minutes.svg "$RUN/metrics.json"
# Let the phone cool between measurements.
GLOBE_ENABLE=efficient tool/measure-device.sh "$DEVICE" sustained
python3 tool/check-bars.py --timeline .cache/efficient.svg "$EFFICIENT_RUN/metrics.json"
tool/measure-device.sh "$DEVICE" costs
python3 tool/check-bars.py "$COST_RUN/metrics.json"
python3 tool/test_bar_study.py
```

To repeat the [full-resolution result](captures/iphone-bars-full.json) from this branch, run `python3 tool/check-bars.py --timeline .cache/full.svg docs/captures/iphone-bars-full.json`. The checker reads the accompanying compressed CSV directly. Hardware timestamps in JSON come from the phone, whose clock ran about 53 seconds ahead of the Mac. Timing differences use the monotonic display clock. The other tests above are independent launches.

The [five-minute mode](../ios/Runner/FrameProbe.swift) loops the same 16-second City bars route 18 times, then keeps 12 seconds of the next pass. It does not relaunch, pause or reset the GPU load estimator between visits. The globe starts at full draft view, approaches the Gulf, changes to snow, switches from Week to Season, shows temperature departure and season rain, then flies home. Live weather remains enabled. Each test starts after a 1.5-second warm-up. The long test temporarily keeps the display awake until completion, cancellation or suspension.

The report records the system's thermal category before warm-up and again with every draw, alongside the requested rate, Low Power Mode and GPU governor state. The CSV's `hz` column is the request to the display link. Differences of successive Metal `presented_us` timestamps measure actual display intervals. A change can take several draws to reach the screen. The [analysis](../tool/bar_study.py) also finds the first of eight consecutive intervals over 12.5 ms to distinguish an isolated long interval from sustained slowdown. Minute summaries use contiguous 60-second groups of draws. The plot retains intervals across those boundaries. Time zero is the end of warm-up.

The tables use device JSON, which calculates intervals before rounding. The CSV stores each presentation time to the nearest microsecond. Subtracting those rounded times can shift a gap by 0.001 ms. For example, the 2× display p95 is 8.335 ms in the device report and 8.336 ms in the CSV checker.

For the separate 16-second cost study, every other frame omits one effect behind an opaque cover. The adjacent full frames bracket the changing viewpoint and GPU clock. Each pair compares the middle GPU duration to the mean of its two neighbors. The script rejects triples crossing a metric, period, camera phase, power, thermal or refresh-rate transition, missing a GPU timestamp or spanning more than three requested intervals. A control omits nothing. The result is specific to the observed scene and lighting.
