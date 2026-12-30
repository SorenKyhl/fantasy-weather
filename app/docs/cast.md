# The 3D cast on the globe

The iOS stage is inside the existing Metal view. Flutter owns placement and sends explicit commands on the existing `earth/<id>` channel. The display link handles skeletal motion, facial shapes, transitions, glimmer, shadow placement and depth. No actor is created in a normal launch until the screen asks for one. No new view intercepts map gestures.

## Flutter

Import `package:fantasy_weather/globe/cast.dart` and use `controller.cast` once the existing `GlobeController` is ready. Prewarming is optional. It queues asset work on a background worker. An early placement starts its clock once the mesh is ready.

```dart
final cast = controller.cast;
await cast.prepare(CastModel.mascot);
await cast.place(
  clip: CastClip.welcome,
  anchor: const CastAnchor.globe(x: .493, y: .295, height: 164),
);
// On a later UI action
await cast.play(CastClip.cheer);
await cast.score();
await cast.clear(slot: 'hero');
```

| Action | Contract |
| --- | --- |
| `prepare(model)` | Queue the signed package for that model. No pose or display update. |
| `place(slot:, model:, anchor:, clip:, fill:)` | Defaults to `hero`, `mascot`, a globe anchor, `wave` and 0. Reusing a slot updates the anchor. Changing model replaces that actor. Up to 16 named slots share a stage. |
| `play(clip, slot:)` | Mascot only. Blend from the current pose over 250 ms. `wave`, `point`, `rain`, `snow`, `heat`, `cheer`, `gauge`, `wait`, `oops`, `dance`, `shuffle`, `welcome` and `landing` are available. |
| `setFill(fraction, slot:)` | Normalized 0 through 1. The native fill parameter reaches the new value in 1.2 s from its current value. Only a model with a meter reads that parameter. |
| `score(slot:)` | A short glint and bloom, independent of the current clip. |
| `clear(slot:)` | Remove one actor. `clear()` removes all actors and releases resident meshes. |

The default slot for play, setFill and score is `hero`. Place it before targeting it. The game should request `landing` only on completion of the draft. The actor performs that jump once during its lifetime. `welcome` already includes the 300 ms wait and 40 pt drop. No Flutter timer or animation controller is needed.

### Weather gauges

Try **League → Settings → Look development controls → Layers → Camera → Preview a gauge**. Pick a reading and watch it rise. A brief reflection crosses the face when it settles. Pan through the model to move the planet. **Hide model** or **Back to the game** clears the preview. These controls use a private slot on the existing stage.

Place a meter at a known value with `place(fill:)` or send its next reading with `setFill`. Use your own full-scale value and display the units in Flutter. The response takes 1.2 seconds from the current reading, including if interrupted. With Reduce Motion the reading changes immediately. A separate `score` command triggers the reflection.

```dart
final cast = controller.cast;
await cast.prepare(CastModel.rainGauge);
await cast.place(
  slot: 'rain',
  model: CastModel.rainGauge,
  anchor: const CastAnchor.card(x: .5, y: .43, height: 152),
);
await cast.setFill((inches / 5).clamp(0.0, 1.0), slot: 'rain');
await cast.score(slot: 'rain'); // On a scoring event.
await cast.clear(slot: 'rain'); // When leaving the screen.
```

The picker uses the Dec 21–27 sample, independent of live game state. The ruler capacities below are for this review. Only the picker resolves the saved thunder report automatically. A normal `place` or `setFill` always uses the supplied fraction.

| CastModel | Source in the picker | What changes with the level |
|---|---|---|
| `snowGauge` | Buffalo snow, 7.3 in of 10 | A strip of frost and a small clump rise beside the ticks. |
| `rainGauge` | New Orleans rain, 2.67 in of 5 | Blue liquid, bubbles, meniscus and splash inside a clear tube. |
| `heatGauge` | Chicago above normal by 9.7°F of 12 | Red stem beside a turning sun. |
| `coldGauge` | Phoenix below normal by 3.5°F of 12 | Blue stem inside the frost. |
| `lightning` | KMSY thunder, Dec 23 at 05:33 UTC | The bolt gains intensity. The drops move separately. |

