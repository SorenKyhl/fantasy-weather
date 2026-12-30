# Distortion Waves, observed 29 December 2026

[Playground and API](https://libraries.dev/waves) · [React model](https://github.com/Jakubantalik/Libraries.dev/blob/3ea7a872c6d1e4ce0176c52925307891dde8d855/packages/distortion-waves/src/model.ts) · [controller](https://github.com/Jakubantalik/Libraries.dev/blob/3ea7a872c6d1e4ce0176c52925307891dde8d855/packages/distortion-waves/src/controller.ts) · [WebGL](https://github.com/Jakubantalik/Libraries.dev/blob/3ea7a872c6d1e4ce0176c52925307891dde8d855/packages/distortion-waves/src/renderer.ts) · [native ports](https://github.com/Jakubantalik/Libraries.dev/tree/3ea7a872c6d1e4ce0176c52925307891dde8d855/packages/distortion-waves/ports)

The public React example opens a transfer receipt. Tap Confirm. The whole review pulls in, points wink into the button and an uneven bright crest bends the type as it passes. The colours separate. The blur reaches farther behind the crest than in front. The avatar becomes a check and the button stays sharp. The centre of the receipt is readable well before the light finishes draining from the edges. Done sends the effect back. There is no idle wave, scrolling line field, cursor chase or microphone input.

The free preview showed Vertical and Center, orientation off, Duration 3.62 s, “Swell” 34 pt (the lens amplitude) and Edges 14 pt. The library also implements horizontal and defaults to 0.5 orientation. The paid controls, including the diagonal preview, are outside this study.

## Source and permission

The inspected [npm release 0.1.0](https://www.npmjs.com/package/distortion-waves/v/0.1.0) identifies commit `580ac1f0c9858edd579812fdea40d876217b27cb`. Its tarball SHA-1 was `1d7272e9ac0ef2603609ac441b1c6a1e33b5b662`. Later public main at `3ea7a872` adds light-surface treatment. This directory uses the public maths, measurements and palette values, with new Dart and Flutter GLSL. The upstream [MIT notice](../NOTICES) is included verbatim. Flutter collects this package’s `NOTICES` into the example bundle. The [terms](https://libraries.dev/terms) distinguish the open library from Studio, paid recipes, presets and models. None of that paid material is used here.

## Component contract

The React component also forwards ordinary HTML div attributes such as `className`, `style`, `id` and accessibility properties. These have no special wave defaults. Its imperative ref exposes the DOM element and the controller for measurement. The Flutter API uses normal widget composition, a key and a controller. The [palette table in Dart](../lib/src/palette.dart) records each dark and light stop and both fringes. See [visual checks](measurements.md) for the exact comparison settings.

| Public option | Default and behaviour |
| --- | --- |
| `children`, `revealedContent` | Empty, absent. Two stacked opaque views size to the larger one. Omitting the second refracts the first back into itself. |
| `revealed` | Uncontrolled, initially false. A supplied initial value sets the resting side immediately. A change sends or collapses the front. |
| `type` | `vertical` rises from a wide pill. `horizontal` turns that basis 90° to travel right. `center` expands a ring while holding the source sharp. |
| `source` | Element, ref or local rect. Falls back to a control pressed in the last 2 s, then focus, then type geometry. The return remembers the origin. |
| `focus` | Last pointer-down on the source. Signed offset along its long axis, divided by half length and clamped to ±1. Orientation multiplies that by half length for displacement and 0.45 radians for tilt. It turns in during the first tenth of travel. Center ignores tilt. A press records aim, the caller starts the run. |
| `overlay` | Absent. Stays live, unbent and interactive, with empty space passing input through. |
| `palette` | Colorful for a sweep, green for a ring. Also ocean, sunset, mono, single hex colour or custom stops plus leading and trailing tints. Top-level palette wins over `waveStyle.palette`. |
| `appearance` | Auto on main, detected from the background at departure on web, colour scheme on native. Light or dark can be forced. Light uses deeper palettes, 0.6× colour, 0.35× blur, 0.5× trailing blur, dark specks and hairline, no white core or mono line. |
| `waveStyle` | No overrides. The numbers below are in seconds, points and unit ratios. |
| `scale` | Web auto = √(width × height / (393 × 852)), clamped to 0.6…2.2. Dots and fine line grow by √scale. A numeric value overrides it. Native defaults to 1. |
| `cornerRadius` | Web reads the element’s CSS radius, often 0. Native uses the explicit radius, view radius or type value below. |
| `scrub` | Absent. A number holds a deterministic 0…1 fraction of the entire run. Releasing it continues to the requested side or the nearer endpoint. |
| `capture` | True. False keeps colour only over the views. A function can supply each image (element, slot, dimensions, scale, background, exclusions). |
| `live` | Web true refreshes a changed view, false freezes, “animations” follows CSS animation at added cost. RN true leaves unaffected areas live. RN `recapture` defaults true at each departure. |
| `prewarm`, `resolution` | True on next idle. Backing ratio defaults to display density including ancestor scale, capped by 9 million pixels and texture limits. |
| `reducedMotion` | System, always, never. System Reduce Motion or unavailable WebGL2 gives a linear 300 ms crossfade. No travel or sparks. |
| `onFinish`, `ref` | Optional. Only a completed run reports the destination boolean. Imperative play (optional source and focus) restarts, reverse returns, reset snaps home, prepare captures ahead of play. |
| Native pressure | Off. Optional touch size, force and duration relative to usual presses or a supplied 0…1 value, neutral 0.5. A firm press gathers longer and deeper. `onLaunch` receives its pressure when the crest leaves. |
| RN `look` | Glow. Dither uses square cells on a 4×4 ordered threshold, six levels, a halo and residual dust. `pixelSize` 1 × 3.2 pt, `pixelGlow` 0.6, `pixelDust` 1.5 s to one third. `WaveLive` supports separately drawn animated layers. |

With no control, vertical uses a 58 pt pill 24 pt above the bottom, at most 345 pt wide with 24 pt side margins. Horizontal straddles the left edge, 40 pt wide and half the height up to 240 pt. Center uses a 58 pt disk at the press or centre.

## Tuning values

The second column applies to both sweeps. An equals sign inherits that value.

| Setting | Vertical / horizontal | Center |
| --- | ---: | ---: |
| anticipation | 0.5 | 0.25 |
| travel | 2.28 | 3.43 |
| launchGap | 0 | = |
| linger | −0.35 | = |
| rimFade | 3.03 | 2.51 |
| returnSpeed | 1.45 | = |
| easing (easeX1, easeY1, easeX2, easeY2) | 0.22, 1, 0.36, 1 | = |
| rimEasing (Swift, fixed in React) | 0.42, 0, 0.58, 1 | = |
| pull | 24 | 14.4 |
| inhale | 56 | 33.6 |
| gatherGlow | 0.33 | 0 |
| gatherDots | 1 | 0 |
| amplitude | 34 | 20.4 |
| lensWidth | 150 | 90 |
| aberration | 0.78 | 0 |
| swell | 22 | 13.2 |
| blur | 18 | 10.8 |
| blurAhead | 90 | 54 |
| blurBehind | 240 | 144 |
| lead | 130 | 78 |
| tail | 300 | 180 |
| strength | 0.92 | 0.6 |
| rimWidth | 14 | = |
| rimUnevenness | 1 | = |
| rimStrength | 0.82 | 0.6 |
| rimSoftness | 343 | 205.8 |
| native cornerRadius | 62 | 48 |
| rimPulse | 0.6 | = |
| hairlineWidth | 1.5 | = |
| hairlineOpacity | 0.9 | = |
| hairlineWhite | 0.95 | = |
| hairlineLinger | 0.47 | 0.96 |
| hairlineFade | 3 | = |
| orientation | 0.5 | = (ignored) |
| pressureResponse, pressureTiming | 1, 1.8 | = |
| pressureDepth, pressureStrength | 1.6, 1.5 | = |
| particleCount | 64 | 89 |
| particleSize | 1.8 | = |
| particleReach | 150 | 90 |
| particleFlight | 30 | 18 |
| particleGap | 24 | 11 |
| particleLife | 2.19 | 3.93 |
| particleSpread | 1 | 0.64 |

## Timing and drawing

Elapsed time drives a capsule distance field. The short radius inhales down to the source. On launch, the straight section shrinks to zero, the lateral scale reaches 1.4 (1 for center) and the eased radius clears even the farthest corner. Two sine harmonics perturb the front. A Gaussian displacement normal to it bends both pictures. A 120 pt soft seam reveals one behind the other. The lens settles between 20% and 55% of travel, leaving the rim, fine line and dots on their own clocks.

Run length is anticipation plus the largest of 0.6 × travel, linger + rimFade, linger + hairlineLinger + hairlineFade and particleLife. That gives **3.62 s** and **4.18 s**. Forward progress is linear before the local travel curve. Reverse eases over the duration divided by returnSpeed. A negative linger starts clearing the edge early.

React takes DOM snapshots and caches sharp, near and far downsampled GPU textures. One WebGL2 pass handles distortion, spectral samples, progressive blur, OKLab colour, seven moving edge bulges and the line. Point sprites are separate. It reuses buffers and shows live DOM outside affected pixels. If a snapshot arrives late, the lens can fade in over 150 ms. It hands back to the live view over 120 ms after clearance. It drops idle GPU resources after 30 s away. SwiftUI uses Metal, React Native uses Skia with a UI-thread worklet. The Flutter implementation and differences are in the [package guide](../README.md).
