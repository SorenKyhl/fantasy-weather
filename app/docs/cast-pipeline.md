# Rebuilding the cast

The first asset is the headband cloud. Sources are the approved transparent onboarding exports. Unseen sides and backs are inferred. Everything runs locally. The build never calls an image service, downloads model weights or needs a token.

## Run locally

Work from `app/` on Apple silicon. Use Python 3 with NumPy, SciPy and Pillow, Blender 5.2, Xcode's Swift compiler and AppleTextureEncoder, rsvg-convert, cwebp and FFmpeg. The Blender process uses its own bundled NumPy. Override `CAST_PYTHON` and `BLENDER` to point at local tools.

```sh
tool/cast/build.sh mascot
```

Set `CAST_SOURCE` for the directory containing `m_wave.png` and the other transparent reference poses. The default is `~/orchestrate/fantasy-weather/ux/onboarding/assets`. Set `CAST_MEDIA` for the destination of pairs and recordings. It defaults to `~/orchestrate/fantasy-weather/media/cast`. Set `CAST_REVIEW=0` to skip the last render or rerun just `tool/cast/review.sh mascot`.

- `.cache/cast/guide/` contains the measured landmarks, four-view vector template and fitted components.
- `.cache/cast/mascot/` contains the editable Blender master, intermediate GLB and raw paint passes. The source art and those files stay out of git.
- `assets/cast/` contains the compressed model and transparent fallback.
- Under the media directory, `turnaround/mascot-guide.png` shows the planning sheet. `turnaround/mascot.png` shows the finished front, side, back and three-quarter views. `mascot/` contains the nine reference pairs with the source on the left, turntable and two dance previews. The studio uses the same Swift rig, Metal skin, material, ACES curve and bloom as the phone with a neutral background and fixed light. The simulator and phone runs are separate.

## What the script makes

1. `fit.py` measures the opaque outline, dark eye and brow components, mouth width and the teal band's seams. The pose determines roll and a yaw estimate. `guides.py` combines the measurements with authored side silhouettes and solves a least-squares fit of projected centers and squared radii from the four views. This is a constrained reconstruction. The art cannot establish a unique depth.
2. `volume.py` joins those volumes with a smooth implicit surface. A radial cage intersects it and follows the blended normals. The cheek lenses and face patches sample the same surface. Closed lids, separate brows and curved sleeves stay independent of the main volume. Each arm follows seven moving cross sections.
3. `blender_build.py` welds seams and poles independently within an articulated part, removes degenerate triangles, transfers the split UV corners and normals, and builds the armature and four facial keys. A 20-ray hemisphere bake estimates cavity visibility. `bake.py` unwraps the analytic patches, packs charts with edge dilation and bakes sRGB albedo, tangent normals and roughness into one material. The loops in the headband and granular snow use seeded micro-height fields.
4. `mesh.py` emits one glTF 2.0 primitive with normalized skin weights, inverse bind matrices and the four additive position targets. `Pack.swift` writes a CST1 container with that GLB and two ASTC 4×4 KTX mip chains under lossless LZFSE compression. Albedo mips average in linear light. The second texture stores tangent XY and perceptual roughness. Cavity visibility lives in the vertex stream.
5. `CastAnimation.swift` samples authored poses with continuous oscillators, delayed joints and asymmetric gesture timing. An interruption captures the currently blended pose. Welcome drops 40 points with one rebound over 500 ms after 300 ms. Landing starts after 150 ms, jumps once in 500 ms and uses one 700 ms confetti burst. Reduce Motion holds a still pose and disables flashes. The once-per-draft gate belongs to the flow that requests landing. A single placed actor ignores a repeated landing request.

## Measured size

The mascot including its alternate accessories has 15,523 welded points, 19,768 split vertices, **27,734 triangles**, 57 joints, four facial morphs and one material using two 1024² textures. The decoded package is 4,872,028 bytes. The packed asset adds 1,210,899 bytes, the WebP fallback adds 39,922 bytes, for **1,250,821 asset bytes** before store packaging. The app uses the same rig for all clips. The display loop keeps the bind hierarchy after upload. Dropping the separate CPU copies of the 48-byte vertex data, 16-bit indices and four position targets saves 2,064,132 bytes for the resident mascot. The included snow gauge here is an arm rest in a single pose.

[Blender's license](https://www.blender.org/about/license/) permits commercial use of the resulting artwork. The Blender-dependent script carries a GPL-3.0-or-later notice. The asset pipeline assumes the project's rights to use the supplied images. No licensed third-party reconstruction model is required.
