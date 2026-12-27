# Rendering route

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
