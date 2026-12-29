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

## What the renderer loads

At 3.5× a view-dependent [NASA GIBS and EOX](data-sources.md#zoomed-satellite-imagery) quadtree starts filling. Each frame already has the bundled map and up to six local detail pages. The worker projects a 17 × 33 grid of rays. For visible ground at latitude φ and camera-space depth D, it compares 2πR cos φ / (256 × 2ᶻ) with D / focal. This shifts resolution toward the near field when tilted. The planner requests parents and children by the screen area around the focus, wraps longitude and falls back to the bundle near the Mercator poles.

- Up to 148 pages are wanted across color, terrain and night light. A 176-slice private RGBA8 array with mipmaps leaves room for overlap. Tight packing would be 58.7 MiB. That is a format calculation, separate from hardware measurements. The renderer releases this atlas at memory pressure and seven seconds after zooming back out.
- A coordinate-tagged page table rejects unrelated pages that alias a slot. Each source uses the finest resident page before falling back through its ancestors. New pages fade in over 480 ms and retire over 250 ms. Boundary weights follow adjacent pages. Hardware gradients derive from world coordinates, even across tile and longitude seams.
- Two background decoders build color, relief and light textures. ImageIO, cache reads, mip generation and upload waits stay off the display loop. At most two completed mip chains join each draw in command-queue order. Static imagery persists across launches in a separate 80 MiB cache.
- ASTER slopes follow the real-time sun. VIIRS supplies the night emission envelope. At closer scales the shader uses the Sentinel land pattern to break up large light patches and avoids lighting the water. Individual lamps are illustrative. With no detailed land or light tile, the bundled VIIRS network stays visible. Satellite cloud and shadow opacity taper at metro scale to expose the ground, while the measured circulation and weather remain visible.

**Limits.** Tilt foreshortens the horizon. The quadtree prioritizes the centre and near field, and outlying areas may be coarser during a fast pan. Cached imagery survives an outage. A first offline visit cannot resolve detail beyond the bundle. Open water uses bathymetry so the glint follows the current sun. The historical mosaic has occasional cloud contamination, including in the mountains near Tokyo. Weather remains separate from historical ground imagery.

## Two places, three zooms

Both columns use the same camera and the same renderer, including the extended lens. Only the satellite switch changes. The old build could not reach 30× or 100×. These are matched centre crops from the 1,206 × 2,622 simulator frames. The complete originals live under `media/globe/sharpness/{sf,ny}-{6.35,30,100}-{a,b}.jpg`. Run `bash tool/capture-zoom.sh "$SIM"` from `app/` with the build installed to repeat the captures. The comparisons freeze the bundled weather and animation time at 1 s.

| San Francisco by day | New York by night |
| --- | --- |
| ![Bay Area at increasing magnification](captures/zoom-sf.jpg) | ![New York light envelope and resolved shoreline](captures/zoom-ny.jpg) |
| 37.77° N, 122.42° W, 21 Jun 2026 at 17:00 UTC | 40.735° N, 73.98° W, 27 Dec 2026 at 03:15 UTC |

EOxCloudless [https://cloudless.eox.at](https://cloudless.eox.at) by [EOX IT Services GmbH](https://eox.at) (Contains modified Copernicus Sentinel data 2016 & 2017). Color and lighting adapted under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

In San Francisco the Golden Gate, peninsula and nearby ridges separate at 30×. The centre at 100× resolves Golden Gate Park and the airport. In New York the Hudson, East River, piers and two airports interrupt the light field. At 6.35× the difference is subtler and preserves the orbital view. The final streamed frames used 122–148 pages, all available. A second 100× San Francisco capture with `SIMCTL_CHILD_GLOBE_TILE_MODE=cache` read all 148 pages from disk and produced a byte-identical PNG.

## Frame and texture measurement

### iPhone 15 Pro at 100×

Development-signed Release `92c1392`, 29 December 2026, iOS 27.2.1, while charging. Low Power Mode was off. Both 22 s routes ran at **serious** thermal state throughout, with a 60 Hz request. The centre of the first daylight view was 37.77° N, 122.42° W. The night view began at 40.735° N, 73.98° W. Every draw presented. All 787 intervals next to a tile upload stayed within one 60 Hz period at clock precision.

| City | Thermal state · request | Presented | fps | Display median / p95 / max, ms | GPU median / p95 / max, ms | Intervals next to upload · max |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| [San Francisco day](captures/iphone-city/92c1392/sf.csv.gz) | serious · 60 Hz | 1,320 | 59.988 | 16.670 / 16.671 / 16.671 | 12.416 / 13.872 / 15.740 | 337 · 16.671 ms |
| [New York night](captures/iphone-city/92c1392/ny.csv.gz) | serious · 60 Hz | 1,319 | 59.988 | 16.670 / 16.671 / 16.671 | 12.698 / 13.872 / 15.978 | 450 · 16.671 ms |

| City | Thermal state | Online / cached / unavailable pages | Peak pages | Texture sum peak | All Metal allocations peak |
| --- | --- | ---: | ---: | ---: | ---: |
| [San Francisco](captures/iphone-city/92c1392/sf.json.gz) | serious | 2 / 509 / 0 | 169 | 244.66 MiB | 437.53 MiB |
| [New York](captures/iphone-city/92c1392/ny.json.gz) | serious | 200 / 155 / 0 | 157 | 243.97 MiB | 436.69 MiB |

The frame intervals above come from differences of rounded microsecond presentation timestamps. Each draw uploaded at most two pages. The San Francisco route relied almost entirely on cached data. The New York run included considerably more network traffic. These warm runs do not test a 120 Hz request. To verify locally, run `python3 tool/check-metro.py docs/captures/iphone-city/92c1392/sf.csv.gz` and repeat with `ny.csv.gz`.

### Method and simulator

Use `tool/measure-simulator.sh "$SIM" metro` or `tool/measure-device.sh "$DEVICE" metro`, then run `python3 tool/check-metro.py PATH/frames.csv`. This 22 s route holds 100× throughout. It starts with one second of the local surface, opens the atlas during the timed window, then pans 1.4 widths away and back. The checker uses actual drawable presentation times on hardware and draw timestamps on the simulator. An interval is adjacent to an upload if either adjacent frame bound a new page. A gap is more than 1.5 requested periods. Missed submissions remain in the trace.

Per-frame allocation columns sum `MTLTexture.allocatedSize` for base Earth and scattering data, resident local tiles, weather, the network atlas and stub, decoded pages ready to copy, and HDR/bloom targets. These columns exclude system drawables, memoryless depth, general buffers and loader or GPU work still in flight. The independent device column is `MTLDevice.currentAllocatedSize` including nontexture allocations. The largest individual categories can occur on different frames.

After integrating the game shell at `856357a`, the unshifted 1× orbit and 100× San Francisco captures matched the pre-integration RGB values everywhere except the iOS home indicator. At 100× all 148 pages came from the cache. A second metro run (`media/globe/sharpness/guard-metro.{json,csv.gz}`) recorded 1,320 draws at 60.000 Hz. The median was 16.667 ms and p99 was 17.241 ms. None of 354 intervals adjacent to an upload exceeded 17.971 ms. The loader filled 507 pages with no failures.

**Simulator, Metal validation on.** 1,320 draws and submissions. Mean 60.000 Hz, median 16.667 ms, p99 17.082 ms. The longest of 328 intervals adjacent to an upload was 18.092 ms. None exceeded 1.5 requested periods. The renderer integrated 62 pages from the services and 323 from disk including revisits. There were no unavailable pages. This simulator returns zero for the allocation counters, so the checker reports no memory result. Raw pair under `media/globe/sharpness/sim-metro`. The earlier WELD run is under `media/globe/sharpness/weld`.