Metal renders the gauges with the same light and depth as the cloud. The flat fallback is the static reference art. Keep the numerical value available in the screen for accessibility and when a fallback is displayed.

The local gallery at `/#gauges` includes the reference pairs, four views, six-second turntables and four-second full-range studies. Those studies sweep through every value. The simulator captures in `media/cast/gauges/simulator2/` use the reference-camera values. The actual menu and touch run is in `media/cast/gauges/picker/`. Two Reduce Motion frames 980 ms apart matched pixel for pixel in the meter region. A simulated missing asset produced the same cold gauge as forcing the still. No device timing claim is made for this group.

### Avatar busts

Open **Layers → Camera → Preview an avatar** in the look controls. Tap any portrait to put the corresponding bust on the planet with a score glint. **Hide model** or **Back to the game** removes it.

Use `CastModel.bearAvatar`, `boltAvatar`, `cactusAvatar`, `dropAvatar`, `penguinAvatar`, `snowmanAvatar`, `sunAvatar` or `yetiAvatar`. The base of the shoulders is the anchor. A placement starts its own four-second idle cycle. No `play`, timer or per-frame position updates are needed. For instance, after a player selects a portrait and the layout is known, use the following commands at the corresponding events.

```dart
await controller.cast.prepare(CastModel.penguinAvatar);
await controller.cast.place(
  slot: 'captain',
  model: CastModel.penguinAvatar,
  anchor: const CastAnchor.globe(x: .5, y: .43, height: 126),
);
await controller.cast.score(slot: 'captain'); // When this player scores.
await controller.cast.clear(slot: 'captain'); // On leaving the screen.
```

The local gallery at `/#avatars` has each original beside the rendered model, the finished four views, a six-second turn and a four-second score study. The local archive uses `media/cast/<model>/` and `media/cast/turnaround/`. The simulator images are in `media/cast/avatars/simulator/`. Both the Reduce Motion pair and forced still versus failed load matched pixel for pixel. The regular game test in `media/cast/avatars/picker/` shows a UIKit pan through the yeti, a tap on Buffalo and the return to the game. At the closer angle the front bar passes in front of the bust.

### City medallions

Use **League → Settings → Look development controls → Layers → Camera → Preview a city**. Pick a miniature skyline. The preview plays the score glint once, then continues its local movement. The **Hide model** action and **Back to the game** remove it. Dragging on the miniature pans the globe underneath. The city selection gesture still reaches the bars.

| CastModel | Scene and idle movement |
|---|---|
| `buffaloIsland` | Snow falls on City Hall and the bison nods. |
| `chicagoIsland` | The train moves past the skyline and the observation wheel turns. |
| `denverIsland` | Clouds drift beside the peaks above the Capitol and bridge. |
| `miamiIsland` | A palm bends under a shower above the hotels and reef. |
| `nolaIsland` | The streetcar travels along the diagonal tracks in the rain. |
| `phoenixIsland` | The sun moves behind a mesa, adobe houses and a cactus. |
| `sanantonioIsland` | A boat moves on the River Walk in front of the mission. |
| `seattleIsland` | The ferry, wheel, rain and cloud move independently. |

These scenes use the weather in the supplied illustrations. They are decorative and independent of live conditions, scores and lineups. Each model sits on a circular base. Allow about 1.3 times the nominal height for its width, especially for Denver. The model includes its own camera elevation. Launching the game does not automatically add a medallion to a city.

```dart
await controller.cast.prepare(CastModel.seattleIsland);
await controller.cast.place(
  slot: 'reward',
  model: CastModel.seattleIsland,
  anchor: const CastAnchor.card(x: .5, y: .48, height: 168),
);
await controller.cast.score(slot: 'reward'); // When the score arrives.
await controller.cast.clear(slot: 'reward'); // On dismissal.
```

The gallery at `/#islands` has the source pairs, turntables, score films and a contact sheet of all eight on the globe. The local archive is `media/cast/islands/` for the simulator and `media/cast/<model>/` for the studio. Under `picker/`, a UIKit drag starting on Seattle moved the globe, a real tap selected Buffalo and the column passed in front of the model. Returning to the game cleared the preview. Under `simulator/`, the two Reduce Motion captures of Seattle 980 ms apart matched exactly across the frame. A forced failure to load Denver and the flat rendering path produced identical frames too.

