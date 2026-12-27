# Camera motion

[Watch the 16.8-second simulator recording](captures/motion.mp4) · [iPhone report](captures/iphone-motion.json) · [Every device frame](captures/iphone-motion.csv) · [Graph](captures/iphone-motion.svg)

## What changed

The old pinch saturated quickly. On release its first correction could nearly stop the camera or reverse it immediately. The new camera accumulates finger separation in log space. Beyond 0.87× or 6.35×, excess distance `d` maps to `atan(3.7d)/3.7`. The slope starts at one, stays positive and tends to zero. Spreading the fingers farther continues to move the globe with progressively more resistance. The camera retains the excess so the return path follows the gesture.

A moving pinch keeps its velocity at lift, including when one finger stays down. Free zoom decelerates exponentially. A coast that reaches a limit splits the frame at the exact crossing time. Beyond the limit, a critically damped spring starts at the incoming position and speed. Its rest point relaxes to the limit to ease in the restoring force. One light impact is requested per excursion. Motion is integrated analytically so the same trajectory works at 60 and 120 Hz.

The pan axes carry velocity into a coast, a new touch or a flight. A flight blends a decaying incoming velocity with a quintic ease and can be retargeted in flight. Tilt starts at 1.6× with zero slope and curvature, then approaches 62°. The pinch anchor uses the globe projection to keep the point under the midpoint. [Implementation](../ios/Runner/GlobeCamera.swift) · [Regression tests](../ios/RunnerTests/RunnerTests.swift)

## Physical iPhone 15 Pro

The signed development build of `d9f9b71` ran on iOS 27.2.1 at 1179 × 2556 pixels. The [study](../ios/Runner/CameraStudy.swift) feeds deterministic two-finger spans, lifts and drags to the native camera input handler. It includes a one-finger hold, retargeting a flight and catching that flight by touch. A person did not perform this benchmark. The two haptic requests are measurable. How they feel still needs human judgment.

| Pinch | Moving intervals | Zoom at lift | Speed immediately before / after lift (×/s) | Extreme | End |
| --- | ---: | ---: | ---: | ---: | ---: |
| Out past 0.87× | 167 | 0.61486 | −0.038749 / −0.038749 | 0.61460 | 0.87000 |
| Release in range | 155 | 2.46489 | +2.065816 / +2.065816 | — | 2.83866 |
| In past 6.35× | 185 | 8.60318 | +1.477081 / +1.477081 | 8.61993 | 6.35000 |

All 507 successive pinch intervals moved in the intended direction. All 16 phase transitions had zero instantaneous change in zoom, zoom speed, pan speed and tilt speed at recorded precision. Both stretched releases turned once, returned without oscillation and requested one impact each. Integrating speed between adjacent frames with the trapezoid rule predicts each change in zoom to within 0.000224×. The native probe samples both sides of the input change at the same instant, then integrates motion for that refresh. Velocity can change naturally over the following 8.335 ms.

The display presented all 1,920 frames at **119.975 fps**. Median and p95 display intervals were 8.335 ms. GPU p50 / p95 / peak were 6.394 / 6.934 / 7.946 ms. No late submissions or skipped frames occurred. Thermal state was nominal during the 16 seconds. Median display callback to presentation was 24.846 ms. Physical touch latency cannot be inferred from this scripted path.

[![Unsmoothed zoom and velocity on the iPhone, with lift marked by a dot](captures/iphone-motion.svg)](captures/iphone-motion.svg)

## Before and after

A separate local Swift replay compares frame differences at 120 Hz. Each pinch lasts 180 frames, with gain raised to `t²(2 − t)` for normalized time `t`. Each entry gives the speed from the last held interval and first free interval in ×/s. These frame averages include real acceleration over a refresh.

| Start and pinch gain | Previous `af1f032` | Elastic `d9f9b71` |
| --- | ---: | ---: |
| 1×, shrink to ⅓ span | −0.0086 → +1.4468 | −0.0346 → −0.0261 |
| 1.2×, spread by 2.5 | +1.8406 → +0.0606 | +1.8533 → +1.8112 |
| 3.2×, spread by 4 | +0.1714 → −12.5131 | +1.1174 → +0.9410 |

## Repeat the checks

From `app/`, choose a single installed development build and unlocked iPhone, or one booted simulator. Leave the app visible while the script runs. Use the returned directory to check a new CSV.

```sh
tool/measure-device.sh "$DEVICE" motion
tool/measure-simulator.sh "$SIM" motion
python3 tool/check-motion.py docs/captures/iphone-motion.csv --plot .cache/zoom.svg
python3 tool/check-motion.py docs/captures/simulator-motion.csv
```

The [simulator replay](captures/simulator-motion.json) submitted all [960 frames](captures/simulator-motion.csv) at 60 Hz. A separate [UIKit touch pass](captures/simulator-limits-touch.json) sent three two-finger pinches, two swipes, a double tap and a return home through the simulator. Its [960 frames](captures/simulator-limits-touch.csv) cover 103 movement events and two limit impacts. Initial finger contact can precede movement. After movement began, the three pinches never stalled or reversed. With fb-idb already on the interpreter path and `IDB_SOCKET` targeting the chosen 402 × 874 point simulator, run `GLOBE_GESTURES=limits tool/measure-simulator.sh "$SIM" gestures tool/drive-touch.py`. For a human trace on iPhone, open **Layers → Camera → Measure my gestures**, exercise the camera, then run `tool/measure-device.sh "$DEVICE" read`. Only numeric camera and rendering measurements are saved.
