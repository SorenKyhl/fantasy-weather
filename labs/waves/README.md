# Distortion Waves for Flutter

A tap-directed transition between two opaque widgets. The first view draws inward, a coloured lens reveals the second, and a fine line fades around the edge. Nothing moves at rest. The library depends only on Flutter.

[Original behaviour and defaults](docs/reference.md) · [Visual comparison and performance](docs/measurements.md) · [Eight Fantasy Snowfall studies](docs/where.md) · [Example and benchmark](example/README.md)

![The public WebGL renderer and the Flutter widget at the same 615 ms position](docs/comparison.jpg)

## Try it

The package is a standalone lab. Nothing in the game imports it. Run these commands from `labs/waves` with Flutter 3.50.4 and an existing simulator. Set `SIMULATOR_ID` to the intended simulator’s ID.

```sh
FLUTTER="$HOME/fvm/versions/3.50.4/bin/flutter"
"$FLUTTER" pub get
(cd example && "$FLUTTER" pub get)
"$FLUTTER" analyze
"$FLUTTER" test
(cd example && "$FLUTTER" test)
(cd example && "$FLUTTER" run -d "$SIMULATOR_ID")
```

For another Flutter project, add `distortion_waves` as a local path dependency pointing to this directory. The shader is declared by the package. Import `package:distortion_waves/distortion_waves.dart`. The following uses `package:flutter/widgets.dart` and a caller-owned boolean.

```dart
Widget scoreCard({
  required Widget review,
  required Widget result,
  required Widget button,
  required bool shown,
}) {
  return SizedBox(
    width: 336,
    height: 400,
    child: DistortionWave(
      revealed: shown,
      cornerRadius: 32,
      appearance: WaveAppearance.dark,
      overlay: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: WaveSource(child: button),
        ),
      ),
      revealedContent: result,
      child: review,
    ),
  );
}
```

Have the button toggle `shown`. Give both faces an opaque background and leave room for the button. The initial value selects a face immediately. Each change runs the transition. The overlay stays sharp and receives taps throughout. Leave out `revealedContent` to send a wave over one view.

## Control

| Need | Flutter API |
| --- | --- |
| Restart, reverse, jump home | Pass one `WaveController` per mounted surface. Call `play()`, `reverse()` or `reset()`. Dispose it with its owner. `progress` is a listenable fraction via the controller. `isAnimating` excludes paused time. |
| Prepare before a tap | Await `prepare()` after layout. Default `prewarm: true` captures at the first eligible paint. A 4 × 4 offscreen draw prepares the shader once. Prepare ahead of the interaction, since a new program can be expensive on its first use. |
| Touch, mouse or pen | A passive pointer listener measures the last down for two seconds. `WaveSource` marks a custom control without claiming the gesture. A button with tap semantics also works. Tapping by itself never changes app state. |
| Exact aim | Set a local `Rect source` or `GlobalKey sourceKey` and optional local `Offset focus`. `play(source: …, focus: …)` overrides these for one departure. The return remembers the aim. |
| Pressure | `pressure: true` estimates force from device force, contact radius and hold time, relative to earlier taps on this surface. `pressureValue` or `play(pressure: …)` accepts 0…1, with 0.5 neutral. `onLaunch` receives the resolved value. |
| Hold and seek | `scrub` pins a 0…1 timeline position. Release to `null` to travel to `revealed` or the nearer endpoint. `onFinish` reports a completed direction. An interrupted run does not finish. |
| Shape and colour | Set `WaveStyle(type: WaveType.center)` for a ring or `WaveType.horizontal` for a side launch. Vertical is the default. Select a named `WavePalette`, `WavePalette.single(color)` or 1–9 immutable opaque stops with `ahead` and `behind` colours. |
| Tune | [All style numbers and defaults](docs/reference.md#tuning-values) map to `WaveStyle`. `speed` divides wall time and `lineCount` adds contours inside the band (1–5, default 1). `verticalFade` fades light and sparks at the top and bottom over a fraction of the height (0–0.5 per edge, default 0). `style.duration` includes the final edge at neutral pressure. `WaveLook.dither` enables ordered pixels. |
| Layout and appearance | Give the widget bounded space. Both faces participate in sizing. `cornerRadius` defaults to zero. `scale` uses automatic reference-phone sizing unless supplied. `resolution` uses the device pixel ratio unless supplied. `WaveAppearance.auto` follows platform brightness. Force dark on a dark panel inside a light theme. |
| Keep content live | `WaveLive.changes` refreshes dirty content. `frozen` holds the pictures. `animations` captures every frame at substantial cost. `recapture` defaults to true, releasing the pictures and shader at completion. A repaint inside an independent child boundary can require `prepare()` to invalidate a cached picture. |
| Supply pixels or skip the lens | `captureImage` returns an opaque `ui.Image` from a synchronous callback given the requested face, logical size and bounded density. The wave disposes the image. Return a clone to keep your own handle. `capture: false` skips face snapshots, draws colour only and crossfades live content. |
| Visibility and motion | Ticker mode, app lifecycle, attachment, offstage state and viewport scrolling suspend the clock without catch-up. Use `visible: false` for occlusion the render tree cannot see. `WaveMotion.system` follows `MediaQuery.disableAnimations`. `always` always reduces motion. `never` is for deliberate previews. |

A quieter configuration can use plain parameters.

```dart
const snow = WaveStyle(
  type: WaveType.center,
  palette: WavePalette(
    colors: [Color(0xff00ceb8), Color(0xff7fe3f5), Color(0xff5b9dff)],
    ahead: Color(0xff7fe3f5),
    behind: Color(0xff00ceb8),
  ),
  amplitude: 9,
  blur: 6,
  strength: .52,
  speed: 3.2,
  particleCount: 36,
);
```

## Paint and limits

One render boundary owns both faces. A ticker updates a reusable distance field, a fragment shader and one sprite atlas. Ticks invalidate paint directly. The focus handoff happens once at clearance. Sharp images and two small blur levels are reused for unchanged faces. Each input is capped at 4096 pixels on a side and nine million pixels total. A lower `resolution` reduces the cost of the captured faces. It does not lower the output surface’s fill rate.

- With Reduce Motion, an unavailable program or a layer that reports it cannot be rasterized, the widget uses a 300 ms fade. A decorative one-face wave stays still. Never try to snapshot a native map, video or the Metal globe. Use a separate passive colour layer where appropriate.
- The reference’s DOM observer, background inspection and late-image handoff are web-specific. Flutter captures synchronously and reads platform brightness. Its press estimate samples at departure and calibrates per widget. The native reference also tracks a continuing press. Blur filters, individual sparks, dither halo and dust are approximations. The published React defaults are the comparison target.
- No Dart paint, path, particle, picture or typed buffer is constructed by the steady-state lens loop. Setup, layout, content changes, optional animation recapture, framework scene recording and the handoff still have costs. See the [measurements and device limits](docs/measurements.md) before choosing a surface.

## Provenance

An independent Dart and Flutter GLSL implementation of [Distortion Waves](https://libraries.dev/waves). The public library by Jakub Antalik is MIT-licensed. [Third-party notice](NOTICES) · [study and source revisions](docs/reference.md#source-and-permission). This lab uses no Studio assets or paid presets.