### Anchors

Heights are nominal standing heights in logical points, measured from the feet to the head. Arms, props, confetti and jumps can extend past the nominal bounds. Positions use the native globe viewport as their frame of reference.

- `CastAnchor.globe(x:, y:, height:)` projects the feet onto the planet along the specified screen ray. Supply x and y as fractions between 0 and 1. The model follows that slot as the globe rotates beneath it. A ray outside the limb positions it in space.
- `CastAnchor.location(latitude:, longitude:, height:)` is a geographic pin in degrees. An actor on the far hemisphere is culled. The pin tracks camera motion without updates from Flutter.
- `CastAnchor.card(x:, y:, height:)` uses the same screen fractions in a foreground plane with a soft foot shadow. It still belongs to the Metal view. Reserve transparent space for it when laying out Flutter glass, sheets or cards. An opaque Flutter layer drawn above this view covers the actor. Send a new placement when the layout changes.

The plane and model keys are closed sets. The channel method `cast` takes an action string and the named arguments. `place` uses `plane`, `x`, `y`, `height`, `model`, `clip`, `fill` and `slot`. For `location`, x is latitude and y is longitude. The fill action is `fill` with a numeric `value`. Invalid commands return a `cast` error without changing the scene.

### Rendering and recovery

Normal draws share the planet's sun, analytic sphere depth, night texture, lightning signal, HDR target and bloom. The studio lights point at the actor. The glow follows its moving highlights. A depth-tested shadow darkens the sphere under the feet. The bars can pass in front. [Pipeline and size](cast-pipeline.md) and [route comparison](cast-route.md) describe the assets and choice of renderer.

A missing or malformed resource, a memory warning or serious/critical thermal pressure switches to the local transparent WebP. The fallback is noninteractive. Normal thermal recovery reuses a loaded model. After a memory warning call `prepare` for each model to reload. The still stays in place until that model is ready, and the animation clock continues through recovery. Clearing the cast also invalidates pending loads, so a late result cannot restore an old screen. Reduce Motion holds one representative pose and suppresses the entrance, dance, confetti and glint. Clear actors before leaving the screen.

## Replay on the phone

In the normal game open **League → Settings → Look development controls → Layers → Camera → Play mascot reel**. Layers is the stack icon at the upper right. The menu closes and the cloud appears by the upper limb. The reel repeats every 16.5 seconds. Both dances lead into a single landing per pass. With Reduce Motion enabled, **Show mascot** displays the still pose.

Use the same menu to stop playback, or tap **Back to the game**. The reel uses its own actor, leaving the controller's named slots, current camera and weather settings intact. Pan and tap city bars during the preview. The internal replay resets the landing gate between passes. Normal placements still play their landing once.

The iPhone timing build `0278c8e` runs the test sequence via launch arguments. The menu came after those traces. The recording in `media/cast/mascot/look-preview1/preview.mp4` shows the simulator crossing into the next pass in the menu version. The stills alongside it show the UIKit pan, Buffalo tap and return to the game.

## Reproduce the short reel

The capture harness is opt-in. Set `GLOBE_CAST_DEMO=on` with `GLOBE_MODE=capture` to play the sequence or add `GLOBE_CAST_CLIP=wave` to hold one clip. Set `GLOBE_CAST_TIME=0` for a fixed pose. Use `GLOBE_CAST_REDUCED=1` for a motion-free rehearsal, or `GLOBE_CAST_DEMO=fault` to exercise the missing-model fallback. `GLOBE_CAST_AT=0.5,0.32,150` changes the anchor. With `simctl` prefix these names with `SIMCTL_CHILD_`.

From `app/`, use an installed build and a fresh directory for each run. Device measurements require the shared phone lock. These commands neither sign nor install a build.

```sh
tool/cast/record.sh "$SIMULATOR_UDID" "$MEDIA/reel"
tool/cast/measure.sh simulator "$SIMULATOR_UDID" "$MEDIA/simulator"
tool/cast/measure.sh device "$DEVICE_ID" "$MEDIA/phone"
```

