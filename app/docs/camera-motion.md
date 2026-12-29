# Camera motion

Paths starting with `media/` refer to the [media folder](captures/README.md#media-folder) at `~/orchestrate/fantasy-weather/media/` on the host Mac.

Watch the 16.8-second simulator recording (`media/motion.mp4`) · [iPhone report](captures/iphone-motion-optical.json.gz) · [Every device frame](captures/iphone-motion-optical.csv.gz) · [Graph](captures/iphone-motion-optical.svg)

**Measurement scope.** The physical iPhone 15 Pro pinch traces are scripted routes after a 1.5-second warm-up. The extended 100× route takes 18 seconds. Earlier routes took 16 seconds. There is no human-touch trace. The [five-minute thermal test](sustained.md) uses the separate City bars route. The app samples thermal state during each short test. A separate simulator run injects UIKit gestures. Only a person can judge the feel of the haptics.

## What changed

The old pinch saturated quickly. On release its first correction could nearly stop the camera or reverse it immediately. The new camera accumulates finger separation in log space. Beyond 0.87× or 100× (6.35× in the early studies), excess distance `d` maps to `atan(3.7d)/3.7`. The slope starts at one, stays positive and tends to zero. Spreading the fingers farther continues to move the globe with progressively more resistance. The camera retains the excess so the return path follows the gesture.

A moving pinch keeps its velocity at lift, including when one finger stays down. Free zoom decelerates exponentially. A coast that reaches a limit splits the frame at the exact crossing time. Beyond the limit, a critically damped spring starts at the incoming position and speed. Its rest point relaxes to the limit to ease in the restoring force. One light impact is requested per excursion. Motion is integrated analytically so the same trajectory works at 60 and 120 Hz.

The pan axes carry velocity into a coast, a new touch or a flight. A flight blends a decaying incoming velocity with a quintic ease and can be retargeted in flight. Tilt starts at 1.6× with zero slope and curvature, then approaches 62°. The pinch anchor uses the globe projection to keep the point under the midpoint. [Implementation](../ios/Runner/GlobeCamera.swift) · [Regression tests](../ios/RunnerTests/RunnerTests.swift)

## Physical iPhone 15 Pro

### 100× while charging

On 29 December the iPhone 15 Pro ran the 18 s study on `92c1392`, iOS 27.2.1. With the phone charging, thermal state stayed **serious**, Low Power Mode off, and the renderer requested 60 Hz. All 1,080 callbacks submitted on time and presented at 59.988 fps. Display p50 / p95 / maximum were 16.670 / 16.670 / 16.670 ms in the device report. GPU p50 / p95 / maximum were 11.238 / 13.796 / 15.190 ms.

| Motion | Moving intervals | Lift | Speed immediately before / after lift, ×/s | Furthest | Settled |
| --- | ---: | ---: | ---: | ---: | ---: |
| Wide limit | 83 | 0.614920× | −0.039078 / −0.039078 | 0.614694× | 0.869999× |
| Free coast | 77 | 2.461508× | +2.071256 / +2.071256 | 2.836060× | 2.836060× |
| Close limit | 92 | 137.100815× | +19.501237 / +19.501237 | 137.308838× | 100.000031× |

Every moving interval advanced. All 17 handoffs preserved position and velocity at the recorded precision. The largest fractional difference from integrating adjacent velocities was 0.04035%. Both limit excursions issued one feedback request each. The test records requests, not the sensation. [Frame trace](captures/iphone-city/92c1392/motion.csv.gz) · [Report](captures/iphone-city/92c1392/motion.json.gz) · [Plot](captures/iphone-city/92c1392/motion.svg). Run `python3 tool/check-motion.py docs/captures/iphone-city/92c1392/motion.csv.gz` to repeat the checks.

### Earlier 6.35× development build

On `beb8f82` the [full-resolution replay](captures/iphone-motion-optical.json.gz) presented [all 1,919 draws](captures/iphone-motion-optical.csv.gz) at 119.913 fps over 16 seconds. The request stayed at 120 Hz and thermal state was nominal. The median and p95 display intervals were 8.335 ms. Two intervals reached 12.503 ms on the flight home, after the pinches.

| Pinch | Moving intervals | Zoom at lift | Speed before / after lift (×/s) | Extreme | End |
| --- | ---: | ---: | ---: | ---: | ---: |
| Past 0.87× | 167 | 0.61458 | −0.037909 / −0.037909 | 0.61433 | 0.87000 |
| Within bounds | 155 | 2.46297 | +2.066928 / +2.066928 | — | 2.83687 |
| Past 6.35× | 185 | 8.60074 | +1.484848 / +1.484848 | 8.61762 | 6.35000 |

All 507 moving intervals progressed without a pause. All 16 handoffs matched in zoom, zoom speed, tilt speed and pan speed at recorded precision. Each limit release requested one light impact, turned once and settled. Integrating the measured speeds predicted each adjacent change of zoom to within 0.000224×.

[![Earlier raw zoom and velocity curves, including movement past both limits](captures/iphone-motion-optical.svg)](captures/iphone-motion-optical.svg)

### Earlier lighting build

On `0f2c19a` with the lighting revisions and a thermal state of `fair`, both [first](captures/iphone-motion-look-fair.json.gz) and [repeat](captures/iphone-motion-look-fair-repeat.json.gz) motion routes presented 960 frames at 59.988 fps. All 252 moving pinch intervals in each trace advanced with the fingers. All 16 position, zoom speed, pan and tilt handoffs passed the continuity checks at 60 Hz, with two haptic requests per run.

The [first trace](captures/iphone-motion-look-fair.csv.gz) preserves −0.03929705×/s, +2.07355998×/s and +1.51282236×/s across the three releases. The free coast carried magnification from 2.458× to 2.832×. The extremes were 0.61476× and 8.61159×. The springs settled at 0.87× and 6.35×. View the graph (`media/iphone-motion-look-fair.svg`) or [inspect the repeat CSV](captures/iphone-motion-look-fair-repeat.csv.gz).

### City bars before the lighting changes

On `8593020` with City bars available, [1,920 consecutive frames](captures/iphone-motion-final.csv.gz) presented at 119.975 fps. The 507 intervals with moving fingers progressed monotonically. All 16 handoffs preserved zoom, zoom speed, pan speed and tilt speed at recorded precision. The three release speeds in ×/s were −0.03829271, +2.06082259 and +1.44540332, identical immediately before and after each lift. The two extremes were 0.61445× and 8.62944×. The probe recorded two limit feedback requests. [Display and GPU timing](performance.md#city-bars)

`media/iphone-motion-final.svg`

### First elastic camera build

[Original report](captures/iphone-motion.json.gz) · [Frame log](captures/iphone-motion.csv.gz)

The signed development build of `0a37e4a` ran on iOS 27.2.1 at 1179 × 2556 pixels. The [study](../ios/Runner/CameraStudy.swift) feeds deterministic two-finger spans, lifts and drags to the native camera input handler. It includes a one-finger hold, retargeting a flight and catching that flight by touch. A person did not perform this benchmark. The two haptic requests are measurable. How they feel still needs human judgment.

| Pinch | Moving intervals | Zoom at lift | Speed immediately before / after lift (×/s) | Extreme | End |
| --- | ---: | ---: | ---: | ---: | ---: |
| Out past 0.87× | 167 | 0.61486 | −0.038749 / −0.038749 | 0.61460 | 0.87000 |
| Release in range | 155 | 2.46489 | +2.065816 / +2.065816 | — | 2.83866 |
| In past 6.35× | 185 | 8.60318 | +1.477081 / +1.477081 | 8.61993 | 6.35000 |

All 507 successive pinch intervals moved in the intended direction. All 16 phase transitions had zero instantaneous change in zoom, zoom speed, pan speed and tilt speed at recorded precision. Both stretched releases turned once, returned without oscillation and requested one impact each. Integrating speed between adjacent frames with the trapezoid rule predicts each change in zoom to within 0.000224×. The native probe samples both sides of the input change at the same instant, then integrates motion for that refresh. Velocity can change naturally over the following 8.335 ms.

The display presented all 1,920 frames at **119.975 fps**. Median and p95 display intervals were 8.335 ms. GPU p50 / p95 / peak were 6.394 / 6.934 / 7.946 ms. No late submissions or skipped frames occurred. Thermal state was nominal during the 16 seconds. Median display callback to presentation was 24.846 ms. Physical touch latency cannot be inferred from this scripted path.

`media/iphone-motion.svg`

## Before and after

A separate local Swift replay compares frame differences at 120 Hz. Each pinch lasts 180 frames, with gain raised to `t²(2 − t)` for normalized time `t`. Each entry gives the speed from the last held interval and first free interval in ×/s. These frame averages include real acceleration over a refresh.

| Start and pinch gain | Previous `ba218af` | Elastic `0a37e4a` |
| --- | ---: | ---: |
| 1×, shrink to ⅓ span | −0.0086 → +1.4468 | −0.0346 → −0.0261 |
| 1.2×, spread by 2.5 | +1.8406 → +0.0606 | +1.8533 → +1.8112 |
| 3.2×, spread by 4 | +0.1714 → −12.5131 | +1.1174 → +0.9410 |

## UIKit repeat on the final build

The iPhone 18 Pro simulator test (`media/simulator-limits-optical.json`) on `beb8f82` used real UIKit touch dispatch with scripted pinch, swipe and tap events. All 960 frame records (`media/simulator-limits-optical.csv`) committed on time. The three pinches progressed through **76, 69 and 83 consecutive intervals** from the first delivered movement through the last two-finger sample. The last held magnifications were 0.614×, 2.408× and 8.245×. Neither stretch stalled or reversed. Each requested one impact. The trace recorded no instantaneous jumps at contact or release.

Some initial contacts spent up to six frames with two fingers down before the first movement. The checker starts with the interval into that movement. All 106 movement samples reached commit within 11.426 ms of native receipt, with a median of 1.339 ms and p95 of 9.553 ms. The p95 draw-start interval was 20.404 ms because the simulator waits briefly within a refresh for input. Its display-link callback interval was 16.908 ms at p95. These are simulator timings through command submission. The [physical display measurements](performance.md) come from the phone.

## Repeat the checks

From `app/`, choose a single installed development build and unlocked iPhone, or one booted simulator. Leave the app visible while the script runs. Use the returned directory to check a new CSV.

```sh
tool/measure-device.sh "$DEVICE" motion
tool/measure-simulator.sh "$SIM" motion
python3 tool/check-motion.py docs/captures/iphone-motion-optical.csv.gz --plot .cache/zoom.svg
python3 tool/check-motion.py "$HOME/orchestrate/fantasy-weather/media/simulator-motion.csv"
python3 tool/check-motion.py --uikit-limits "$HOME/orchestrate/fantasy-weather/media/simulator-limits-optical.csv"
```

The simulator replay (`media/simulator-motion.json`) submitted all 960 frames (`media/simulator-motion.csv`) at 60 Hz. A separate UIKit touch pass (`media/simulator-limits-touch.json`) sent three two-finger pinches, two swipes, a double tap and a return home through the simulator. Its 960 frames (`media/simulator-limits-touch.csv`) cover 103 movement events and two limit impacts. Initial finger contact can precede movement. After movement began, the three pinches never stalled or reversed. With fb-idb already on the interpreter path and `IDB_SOCKET` targeting the chosen 402 × 874 point simulator, run `GLOBE_GESTURES=limits tool/measure-simulator.sh "$SIM" gestures tool/drive-touch.py`. For a human trace on iPhone, open **Layers → Camera → Measure my gestures**, exercise the camera, then run `tool/measure-device.sh "$DEVICE" read`. Only numeric camera and rendering measurements are saved.
