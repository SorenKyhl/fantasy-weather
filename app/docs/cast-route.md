# A shared Metal pass for the 3D cast

Use one skinned glTF primitive per model. Run the clip clock and crossfades in Swift, transform vertices on the GPU, depth-test them with the globe and columns, and use the existing HDR and bloom pipeline. The idle app loads no study asset. Production models and their device measurements have separate budgets.

## What ran

On December 29, 2026 the same procedural mascot waved in three implementations on the iPhone 18 Pro simulator, iOS 27.2. It has a 13-joint rig, 11,180 vertices and 18,144 triangles. The model is a scale and motion study. The final face, terry material and facial animation belong to the production pass.

- **Skinned Metal** uses a 48-byte vertex layout with four joint indices and normalized weights. It updates 832 bytes of bone matrices per frame. No intermediate render target.
- **SceneKit** uses an actual `SCNSkinner`, a cropped 824-square `SCNRenderer` layer, the same camera and sun, a physically based material and two studio lights. It renders to transparent RGBA16F with 32-bit depth. A second draw converts depth to the globe's infinite-far convention. This needs two projections, a separate light rig and at least 8,147,712 bytes of attachments before padding. Matching city bounce, flashes, material response and antialiasing across that boundary adds work.
- **Vertex animation textures** bake a two-second wave at 24 samples/s before warm-up. Each vertex reads positions and normals from two adjacent half-float array slices. This route does no skeleton work on the display tick. It shares the skinned path's shading and depth. Interrupting one interpolated clip with another requires a second pair of slice reads for both attributes.

The local media directory `media/cast/route/` has `off.png`, `skin.png`, `scene.png`, `vat.png` and `comparison.png`. The crop reads left to right in the same order as the three approaches above. The feet register at the same limb. SceneKit loses the cool lavender separation under the palm and between the shoes and shins. The baked and skinned silhouettes match closely. At 0.10 seconds, the mean absolute difference from the skinned image was 0.57 of 255 per RGB channel for VAT and 9.95 for SceneKit. This uses the first 795 rows where either image has any channel over 24. This compares the rendering routes. The production review uses the Paper source.

## Frame times

The fixed view looks toward 29°N, 88°W at 1×, 2026-12-27 17:36 UTC. City bars and the bundled weather layers stay enabled. Camera rotation, HTTP refreshes and satellite streaming are off. Each timed run animates continuously for 16 seconds after a 1.5 s warm-up. The two orders are globe, skin, SceneKit, VAT and the reverse. Stills run separately. Each row pools the two runs, excluding the interval between them.

| Implementation | Draw interval ms | CPU to commit ms | GPU ms | Thermal |
| --- | ---: | ---: | ---: | --- |
| Globe alone | 16.662 / 18.246 | 0.560 / 0.992 | 0.301 / 0.540 | nominal |
| Skinned Metal | 16.664 / 18.216 | 0.513 / 1.071 | 0.252 / 0.539 | nominal |
| SceneKit layer | 16.665 / 18.242 | 1.098 / 1.801 | 0.332 / 0.547 | nominal |
| Baked vertices | 16.664 / 18.251 | 0.668 / 0.958 | 0.367 / 0.551 | nominal |

Values are median / p95. Each implementation submitted 1,920 frames at a requested 60 Hz on a 1206 × 2622 drawable, with zero skips and zero draw intervals exceeding 25 ms. The simulator exposed no presentation timestamps. The skinned and baked paths are too close to rank by frame time here. The SceneKit layer roughly doubled median CPU time. A median smaller than the control reflects run-to-run variation.

The simulator's command-buffer timestamps are a proxy. They include the rest of the globe and exclude driver setup and the VAT bake. Simulator submission cadence cannot establish an iPhone presentation rate. The release test on a physical iPhone uses the production clips, a thermal reading and paired on/off captures.

## App size and maintenance

The common GLB is 649,160 bytes, or 222,661 bytes after LZFSE. The test generates it in a local cache. The VAT wave alone uses another 8,650,752 bytes in memory (1,024 × 11 × 48 × 2 × 8). Packing its two arrays with LZFSE took 4,450,295 bytes. Generating those arrays on the phone would keep them out of the download at the cost of loading time. This is already a high price for a single short loop. Rotation, expressions and score reactions are cheaper to author and interrupt on a rig. SceneKit shares the source asset budget but needs a separate compositor and a second representation of the scene.

The study mesh, its textures and the output captures cost **zero** bytes in the installed build. The initial bundled fallback is 39,922 bytes and the study revision of the shader source is 6,683 bytes. SceneKit and the texture baker are simulator-only. Production asset sizes are measured after packing.

## Reproduce

Install the Flutter simulator build, then run these commands from `app/` with Python 3 and NumPy. Use an explicit booted simulator ID and a fresh output directory.

```sh
tool/cast/route.sh "$SIMULATOR_UDID" "$OUTPUT"
python3 tool/cast/route_report.py "$OUTPUT"
```

Each run saves logs, `globe-benchmark.json` and the per-frame CSV. The report checks the duration and submitted counts and pools percentiles. In the simulator-only study, `GLOBE_CAST_ROUTE` selects the implementation and `GLOBE_CAST_TIME` holds the pose for inspection. The `cast` measurement mode bypasses game navigation and uses the bundled observations.