The default 16-second test visits every clip and both dances. Append a model name such as `yetiAvatar` to the measurement command to run a pair with a single idle object. The analysis checks the actual actor identifier and rendered triangle count. It fixes UTC, weather, camera and bars, and requests the same cadence in the off control. `timing.py` checks the model count, triangle budget, slot fallback and cue order in the frame CSV. It uses real presentation timestamps on hardware and draw starts on the simulator. The separate five-minute quality route is outside this study.

## Gauge and avatar cost on the simulator

The iPhone 18 Pro simulator D351 ran the paired 16 s route at nominal thermal state and a requested 60 Hz. This is a debug simulator measurement of draw starts and GPU command buffer timing. It cannot establish iPhone presentation cadence or sustained thermal performance. The targets cover the only transparent gauge and the highest triangle count among the busts. Raw traces are under `media/cast/<model>/sim-bust/`.

| Model | State | Triangles | Draws | fps | Interval p50 / p95 / max (ms) | GPU p50 / p95 / max (ms) |
|---|---|---:|---:|---:|---|---|
| yetiAvatar | Off | 0 | 956 | 59.75 | 16.666 / 18.189 / 85.350 | 0.260 / 0.361 / 0.526 |
| yetiAvatar | On | 28,478 | 960 | 60.00 | 16.666 / 18.158 / 18.823 | 0.257 / 0.368 / 1.472 |
| rainGauge | Off | 0 | 960 | 60.00 | 16.666 / 18.162 / 18.670 | 0.253 / 0.368 / 0.469 |
| rainGauge | On | 18,784 | 960 | 60.00 | 16.666 / 18.214 / 18.651 | 0.305 / 0.415 / 1.162 |

The 85.350 ms outlier occurred with the stage empty. All four runs had zero reported skipped submissions, zero GPU overruns and no fallbacks. The GPU p95 changes were +0.007 ms for the yeti and +0.047 ms for the rain gauge. These are single pairs. The traces do not isolate the cause of callback jitter.

## City cost on the simulator

On December 29, 2026 the same iPhone 18 Pro simulator D351 ran a 16 s off/on pair for Miami, which has the most triangles, and Seattle, which has the largest package and independent rain, cloud, ferry and wheel motion. All four traces were nominal and requested 60 Hz under Automatic quality. This is draw timing on the simulator. It cannot verify 120 Hz on hardware.

| Model | State | Triangles | Draws | fps | Interval p50 / p95 / max (ms) | GPU p50 / p95 / max (ms) |
|---|---|---:|---:|---:|---|---|
| miamiIsland | Off | 0 | 960 | 60.00 | 16.667 / 17.376 / 17.673 | 0.239 / 0.320 / 0.435 |
| miamiIsland | On | 28,994 | 959 | 60.00 | 16.667 / 17.299 / 17.663 | 0.240 / 0.316 / 1.521 |
| seattleIsland | Off | 0 | 960 | 60.00 | 16.666 / 17.244 / 17.657 | 0.237 / 0.324 / 0.479 |
| seattleIsland | On | 28,006 | 959 | 60.00 | 16.666 / 17.941 / 18.637 | 0.235 / 0.317 / 0.389 |

Each active frame reported the correct model and full triangle count. There were no skipped submissions, GPU overruns or fallbacks. The Seattle interval p95 rose by 0.697 ms. The small differences in GPU p95 are within run-to-run variation. The data cover a warm renderer with one island at a time. The local traces are under `media/cast/<model>/sim-islands/`. The earlier physical-device pair below measured the mascot only.

## Production mascot on the simulator

On December 29, 2026 the iPhone 18 Pro simulator D351 requested 60 Hz at 1206 × 2622. All three pairs kept the 13 cue labels in order. No callback switched to a fallback, skipped submission or exceeded the requested GPU budget. The initial and repeat traces used 27,734 triangles. The final pair on `586921f` used 29,858, including the new snow and rain details. Each figure uses a single indexed draw, with inactive attachments clipped in the vertex stage.

