# Rendering route

Paths starting with `media/` refer to the [media folder](captures/README.md#media-folder) at `~/orchestrate/fantasy-weather/media/` on the host Mac.

**Decision, 27 December 2026.** Use a single native Metal surface hosted by Flutter's iOS platform view. Keep city data, the settings sheet and future account or game state on the Dart side. Keep camera integration, projection, texture upload and drawing together in the view. Only send discrete commands, selection and data status across the channel. No per-frame platform messages.

## Small experiment before the first commit

Flutter 3.50.4 stable (fd84ba6db8), Dart 3.14.4, Xcode 27.3, iPhone 18 Pro simulator on iOS 27.2, 1206 × 2622. Debug build. One screen-sized, analytically shaded sphere, moving directional light, a rim term and no textures. Flutter ran first for three seconds, then a UIKit platform view with an MTKView. The probe is separate from the finished scene.

| Candidate | Observation | Cost and fit |
| --- | --- | --- |
| [Impeller runtime effect](https://docs.flutter.dev/ui/design/graphics/fragment-shaders) | Compiled a GLSL fragment program and animated its light in CustomPaint. Flutter FrameTiming raster p50/p95 **0.442/0.557 ms** over 100 frames after 20 warmups. Second run **0.596/0.679 ms**. | Smallest integration. Fine for a single analytic pass. The runtime effect interface does not expose the full sampler, attachment and pass controls needed for HDR, mip choice and low-resolution bloom. Would need workarounds or additional composites. |
| [Flutter GPU](https://github.com/flutter/flutter/blob/master/docs/engine/impeller/Flutter-GPU.md) and [flutter_scene](https://pub.dev/packages/flutter_scene) | A default launch rejected gpuContext. With `--enable-flutter-gpu` the same engine reported 16× max anisotropy, allocated a 3-mip RGBA16F target at full size and submitted a clear successfully. No comparable draw timing collected for this capability probe. | Attractive Dart-only path with manual mip chains, render passes and good format support in this SDK. Still opt-in, preview API. A scene graph adds little to a ray–sphere shader. Its dependency and shader bundle maintenance outweigh portability for this iOS spike. |
| [MetalKit](https://developer.apple.com/documentation/metalkit/mtkview) in [UiKitView](https://docs.flutter.dev/platform-integration/ios/platform-views) | Runtime shader and pipeline setup **1.99 ms** on a warm launch. Simulator command buffer GPU timestamps **0.081/0.098 ms** p50/p95, display callback intervals **16.666/16.696 ms** at 60 Hz, after 20 warmups. | Highest control over texture filtering, half-float buffers, GPU timestamps, screen scale and haptics. Costs an iOS implementation and platform-view composition. No scene framework or external rendering package. |

Flutter raster duration is CPU-side work reported by the engine. Metal GPU duration comes from command buffer timestamps. Those measures cannot rank the APIs by speed and the simulator cannot predict phone performance. The experiment establishes feasibility. The decision rests on attachment control, native input and maintenance on iOS. Revisit Flutter GPU when a second platform becomes a real requirement.

## Toolchain constraint

The Xcode installation has the SDK and Metal runtime but `xcrun -sdk iphoneos metal -v` reports no optional Metal toolchain. Build the library from the **bundled, immutable** MSL source on a worker at view creation. No downloaded shaders. For production, compare startup and pipeline cache behavior with a precompiled metallib on the device before adding a build dependency.

## Touch and frame scheduling

The first full renderer used MTKView's main-queue callback. The scripted camera test was steady, but a connected touch trace (`media/first-connected-touch.json`) took 951 samples over 16 seconds with eight intervals above 25 ms. Switching to a main-run-loop CADisplayLink in common modes still gave nine. A simultaneous independent display link received all 960 callbacks while the UI thread serviced 950. Command buffer costs were small through these gaps.

The final surface uses a UIView backed by CAMetalLayer. UIKit sends touch values, bounds, accessibility changes and scene lifecycle events to a dedicated display run loop. That loop owns camera state, selection, projection and drawing. Image decoding stays on separate workers. Completed maps and detail pages are published between draws. Flutter channel replies and haptics stay on main. The view shuts down its own loop on disposal.

### Comparing input timing

One 16-second trace on an iPhone 18 Pro simulator with live layers, an M3 Ultra host and the same local gesture driver. Values are in milliseconds from receipt of the latest move in the native view to Metal command submission. None measures the complete touch-to-photon path.

| Sampling strategy | Frames | Input p50 / p95 | Draw intervals over 25 ms |
| --- | ---: | ---: | ---: |
| Independent, immediate at tick | 960 | 10.864 / 16.496 | 0 |
| Independent, 1 ms offset | 960 | 8.596 / 16.601 | 0 |
| Independent, 2.5 ms offset | 960 | 7.476 / 15.818 | 0 |
| Independent, 5 ms offset | 960 | 8.607 / 16.289 | 0 |
| Wait for current movement, bounded | 960 | 0.408 / 9.258 | 0 |
| Same, repeated | 960 | 0.429 / 9.775 | 0 |

Use the bounded strategy. When the display tick wins the race with UIKit during a drag, the next touch can submit that tick immediately. A fallback timer caps the wait at 36% of the period and reserves 60% of the frame for rendering. When movement is already available or there are no fingers down, drawing starts at the tick. This trades more variation in the CPU start time for fresher input. Camera animation follows the intended presentation time. The performance report separates display callback timing, actual draw starts, command cost, submission deadline and GPU work.

At nominal temperature the renderer requests up to 120 Hz for active motion on capable hardware. Fair immediately limits active motion to 60 Hz. [Recovery](automatic-quality.md#interactive-refresh) requires a sustained cool interval and measured GPU headroom. Other displays request up to 60 Hz. Settled Home and unattended rotation normally request 30 Hz. The first touch or camera command restores the allowed interactive rate. Low Power Mode caps active motion at 60 Hz. Serious and critical heat cap motion at 60 and 30 Hz respectively, with a 15 Hz idle rate. Inactive scenes stop drawing. The [first hardware traces](performance.md#initial-hardware-tests) used 60 Hz once the governor had GPU timings.

### Which display clock

The physical iPhone exposed three longer presentation intervals during flights even when the original loop submitted every frame on time. I kept the same render passes, maps, camera path and drawable resolution, then changed how the loop obtains its drawable.

| Target | CADisplayLink | CAMetalDisplayLink |
| --- | --- | --- |
| iPhone 18 Pro simulator | 960 submissions (`media/simulator-display-clock.json`), 60.00 fps | 728 submissions (`media/simulator-metal-clock.json`), 45.49 fps |
| iPhone 15 Pro | [960 presentations](captures/iphone-initial-camera.json.gz), 59.99 fps, worst 33.34 ms | [1,238 presentations](captures/iphone-metal-camera.json.gz), 77.38 fps across 120 and 60 Hz phases, worst 16.67 ms |

Use [CAMetalDisplayLink](https://developer.apple.com/documentation/metal/achieving-smooth-frame-rates-with-a-metal-display-link) on physical iOS 17+ and [CADisplayLink](https://developer.apple.com/documentation/quartzcore/cadisplaylink) on the simulator and older systems. The Metal callback provides the drawable, a [submission deadline](https://developer.apple.com/documentation/quartzcore/cametaldisplaylink/update/targettimestamp) and the target presentation time. Camera motion uses the presentation time. The one-frame [latency preference](https://developer.apple.com/documentation/quartzcore/cametaldisplaylink/preferredframelatency) is a request. The observed callback-to-display delay was longer. Both paths use the same camera, motion latch and Metal renderer.

The [game screen measurements](game-pacing.md) exposed a feedback loop. A cold first frame could lower the request to 60 Hz. At that rate the GPU clock could stay low enough that the cost estimate never recovered. A nominal 120 Hz launch allows 64 submitted frames for clock ramp-up. An eight-frame average counts every GPU duration and never spans different refresh rates. Under nominal GPU pressure, standalone Automatic first tries a lighter sky and distant terrain. Sustained overload backs off. A thermal limit takes precedence over all ramp and recovery timers.

To compare the clocks again use `GLOBE_CLOCK=display` or `GLOBE_CLOCK=metal` with the device script. On a simulator prefix the key with `SIMCTL_CHILD_`.

### Rendering quality

The [earlier hardware comparison](sustained.md) identified clouds and scattering as the largest costs. **Layers → Camera → Rendering quality** now defaults to Automatic. A [thermal controller](../ios/Runner/FramePacing.swift) cross-fades these layers over 360 ms when the system leaves nominal or repeated GPU windows exceed the budget for full detail. If pressure continues, distant ground fades to 2× over 300 ms. The controller waits 45 consecutive nominal seconds without pressure to restore full quality. Ground returns before the sky. The Full and Efficient overrides use the same transitions.

[UIKit](../ios/Runner/TouchSurface.swift) always keeps native pixel density. Efficient draws sky transport at up to 2× and reconstructs cloud light with a five-tap cubic filter. Rays close to the silhouette retain full precision. At distance the warm path combines terrain and sky on the 2× grid. Radar, wide-area lightning, post-processing, geometry and UI stay native. Network detail fades out with the distant ground and returns in full on approach. The [implementation and evidence](automatic-quality.md) include 100× controls and the diagnostic method.

The [city weather pass](city-weather.md#rendering) projects its volume into up to four 256 × 192 regions. Particle coverage, opaque depth, bar reflections, rings and lightning geometry remain at display resolution. Thermal pressure reduces the number of particles first, then retains only the distant curtain.

### Adding geometry

[City bars](city-bars.md#scene-implementation) uses two instanced draws for the solid columns and transparent markings. A variant of the Earth pass writes the same depth convention as the geometry, including the effective cloud altitude. The renderer uses a memoryless depth attachment on the iPhone and a private texture on the simulator. Frames with no visible bars skip the depth attachment and both draws. All geometry is shaded in the original HDR target before bloom and tone mapping.
