# Automatic sky quality

Open **Layers → Camera → Rendering quality**. Automatic starts at full resolution. Full and Efficient lock the sky quality for the session. The image stays the same size and the same city remains under a fingertip throughout.

| iPhone 15 Pro at native scale | Ground, bars, radar, post | Sky and clouds |
| --- | --- | --- |
| Full | 1179 × 2556 | 1179 × 2556 |
| Efficient | 1179 × 2556 | 786 × 1704 |

[Previously](sustained.md), the whole drawable became softer. Lowering only cloud and atmosphere resolution saves about 56% of the samples in those two layers. Total GPU savings depend on the viewing angle and the cost of the extra render targets.

## How it changes

- [FramePacing.swift](../ios/Runner/FramePacing.swift) tracks the phone’s thermal state. Leaving nominal starts a 360 ms smoothstep cross-fade. Automatic waits for 45 continuous seconds at nominal before starting the return. A new warm interval restarts that clock. The manual choices bypass the timer and interpolate from the current blend.
- [Earth.metal](../assets/shaders/Earth.metal) computes the same optical properties in both paths. Full evaluates them inline. Efficient writes cloud radiance and shadow, atmospheric light and cloud cover, and transmission and cloud depth to three offscreen targets. A five-tap cubic filter reconstructs cloud lighting. Rays near the silhouette use the original native result to keep the limb free of bleed. The two paths blend at the current pose in linear light. No old image follows a moving finger.
- The CPU continues to project ground tiles at the same resolution. Geometry, depth tests, radar, lights, water and the final tone map stay native. A 2× or lower display needs no additional buffers. On a 3× iPhone 15 Pro the two half-float targets and one 8-bit target have a combined payload of about 25.5 MiB during Efficient and transition frames. Full releases them. Allocation failure falls back to inline shading.
- A fair phone can continue to request 120 Hz. A transition discards the old GPU estimate and allows seven windows to settle, retaining the 12 ms overrun guard. Low Power Mode caps active motion at 60 Hz. Serious or critical heat requests 30 Hz in motion and 15 Hz at rest. See the [rate policy](rendering-route.md#rendering-quality).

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

Use a cool phone with Low Power Mode off. Run `bash tool/measure-device.sh "$DEVICE" sustained` with the default settings. It loops the camera, both periods and three metrics with City bars and the live layers. Use `python3 tool/check-bars.py "$RUN/metrics.json" --timeline "$RUN/thermal.svg"`.

The CSV records requested refresh, actual presentation time, thermal state, power, active quality, mix and surface and sky dimensions. The sustained launch enables readback of the app’s Metal layer for two frames. The last Full draw and first Efficient draw each copy the actual finished target once. These draws are included in the timings. JPEG encoding and the credit footer happen after the run. Normal launches use framebuffer-only drawables. A run with no thermal change should have no pair. The device timing uses presentation timestamps, and the simulator can only measure draw cadence.

The adaptive iPhone run is pending device access. The [earlier five-minute evidence](sustained.md) covers a different renderer.