| Trial | Model | Thermal | Frames | Draw Hz | Median / p95 / max interval, ms | Median / p95 GPU, ms |
| --- | --- | --- | ---: | ---: | --- | --- |
| Initial | Off | nominal | 960 | 60.00 | 16.667 / 18.223 / 18.640 | 0.422 / 0.550 |
| Initial | On | nominal | 957 | 59.75 | 16.664 / 18.264 / 78.583 | 0.305 / 0.548 |
| Repeat | Off | nominal | 960 | 60.00 | 16.666 / 18.240 / 18.683 | 0.220 / 0.319 |
| Repeat | On | nominal | 960 | 60.01 | 16.663 / 18.245 / 18.639 | 0.418 / 0.551 |
| Final | Off | nominal | 959 | 59.99 | 16.663 / 18.244 / 18.648 | 0.292 / 0.530 |
| Final | On | nominal | 960 | 60.00 | 16.658 / 18.214 / 18.653 | 0.432 / 0.554 |

In the final pair, CPU time to commit at p95 was 1.074 ms off and 1.716 ms on, both nominal. Dance and shuffle accounted for 105 and 108 frames respectively, with GPU p95 of 0.550 ms and 0.542 ms at nominal. The highest GPU time was 2.615 ms in snow. The control window had one fewer display callback. Neither side had a draw interval longer than 1.5 requested frames.

At 12.97 s in the first dance trace the simulator delayed the next display callback by 78.584 ms. The preceding frame took 0.707 ms to commit and 0.210 ms in the GPU proxy. The next frame took 0.680 and 0.273 ms respectively. The trace establishes where the delay occurred. It cannot identify the host cause. The repeat and final pairs had no comparable gap. Zero presentation timestamps were available on the simulator.

The [local review gallery](../tool/preview.html) serves the reel, turntable, dance studies and all nine reference pairs at `/#cast` with the external archive present. Run `npm start` from `app/` as described in the [project guide](../README.md).

The underlying CSVs and JSON are in the project's local `media/cast/mascot/` folder under `trial-a/`, `sim-timing/` and `fit-sim-586921f/`. `reel/simulator.mp4` shows the GPU-rendered clips on the planet in sequence. `touch/` records a UIKit drag starting on the mascot and a real bar tap which opened Buffalo. The selection column passes in front of the model. The final touch sequence is `castV2.png`, `castV2Pan.png` and `castV2Tap.png`.

In `checks/`, the two Reduce Motion dance captures at 0.4 and 1.1 seconds agree pixel-for-pixel across the upper 795 rows. The forced missing-model and forced flat-path captures also agree there. The flat-path test does not heat the phone. Other stills cover the day and night studio lighting, snow interaction and a foreground rain pose.


## iPhone 15 Pro

Development release `0278c8e` ran on December 29, 2026. Both 16-second trials requested 120 Hz throughout under Automatic quality. The drawable stayed at 1179 × 2556 with full-width sky and ground. All 3,839 submitted frames presented. Neither trace dropped a submission, went over the requested GPU budget or had an interval longer than 1.5 requested frames. The difference in counts comes from the boundaries of the timing windows.

| Mascot | Thermal | Presented | Hz | Interval ms p50 / p95 / max | GPU ms p50 / p95 / max | CPU to commit ms p50 / p95 |
| --- | --- | ---: | ---: | --- | --- | --- |
| Off | nominal | 1,920 | 119.98 | 8.335 / 8.336 / 8.336 | 6.436 / 6.862 / 7.097 | 0.566 / 0.689 |
| On | nominal | 1,919 | 119.98 | 8.335 / 8.336 / 8.339 | 6.357 / 6.822 / 7.298 | 0.677 / 0.831 |

All 13 cues ran in sequence. Each presented on-frame recorded one 29,858-triangle actor and zero flat layers. The two dances produced 210 and 216 frames. Their GPU p95 times at nominal were 6.782 ms for dance and 6.810 ms for shuffle. Cheer had the highest GPU time at 7.298 ms, also nominal. The CPU p95 rose by 0.142 ms. The small decrease in GPU p95 is within run-to-run variation. This pair measures a warm renderer over the short orbit sequence with bundled weather. It does not measure loading latency or sustained thermal behavior.

The raw evidence is under `media/cast/mascot/phone-0278c8e/` in the local archive. It contains `off/` and `on/`, each with `frames.csv` and `metrics.json`. Run `python3 tool/cast/timing.py <folder>` on the parent to regenerate `summary.json` with the full cue breakdown.
