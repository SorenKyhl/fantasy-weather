# Comparing two cities

Use **the altitude arc at 13°**, with your city left and the opponent right. Each team’s city name sits under its ring and its points appear beside the roof. The row below the planet keeps the head-to-head result visible throughout the flight. Team rings keep their meaning even when the two scores came from different weather types. [Channel and example](globe-channel.md#two-city-duel)

## What changed after looking

- At 6° Cleveland's half point can blend into the bright horizon. At 24° the visible roofs and foreshortening make the bars harder to judge. At 13° the ground is legible and there's still sky behind the tips.
- Looking from the north feels like moving round the planet when the horizon stays level. The actual station coordinates place the camera south of Seattle–Orlando when Seattle is left. The reversed view is included in the study. Buffalo–Cleveland is seen from the north.
- The chosen arc traces the leader's altitude over the other city, with a faint extension above the shorter cap. In the first study the line visually joined close scores, and the widest ones resembled a handle. The final treatment accounts for both. The weather alternative can obscure the caps and suggest current precipitation explains an earlier week's score.
- At low angles the visible cloud deck can hide a very short bar. In the comparison, keep the light from the clouds and ease the occlusion surface to ground level. A weather ray looking away from the planet ignores intersections behind the eye.

## The chosen altitude guide

The line in [CityBars.metal](../assets/shaders/CityBars.metal) follows the shorter great circle at the leader's true radial height. It draws from the leader after an 80 ms pause and takes 350 ms. The translucent extension appears as the tip approaches the other city's axis. A retarget quickly fades the old guide without retracting it through space.

- With a projected gap of 16 pt or more, use the full hairline. From 16 down to 2 pt, ease its opacity to zero. The 19.4 to 19.2 comparison leaves about 3 pt between roof levels and less than 2% of normal opacity. An exact tie or a gap of at most 2 pt has no line or extension.
- Between 36° and 70° of geographic separation, progressively dim the apex and soften the walls of the extension. At the widest spans the crown receives 10% of the usual intensity. Both shoulders still read against the sky. No part of the guide changes radius. Both effects are continuous when scrubbing elevation.

## Screen fit

[DuelCamera.swift](../ios/Runner/DuelCamera.swift) uses unit Earth radii and logical points. Let A and B be the city normals, M the normalized sum, X the normalized difference B − A, and V = M × X. The camera at M + d(sin ε M − cos ε V) looks at M, with right axis X and up vector cos ε M + sin ε V. Shifting the frustum keeps both feet at equal depth. Rotating the aim away from the bisector would spoil that equality.

For half the angular separation t, write c = cos t and q = sin t. The lens focal length is f = 1.48 × the shorter view dimension. With half the base gap g, the common depth D = f q / g and d = D − (1 − c) sin ε. Both feet must be visible, so d sin ε must exceed 1/c − 1. Allow extra clearance for the ring and elastic elevation travel.

The cap moves toward the lens with increasing radial height. To put it H points above its foot, solve

    h = H D² / [c (f d cos ε + H D sin ε)]

The leader can use 63.4% of the unobscured height. Start with the feet at 21% and 79% of free width. If a full leader on either side would clip, bring the feet inward together, as far as 29.8% and 70.2%, then reduce the shared scale. The fit includes headroom for the roof, works for either winner and preserves the real outward lean. A tiny positive score gets a 6 pt minimum. Zero gets a 3 pt unlit stub. Equal values give level tops. Missing scores stay in the list.

**Catalog check.** A local Swift sweep compiled the app's solver with coordinates exported from [globeCities](../lib/globe/city.dart). All 5,112 ordered pairs × 3 elevations × 5 viewports (320 × 568 to 834 × 1194) retained both feet and cleared the guides. The test used 19.4 against 14.4, top 210 and bottom 190 pt. Maximum height error was 0.00284 pt and maximum baseline or symmetry error was 0.00312 pt. At 402 × 874 and 13°, leader heights ranged from 84.4 to 300.5 pt. Buffalo–Rochester spans 0.794°, Caribou–Honolulu 74.559°. In the latter case a 6° request rises to 8.57°. See `media/globe/duel/catalog.txt`. The [native tests](../ios/RunnerTests/RunnerTests.swift) exercise the near and far pairs, reversed order, a narrow win, zero, asymmetric safe areas and a 36.5 to 0.5 margin.

## City and value labels

Four noninteractive pills share the display frame with the towers. [DuelInk](../ios/Runner/DuelInk.swift) shapes the words once on a worker with Nunito 800 and Inter 800 from the Flutter bundle. A single draw after tone mapping uses the same 26 pt height, 10 pt padding, navy surface, teal score and white opponent as the weekly view. The city name is below the ground ring. The higher score clears the projected altitude guide. The lower score moves to the inside of the shorter cap to avoid the faint extension. For small differences both sit above the arc. The solver reserves headroom for its spherical crown on short screens.

After settle the pills fade up over 220 ms. The outgoing row fades for 120 ms before leaving a stationary frame. An active pinch keeps its velocity. Reduce Motion uses the whole-picture dissolve. The `labels` option defaults to true. Flutter still owns the caption, taps and accessibility descriptions.

The simulator study used real gestures on the full game. A separate geometry sweep supplied all 5,112 ordered pairs with three elevations, six screens, a mix of ten margins, four pinch and roll combinations and two assumed label widths (53 and 149 pt). In 736,128 layouts the tests found no overlaps with the arc, the extension or another pill, with 5 pt minimum clearance to the inset rectangle. The numeric-only captions fit at full size. Very long study labels may compress horizontally when a narrow pair is pinched down. The native tests also use measured text widths and the actual font files.

## Motion

[DuelFlight](../ios/Runner/DuelFlight.swift) carries the current tangent frame along the short great-circle path, yaws about the moving vertical, and eases log distance and frustum offset. A replacement row inherits the displayed position and velocity. The initial withdrawal starts farthest from the pair and finishes within 180 ms. Height changes begin at 39% of flight, with the taller bar last to arrive. The return takes 70% of the corresponding travel time. [DuelSession](../ios/Runner/DuelSession.swift) keeps vertical scrubbing symmetric, maps overtravel through an arctangent and coasts into a critically damped return. A pinch or two-finger twist changes the camera on the first display update. Unbounded log span and accumulated direction feed independent critically damped axes. We take direction modulo π because UIKit can change its touch order. A continuous arctangent compresses only the displayed change, with a shared centre in the free rectangle. Both cities stay equally far from the camera. At rest the lens tends to its original distance and level horizon with a 19 rad/s spring. Only a deliberate contraction to 60% of the starting span commits the exit and gives a light tap. The flight inherits the displayed zoom, roll and velocities. Under Reduce Motion the GPU blends two stationary views over 220 ms. There is no screen readback.

## Study on December 29

[Media location](captures/README.md#media-folder) · `media/duel-study/` has the 108 full phone stills and their matching copies in `guides/`. File names give the pair, requested elevation (low 6°, mid 13°, high 24°), treatment and light. The second versions add one-point lines at y = 210 and 684. The scenes use the sample scores, plus a long Hawaii and a narrow Chicago–Sioux Falls comparison. The study's weather reports are controlled examples. Day and night use 2026-12-27 at 19:15 and 06:15 UTC respectively. All three recordings show only the globe through the same Flutter channel as the game. The row and game transitions belong to the Flutter screens.

| Film | What to watch |
| --- | --- |
| `01-entry-retarget.mp4` | Day, plain. A second switch interrupts the Sioux Falls flight and lands at Seattle–Orlando. |
| `02-altitude-night.mp4` | Night, altitude arc. Includes the opposite direction, Orlando–Seattle, and Honolulu–Bangor. |
| `03-reduce-motion.mp4` | iOS Reduce Motion on. No travel between views. |

### Whole-frame Metal times in ms, median / p95

| Two active reports | Plain | Arc | Weather | Particles with weather |
| --- | ---: | ---: | ---: | ---: |
| Chicago–Sioux Falls, snow | 0.262 / 0.283 | 0.261 / 0.279 | 0.282 / 0.309 | 834 |
| Seattle–Orlando, rain | 0.248 / 0.369 | 0.243 / 0.381 | 0.263 / 0.417 | 704 |
| Chicago–Kansas City, snow and rain | 0.247 / 0.382 | 0.247 / 0.374 | 0.270 / 0.499 | 1,152 |

Each row is one 16 s manual trace on the iPhone 18 Pro simulator, iOS 27.2, with 1.5 s warm-up and validation off. Interleaved 30 cuts between the three treatments in balanced forward and reverse order at one pose, fixed UTC and animation phase. The diagnostic kept the display request at 60 Hz. Both reports used the full near treatment in the weather intervals. Under load, the second falls back to a curtain first. These are **simulator GPU timestamps**. The simulator did not report physical presentation times. Across all three runs every callback submitted (2,879 total). Mean submission rates were 59.996–60.000 Hz and the longest submission interval was 18.783 ms. The CSV and JSON pairs are in `media/globe/duel/` as `snow`, `rain` and `mixed`. Use `city_weather` to group `gpu_us`. A simulator cannot establish the iPhone's GPU budget or haptic feel.

In a second D351 pass, real UIKit swipes changed the Seattle–Orlando elevation without changing its team order. A two-finger pinch from Chicago–Kansas City emitted `cleared` and restored the weekly frame, including a 17th off-screen ID in the stress lineup. See `media/globe/duel/ddown.jpg`, `dup.jpg`, `dpinch.jpg` and `retarget.log`.

After the study the camera gained continuous resistance below the horizon limit, and a second row in mid-transition now preserves the preceding marker visibility and any unfinished dissolve. These changes leave the three settled treatments unchanged.

### Final arc check

In `media/globe/duel/final/` the 18 final stills and matching `guides/` copies cover the six initial pairs and three boundary cases. Seattle–Portland is tied, Miami–Orlando has two zeros and Caribou–Honolulu is the widest pair in the catalog. Compare Chicago–Sioux Falls for a near tie and Honolulu–Bangor for the reduced crown. `arc.mp4` runs through entry, row changes, an interrupted flight and return. Only the final destination of the interruption settles in `arc-events.txt`.

| Pair | Plain | Final arc | Weather |
| --- | ---: | ---: | ---: |
| Chicago–Kansas City | 0.258 / 0.290 | 0.255 / 0.291 | 0.275 / 0.316 |
| Honolulu–Bangor | 0.251 / 0.275 | 0.254 / 0.293 | 0.274 / 0.302 |

Whole-frame simulator GPU ms, median / nearest-rank p95. Each 16 s trace submitted all 960 frames at a 60 Hz request. Maximum submission gaps were 17.678 and 17.861 ms. The arc intervals contain 337 and 318 samples respectively. See `card19` and `card19-hawaii` in `media/globe/duel/`. These measurements cover the globe in isolation. The Flutter sheet and header are outside this timing run.

## Decision on the highlighted segment

The game keeps the plain bars, labels and leader arc. On December 30 Michael chose to leave off the glowing segment. The default `focusPair` call omits `segment`. The optional API stays available for the two studies below.

### What the glass measures

Both interpretations run through the same [optional Flutter argument](globe-channel.md#two-city-duel). The ordinary game still compares city points, with the new labels and elastic lens. A study build uses the actual Week 4 sample, header, caption and insets. The two readings change the meaning of the guide.

| Reading | Bar and guide | Top segment on Buffalo / Cleveland | Top segment on Chicago / Kansas City |
| --- | --- | --- | --- |
| A, share of team | Team totals 106.9 / 104.6 on each row | 36.5 / 0.5 | 19.4 / 14.4 |
| B, last change | City scores 36.5 / 0.5 or 19.4 / 14.4 | 0.0 / 0.0 | +1.4 / +0.4 |

The last complete day on the sample’s Sunday is Saturday, December 26. Neither snow station reported new snow. On Friday Buffalo earned all 36.5 points from 7.3 inches. Cleveland already had its half point. A separate Friday replay labels that date and omits Saturday’s team header. For temperature, the change comes from rescoring the observed mean through Friday and subtracting that result from Saturday’s cumulative score. Chicago’s prior score was 18.0 and Kansas City’s was 14.0. A drop in the anomaly can cost points. A loss keeps its signed number and gets no glowing gain.

The study favored A for showing each city’s contribution. It makes Buffalo’s 34.1% and Cleveland’s 0.48% comparable even when neither earned points yesterday. The tradeoff is significant. The arc always shows the team leader, even on a row that the other city won. B preserves the city comparison and the meaning of the arc. Its highlight answers a different question about the last report and often vanishes in dry weather. The two labels name both numbers in either case.

The split is calculated in screen points, then inverted to a radial height using the same projection as the roof. Cleveland gets its true sliver of glass without a minimum slice. The shader shades the upper facets, the cut and two narrow sky reflections within the existing bar draw. Both ends of the pulse have zero slope. The 2.4 s cycle runs on the renderer’s clock at the normal idle rate. Reduce Motion holds the highlight at its midpoint. No per-frame Flutter calls or new textures.

### Reproduce on a simulator

Use a booted simulator’s UUID as `SIM`. Run from `app/` with the pinned Flutter SDK on PATH. This separate entry point only exercises the two rows above. The normal target never reads the study file.

```sh
flutter build ios --simulator --debug --no-pub --target=tool/duel_study.dart
id=$(awk '/^APP_BUNDLE_ID/ {print $3}' ios/Flutter/Identity.xcconfig)
xcrun simctl install "$SIM" build/ios/iphonesimulator/Runner.app
data=$(xcrun simctl get_app_container "$SIM" "$id" data)
mkdir -p "$data/Library/Caches"
echo 'team reel' > "$data/Library/Caches/duel-study.txt"
SIMCTL_CHILD_GLOBE_UTC=2026-12-27T06:15:00Z SIMCTL_CHILD_GLOBE_DISABLE=network \
  xcrun simctl launch --terminate-running-process "$SIM" "$id"
```

Select `day reel` for B, `friday reel` for the single replay or omit `reel` for manual taps. The harness writes the exact amounts to `$data/tmp/duel-data.txt`. Rebuild with `--target=lib/main.dart` and install that product to return to the app.

### Evidence

Open `#duels` in the local gallery or `media/duel-study/segment/`. Each 16 s movie shows both rows and returns to the weekly view. The stills are named by reading and city pair. `gestures.mp4` is the regular build with UIKit touches. It includes both pinch directions, the elevation drag, caption paging, a pinch exit, a real pan and a tap that selects Buffalo.

On D351, sampling a patch of the left cap at 30 Hz in each movie recovered a 2.40 s period on both A rows and on Chicago in B. The three lossless stills of B’s snow bar 1.2 s apart were identical in that patch. Repeating A and B with the simulator’s Reduce Motion setting enabled gave zero channel change in both patches on both rows. See `checks/pulse.txt` and `checks/reduce-motion.txt`. The layout sweep covered 736,128 cases including roll and elastic zoom, with 5 pt minimum free-rectangle clearance. These are simulator checks.
