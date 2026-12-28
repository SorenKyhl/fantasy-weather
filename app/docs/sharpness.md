# A metro area across the screen

## What ran out first

The old settled limit was **6.35×**. On the 1,179-pixel-wide iPhone 15 Pro, a pixel at the centre of the picture covered **1,336 m across and 2,233 m toward the horizon**. Camera-to-target distance was 2,331 km and altitude above the sphere was 1,616 km. Pinch overtravel could briefly approach 9.71×, then returned to 6.35×.

| Finest old input | Samples | Distance per texel |
| --- | ---: | ---: |
| Terrain normals and water mask | 4,096 around the world | 9.77 km |
| Global infrared clouds | 4,096 around the world | 9.77 km |
| Blue Marble albedo and Black Marble lights in the six active pages | 12 × 1,024 around the world | 3.26 km |
| Regional GOES clouds | 4,096 over 78° | 2.12 km |

These are north–south or equatorial distances for an equirectangular map. Multiply east–west spacing by the cosine of latitude. **Normals and the global clouds ran out first.** The bundled day and night pages already covered several screen pixels per texel in the centre. Enlarging those images alone would show the interpolation.

## New lens

| Settled zoom | Tilt | Eye to target | Height | Width at centre | Centre pixel across / up |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 6.35× | 53.27° | 2,331 km | 1,616 km | 1,639 km | 1,336 / 2,233 m |
| 100× | 62.00° | 148.0 km | 70.8 km | 100.3 km | 84.8 / 180.7 m |

Turn off Horizon tilt to see 84.8 m in both axes at 100×. The ground footprint is a projection limit, independent of the resolution, vintage and coverage of the available imagery.

For radius R = 6,371 km and magnification z, the centre ray has length d = R(√(1 + (1.48 / 0.467)²) − 1) / z. With the angle t given by `Projection.tiltDegrees`, the height is √(R² + d² + 2Rd cos t) − R. Divide d by the focal length in pixels (1.48 × 1,179) for the centre pitch. Divide once more by cos t for the foreshortened axis. Screen widths use the arc between two ray–sphere hits, including curvature. The native footprint test checks the new width, altitude and tap projection.

Double-tap steps in by 2.35× to reach a metro view in six taps, then returns to orbit. Pinch uses the same log-space resistance, release velocity, critical return and single limit haptic. The motion route now flies to 48× before spreading two fingers through 100×, so its final pinch fits on a phone. At this height the lens enters the atmosphere. Scattering begins at the eye for rays inside the shell and includes sky above the local horizontal. Near clipping and column scaling allow City bars at the new limit.

## Motion verification

On the iPhone 18 Pro simulator the 18 s camera route produced 1,080 samples. At the near limit the camera was still moving at +19.4772×/s immediately before and after lift. It reached 137.315× and settled to 100.00003×. The checker compares the instantaneous position and velocity on both sides of every handoff. It separately integrates velocities between frames and checks the closed-form decay during flight pickup, whose time constant is shorter than one simulator frame. The largest relative error was 0.0402%.

A second run sent five pinches through UIKit. The last sampled zooms before release were 0.614×, 2.408×, 9.391×, 36.626× and 128.307×. All 341 moving intervals continued in the finger direction and there were exactly two limit feedback requests. Start with `tool/measure-simulator.sh UDID motion` or use `GLOBE_GESTURES=limits` with the UIKit driver and `tool/check-motion.py --uikit-limits`. The trace pairs are under `media/globe/sharpness/sim-camera` and `sim-limits` in the [media folder](captures/README.md#media-folder).
