# Automatic sky quality

Open **Layers → Camera → Rendering quality**. Automatic starts at full resolution. Full and Efficient lock the sky quality for the session. The image stays the same size and the same city remains under a fingertip throughout.

| iPhone 15 Pro at native scale | Ground, bars, radar, post | Sky and clouds |
| --- | --- | --- |
| Full | 1179 × 2556 | 1179 × 2556 |
| Efficient | 1179 × 2556 | 786 × 1704 |

[Previously](sustained.md), the whole drawable became softer. Lowering only cloud and atmosphere resolution saves about 56% of the samples in those two layers. Total GPU savings depend on the viewing angle and the cost of the extra render targets.

## How it changes

- [FramePacing.swift](../ios/Runner/FramePacing.swift) tracks the phone’s thermal state. Leaving nominal or running above the [GPU threshold](game-pacing.md#cause) starts a 360 ms smoothstep cross-fade. Automatic waits for 45 continuous seconds at nominal without renewed pressure before starting the return. A new warm interval restarts that clock. The manual choices bypass the timer and interpolate from the current blend.
- [Earth.metal](../assets/shaders/Earth.metal) computes the same optical properties in both paths. Full evaluates them inline. Efficient writes cloud radiance and shadow, atmospheric light and cloud cover, and transmission and cloud depth to three offscreen targets. A five-tap cubic filter reconstructs cloud lighting. Rays near the silhouette use the original native result to keep the limb free of bleed. The two paths blend at the current pose in linear light. No old image follows a moving finger.
- The CPU continues to project ground tiles at the same resolution. Geometry, depth tests, radar, lights, water and the final tone map stay native. A 2× or lower display needs no additional buffers. On a 3× iPhone 15 Pro the two half-float targets and one 8-bit target have a combined payload of about 25.5 MiB during Efficient and transition frames. Full releases them. Allocation failure falls back to inline shading.
- A fair phone can continue to request 120 Hz. A transition discards the old GPU estimate and allows eight windows of eight submitted frames for clock changes and the fade. A single expensive frame cannot cancel the trial. Low Power Mode caps active motion at 60 Hz. Serious or critical heat requests 30 Hz in motion and 15 Hz at rest. See the [rate policy](rendering-route.md#rendering-quality).

## Simulator checks

All files below are in the [media folder](captures/README.md#media-folder) under `media/globe/quality/`. Run `bash tool/capture-quality.sh "$SIM"` on the iPhone 18 Pro simulator. Compare the original PNG frames in the command output. The gallery contains the full-size JPEGs with credit intact.

| Pair • Full and Efficient | Mean absolute RGB difference on 0–255 scale | 99th percentile |
| --- | ---: | ---: |
| San Francisco, 100× day • `sf-*.jpg` | 0.1030 | 2 |
| New York, 100× night • `ny-*.jpg` | 0.0191 | 1 |
| San Francisco with clouds and air disabled • `ground-*.jpg` | 0 | 0 |
| Orbit • `orbit-*.jpg` | 0.6010 | 13 |

The matched 1206 × 2622 frames use [the same poses and sun](sharpness.md#two-places-three-zooms). The comparison covers all columns and rows 160–2369, excluding the cutout and attribution. The ground-only control had zero changed values. At 100× Full, no color channel changed by more than one code value compared with the signed 719b10a build. The 22-second Efficient metro trace (`efficient-metro`) recorded 1,320 submissions at 60.000 Hz. The longest of 378 intervals next to a tile upload was 18.176 ms. There were no missing pages.

`SIMCTL_CHILD_GLOBE_REHEARSE_SKY=1 SIMCTL_CHILD_MTL_DEBUG_LAYER=1 bash tool/measure-simulator.sh "$SIM" bars` injects a fair input to the sky policy **only on the simulator**. The report labels this rehearsal and records the real system state independently. The first rehearsal with eight cities (`rehearsal`) recorded 960 draws at 60.000 Hz. The last full sky at 4.354 s and the first fully reduced sky at 4.721 s are `rehearsal-before.jpg` and `rehearsal-after.jpg`. Both surfaces measured 1206 × 2622. The sky changed from 1206 × 2622 to 804 × 1748. The UIKit quality test (`quality-taps`) entered Efficient and Full through the segmented control and selected Buffalo, New Orleans and Buffalo again.

EOxCloudless [https://cloudless.eox.at](https://cloudless.eox.at) by [EOX IT Services GmbH](https://eox.at) (Contains modified Copernicus Sentinel data 2016 & 2017). Color and lighting adapted under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

## Five-minute hardware protocol

Use a phone with Low Power Mode off. Run `GLOBE_COOL_START=1 bash tool/measure-device.sh "$DEVICE" sustained`. The optional preflight pauses the renderer until 45 consecutive nominal seconds have elapsed. It cancels if the phone has not cooled within six minutes. The rest time is separate from the 1.5 s warmup and 300 s study. Without this flag the test begins immediately. It loops the camera, both periods and three metrics with City bars and the live layers. Use `python3 tool/check-bars.py "$RUN/metrics.json" --timeline "$RUN/thermal.svg"`.

The CSV records requested refresh, actual presentation time, thermal state, power, active quality, mix and surface and sky dimensions. The sustained launch enables readback of the app’s Metal layer for two frames. The last Full draw and first Efficient draw each copy the actual finished target once. These draws are included in the timings. JPEG encoding and the credit footer happen after the run. Normal launches use framebuffer-only drawables. A run with no quality change has no pair. Compare the recorded thermal and sky events, since the GPU budget can also trigger a switch. The device timing uses presentation timestamps, and the simulator can only measure draw cadence.

The adaptive iPhone run is pending device access. The [earlier five-minute evidence](sustained.md) covers a different renderer.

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
