# Android globe route

Decision on 30 December 2026, against the [globe contract](globe-channel.md) at `89f7a49`.

Use a Flutter Android platform view named `earth`. A native SurfaceView supplies the window for a C++ Vulkan swapchain through the NDK. The Flutter platform view ID continues to name `earth/<viewId>`. The view receives the original draft and forwards the existing controller's commands, in order, on a dedicated display thread. The same thread owns input, the camera and GPU submission. Choreographer supplies frame time. Android's view coordinates are pixels, so both touch positions and the viewport are divided by the same density before entering the scene. Insets, picks, projection and events stay in logical points.

A registered platform view preserves eager multi-touch dispatch under Flutter sheets, view identity, accessibility and surface teardown. A bare Flutter texture would require another API for touch routing and view lifetime. Flutter's own compositor is independent of the Vulkan context rendering the planet. A device without a suitable Vulkan implementation must surface an initialization error. There is no replacement 2D globe.

## Shared image formation

Translate the production Metal sources in `assets/shaders` at build time to HLSL and compile them to SPIR-V with glslc. Keep equations, vertex generation, procedural seeds, material functions and blending in the source tree used by iOS. Lower resource attributes, sampler states, stage I/O, matrix multiplication and packed vertex reads explicitly. Validate all entry points during the build. The Android runtime loads SPIR-V locally. Preserve linear HDR radiance, emission alpha, planet depth, quarter-size bloom and sRGB output. Earth, weather, towers, the comparison arc and the skinned cast occupy one depth space.

Read the existing Flutter bundle without another manifest or image export. Decode LZFSE locally, validate KTX dimensions, formats and mip chains, and upload the ASTC 4×4 blocks directly where supported. For a Vulkan device without ASTC, decompress the very same blocks to RGBA. Use the same packed night channel on the six resident detail tiles. Flutter continues to supply global imagery and station updates.

Resolve the 72 [city objects](city-objects.md) with `CastModel.forCity`. The 100 CST1 packages comprise those cities, 14 characters and instruments, three props, six collectibles, four weather companions and the title lettering. The audit requires a separate placement pair for each public model. A catalog companion can ship independently and is then tested with its primary. All 14 catalog pieces use the foreground card in the native preview. Each supplies GLB geometry, rig, morph data and two mip chains. The Android runtime reads the same [motion catalog](../assets/cast/motion-catalog.json) and compressed v1 takes directly from Flutter's assets. An absent or incompatible take retains the native procedural clip or idle motion. Compare the joint transforms, material channels, clip transitions and contacts against Swift. Keep the bundled WebP for recovery only.

Follow the [per-placement policy](cast.md#city-annotations) introduced in the same branch. Shadows and opt-in models draw with the globe. A depth-only clear preserves HDR color before foreground actors and props. Store that depth only for frames needing a silhouette mask in the post-bloom marker, lettering or dissolve shader. Report the same hidden rows to Flutter for the duration of the placement.

## Evidence

Use one set of channel fixtures and fixed viewport, UTC, animation phase, observations and motion inputs. Save untouched frames and comparisons outside git in `~/orchestrate/fantasy-weather/media/android/`. Compare the camera every tick, including interrupted moves and both ends of the lens. Use actual surface input separately to catch gesture interception. Host Vulkan smoke tests are useful during development. An emulator verifies pictures and logic. Frame rate requires a physical Android phone. See [building and testing the renderer](android-renderer.md).
