# How close is the Flutter version?

The side-by-side test uses the same art, geometry and timeline on both sides. The largest **mean** channel error across 27 held pairs was **0.629 on a scale of 255**. The GPU filters and individual sparks still differ. The frame test below covers a 60 Hz simulator. Sustained 120 Hz on a ProMotion phone remains unverified.

![The leading band and the edge at 615 ms, WebGL on the left and Flutter on the right](comparison.jpg)

## Matched captures

`site-original.mp4` records the [live playground](https://libraries.dev/waves) on a phone-sized viewport. Its example is a transfer. For a controlled comparison I used the [public 0.1.0 package](https://www.npmjs.com/package/distortion-waves/v/0.1.0) unchanged in Chromium with WebGL2, and the [comparison screen](../example/lib/comparison.dart) on an iPhone 17 simulator with Impeller. Both display the same scorecard. The web capture callback supplies the two flat, decoded images from Input A and Input B. Flutter captures the actual widgets. Both flat inputs include the button, so it bends here. The interactive demo puts the button in the live overlay.

- Use a 336 × 400 pt opaque dark view, 32 pt corners, 3× resolution, automatic scale (about 0.634), default style per direction, centred focus, motion enabled and no pressure. Hold the content still. Each output is 1008 × 1200 physical pixels.
- The source rectangles in local `x, y, width, height` are `20, 328, 296, 52` for Vertical, `136, 66, 64, 64` for Center and `12, 138, 44, 124` for Horizontal. Center uses green. Both sweeps use the default spectrum.
- The real-time clips are independent browser and Simulator screen recordings. A single start offset per pair aligns the launches using the closest match through the first part of travel. The comparison encodes at 60 fps, repeating captured frames where needed. The vertical replay is labelled half speed. It is easier to judge small differences in the held frames.
- For each stop set `scrub` on both implementations, let the frame settle and compare lossless PNGs before any resizing, titles or video encoding. For each RGB channel take the absolute difference of the two eight-bit values. The table averages all three channels over the entire frame, including unchanged areas. It cannot measure the worst local spark or an interaction delay.

| Progress | Vertical | Center | Horizontal |
| ---: | ---: | ---: | ---: |
| 0% | 0.002 | 0.002 | 0.002 |
| 10% | 0.136 | 0.297 | 0.103 |
| 17% | 0.590 | 0.288 | 0.473 |
| 20% | 0.629 | 0.266 | 0.602 |
| 28% | 0.488 | 0.148 | 0.503 |
| 40% | 0.243 | 0.074 | 0.246 |
| 55% | 0.063 | 0.009 | 0.063 |
| 75% | 0.003 | 0.003 | 0.004 |
| 100% | 0.002 | 0.002 | 0.002 |

In every pair p95 was at most 2, p99 at most 4. At most 0.223% of channels differed by more than 10. The largest differences cluster around moving type, blur boundaries and small dots. These are dark default cases. The newer light palettes, native pressure and dither have no equivalent in this npm comparison.

Project media lives under `~/orchestrate/fantasy-weather/media/waves/`. Watch `three-directions.mp4` for all three launches and `side-by-side.mp4` for the vertical replay. `original.mp4` and `flutter.mp4` are individual vertical takes. `stills/` contains the PNGs and `difference.json`, with `center/` and `horizontal/` beneath it. `example.mp4` demonstrates a real off-centre tap, reversal and tuning. The six preset clips and the eight [placement studies](where.md) are in `presets/` and `placements/`.

## Frame timings

Run from `labs/waves/example` after `flutter pub get`. Select the intended simulator by its full ID.

```sh
FLUTTER="$HOME/fvm/versions/3.50.4/bin/flutter"
"$FLUTTER" run --debug -d "$SIMULATOR_ID" -t lib/benchmark.dart --dart-define=WAVES_BENCH_REPEATS=3
```

The [benchmark](../example/lib/benchmark.dart) runs automatically. It subscribes to `FrameTiming`, waits for batched reports and writes one `WAVES_BENCH` JSON record per run followed by `WAVES_BENCH_DONE`. See `benchmark.jsonl` in the project media. The first run includes resource setup with prewarming off. Each subsequent run calls `prepare()` and waits before starting. Motion is forced on for repeatability. Each direction runs on the card and then at screen size. The [Monday study](../example/lib/study.dart) fades at the top and bottom of a 402 × 212 pt strip behind a static title. This measures the effect in isolation. The rest of the game and globe are absent.

The simulator was an existing iPhone 17 running iOS 27.2, 402 × 874 pt at 3× on an Apple M3 Ultra host, Flutter 3.50.4, Dart 3.14.4, debug mode, Impeller. It reported 60 Hz. Durations below are milliseconds. UI is the engine’s build duration, including layout and paint. Raster is the raster thread’s duration. The two stages are pipelined. The last column is the maximum of the slower stage for each frame. None of these is a measurement of when the display finished presenting the frame.

For the prepared rows each p95 is the highest of three per-run p95s, rounded to the nearest microsecond, with the frame counts added across those three runs. The cold row represents one run with `prewarm: false` in a new process. The Metal shader had been used on this simulator before.

| Surface | Direction | Frames | UI p95 | Raster p95 | Max stage |
| --- | --- | ---: | ---: | ---: | ---: |
| Card, cold | Vertical | 219 | 1.024 | 0.679 | 16.464 |
| Card | Vertical | 657 | 1.019 | 1.230 | 1.567 |
| Card | Center | 756 | 1.166 | 1.378 | 2.167 |
| Card | Horizontal | 657 | 0.959 | 1.345 | 2.173 |
| Screen | Vertical | 657 | 0.974 | 1.351 | 2.064 |
| Screen | Center | 756 | 0.864 | 1.237 | 1.741 |
| Screen | Horizontal | 657 | 0.758 | 1.100 | 1.933 |
| Monday | Horizontal light only | 129 | 1.106 | 1.308 | 1.601 |

**4,269 prepared frames** stayed within 8.33 ms per stage. The first unprepared UI frame exceeded that target. No interval between vsync starts exceeded 1.5 refresh periods (25 ms) in these 22 samples. Preparation waited 8.766–31.922 ms per run, including a wait for the next paint. It is outside the playback numbers. Earlier exploratory debug sessions did show long intervals of up to 97.89 ms, so the final run is not a guarantee.

### First use matters

An earlier Monday prototype used a separate `ShaderMask` and showed a 14.376 ms raster frame on its first pass. Five isolated repeats did not reproduce that spike. Moving the vertical fade into the wave shader avoids that extra offscreen layer. Repeating the eight comparisons against the masked studies changed no single channel by more than four levels.

The first **unprepared** run of a new shader build also exposed Metal compilation during playback. The longest vsync interval reached 500 ms and only 10 frames were reported on that short launch (`benchmark-initial-compile.jsonl`). Relaunching that same binary showed 43 frames. Driver caches can hide this cost.

The final version prepares a 4 × 4 offscreen render once with the actual shader and bindings. To check this, a fresh shader build used `--dart-define=WAVES_BENCH_STUDY_ONLY=true --dart-define=WAVES_BENCH_PREPARE_FIRST=true --dart-define=WAVES_BENCH_REPEATS=5`. The two Metal compilation messages preceded the first play. All six launches recorded 43 frames apiece, with no long intervals. The first prepared play peaked at 6.152 ms UI and 2.183 ms raster. See `benchmark-monday.jsonl`. The two builds used equivalent fade calculations with division in the first and a precomputed reciprocal in the second. This check does not establish a fixed compilation cost.

Give the GPU time to prepare before the moment of use. For the Monday proposal, render the result immediately and skip the decorative pass if it is still loading.

## What each tick costs

`test/widget_test.dart` advances a complete 3.62 s timeline at 120 ticks per second after a 20 ms lead-in. It checks progress on each step, exactly two source captures and no further child layouts. This tests scheduling and reuse independently of the simulator’s refresh rate. The Monday test also taps through the colour layer at launch, in the middle and at rest.

During a separate debug run of the example, the Dart VM allocation tracer watched 39 classes including the wave classes, geometry, paints, matrices, images, recorders and typed buffers. The window covered 1.92 s of a default play after setup, including the focus handoff. Of 3,152 recorded allocations across the example and framework, 116 were Flutter picture recorders under the wave surface and two came from the single handoff build. No selected allocations had `WaveFront.sample`, `Lens.paint` or `Sparks.draw` on the stack. The trace helped remove repeated visibility checks and rounded-path conversions. Profiling was enabled explicitly for this run.

This is a targeted check of the steady loop. Flutter still records a scene and allocates framework objects. The test does not cover every class, native GPU allocations, the initial setup, a resized face or opt-in `WaveLive.animations`. That last mode deliberately makes new images and filters as the child changes. Leave it off for still content. Two uncompressed 3× inputs alone require about 9.2 MiB for the card and 24.1 MiB for this screen, before the smaller blur levels. The Monday layer uses no face snapshots.

## Device decision

The example enables `CADisableMinimumFrameDurationOnPhone`. Both [native bundle checks](../example/README.md#ios-bundle-checks) passed on the iPhone 17 simulator. A simulator and synthetic 120 Hz clock cannot establish a ProMotion frame rate, GPU completion, memory pressure or heat on a real phone. Physical-device testing was outside this lane. Before integration, run the same benchmark in profile mode on an approved ProMotion device. Check the actual presentation cadence, cold and repeated launches, thermals and how the intended screen performs with its other work active. If needed, reduce the capture resolution or use a smaller colour-only pass. Keep the quiet fallback when Reduce Motion is enabled.
