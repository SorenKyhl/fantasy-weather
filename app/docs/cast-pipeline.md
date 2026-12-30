# Rebuilding the cast

The first asset is the headband cloud. Sources are the approved onboarding exports. The mascot and gauges have alpha. The portrait and city plates have colored backgrounds. Unseen sides and backs are inferred. Everything runs locally. The build never calls an image service, downloads model weights or needs a token.

## Run locally

Work from `app/` on Apple silicon. Use Python 3 with NumPy, SciPy and Pillow, Blender 5.2, Xcode's Swift compiler and AppleTextureEncoder, rsvg-convert, cwebp and FFmpeg. The Blender process uses its own bundled NumPy. Override `CAST_PYTHON` and `BLENDER` to point at local tools.

```sh
tool/cast/build.sh mascot
tool/cast/build.sh gauges
tool/cast/build.sh avatars
tool/cast/build.sh islands
tool/cast/build.sh rainGauge   # Refit just one
tool/cast/build.sh all         # Every model in the catalog
```

Set `CAST_SOURCE` for the directory containing `m_wave.png` and the other transparent reference poses. For the gauges, include `w_snow.png`, `w_rain.png`, `w_heat.png`, `w_cold.png` and `w_bolt.png`. Include the eight `a_*.png` portraits for the busts and the eight `c_*.png` plates for the city medallions. The default is `~/orchestrate/fantasy-weather/ux/onboarding/assets`. Set `CAST_MEDIA` for the destination of pairs and recordings. It defaults to `~/orchestrate/fantasy-weather/media/cast`. Set `CAST_OUTPUT` to an alternate package directory for a comparison build. Set `CAST_REVIEW=0` to skip the last render or rerun just `tool/cast/review.sh mascot`.

- `.cache/cast/guide/` contains the measured landmarks, four-view vector template and fitted components.
- `.cache/cast/mascot/` contains the editable Blender master, intermediate GLB and raw paint passes. The source art and those files stay out of git.
- `assets/cast/` contains the compressed model and transparent fallback.
- Under the media directory, `turnaround/mascot-guide.png` shows the planning sheet. `turnaround/mascot.png` shows the finished front, side, back and three-quarter views. `mascot/` contains the nine reference pairs with the source on the left, turntable and two dance previews. The studio uses the same Swift rig, Metal skin, material, ACES curve and bloom as the phone with a neutral background and fixed light. The simulator and phone runs are separate.

## What the script makes

1. `fit.py` measures the opaque outline, dark eye and brow components, mouth width and the teal band's seams. The pose determines roll and a yaw estimate. `guides.py` combines the measurements with authored side silhouettes and solves a least-squares fit of projected centers and squared radii from the four views. This is a constrained reconstruction. The art cannot establish a unique depth.
2. `volume.py` joins those volumes with a smooth implicit surface. A radial cage intersects it and follows the blended normals. The cheek lenses and face patches sample the same surface. Closed lids, separate brows and curved sleeves stay independent of the main volume. Each arm follows seven moving cross sections.
3. `blender_build.py` welds seams and poles independently within an articulated part, removes degenerate triangles, transfers the split UV corners and normals, and builds the armature and four facial keys. The cavity bake uses 36 directions on the hemisphere for the gauges and retains the original inner 20 for the mascot. `bake.py` unwraps the analytic patches, packs charts with edge dilation and bakes sRGB albedo, tangent normals and roughness into one material. The loops in the headband and granular snow use seeded micro-height fields.
4. `mesh.py` emits one glTF 2.0 primitive with normalized skin weights, inverse bind matrices and the four additive position targets. `Pack.swift` writes a CST1 container with that GLB and two ASTC 4×4 KTX mip chains under lossless LZFSE compression. Albedo mips average in linear light. The second texture stores tangent XY and perceptual roughness. Cavity visibility lives in the vertex stream.
5. `CastAnimation.swift` samples authored poses with continuous oscillators, delayed joints and asymmetric gesture timing. On interruption, `CastAnimator` carries the incoming velocity through a 250 ms blend. A grip follows its own release path first. Welcome drops 40 points with one rebound over 500 ms after 300 ms. Landing starts after 150 ms, jumps once in 500 ms and uses one 700 ms confetti burst. Reduce Motion holds a still pose and disables flashes. The once-per-draft gate belongs to the flow that requests landing. A single placed actor ignores a repeated landing request.

## A shared prop

The standalone `snowGauge.cast` also supplies the ruler for every paired pose. `base` anchors the root to a separate snow bank, `hand_L` and `hand_R` lie on the two edges, `top` fixes the upper extent and `lean` is the highest point on the deforming cap. `hub` and `butt` are the rear and lower contacts. Interpolating `fill` to `level` gives a tap height at any reading. One GPU asset can serve several independent transforms in the same view.

`CastGrip.swift` finds the supporting points of the skinned palm, curl and pointing mitt. It transforms the socket into the moving torso frame, solves the wrist against the contact plane and bends the seven arm sections through the elbow. A lift leaves the bank in place. The ruler's spring, cap deformation and grain trajectories share the actor's clock. Its contact shadow remains on the ground.

Run `tool/cast/contacts.sh` from `app/` to decode the packed skins and test clearance against the rounded panel and the moving cap envelope at 120 Hz. The [review notes](cast.md#shared-gauge-checks) describe the readings and interruptions covered. To regenerate this pair, build `snowGauge` before `mascot` so the mascot studio can load its companion.

## Rigid models

`catalog.py` routes a named model or group to its guides. `cards.py` uses the art's alpha, landmarks and an authored depth estimate to make the front, side, rear and three-quarter projections. A single guide carries the fitted parts and reference camera through Blender, Metal and the matching studio comparison. The artist estimates hidden geometry. The original art is never mapped onto the front of the 3D model.

`meter_guides.py` locates the casings, colored bulbs, levels and marks. `meters.py` builds rounded solids, individual raised ticks and details, separate crystal arms and clustered frost. Moving fluid scales along its axis. An unscaled cap translates to match the liquid and the splash folds down before it reaches the rim. The rain glass is the last index range of the same material. Metal draws that range after the opaque parts, preserving depth and the emission buffer. Other gauges need one color draw. The tools write one pair and two recordings per gauge to `CAST_MEDIA/<model>/`. The planning sheet and finished turnaround are in `CAST_MEDIA/turnaround/`.

## Character busts

`plate.py` measures the color of the background and isolates the artwork. The storm cloud needs the continuous outer edge of its yellow bolt, since the backdrop is nearly the same yellow. The mask also supplies the alpha for the fallback. The studio uses the corner color to match the reference background after exposure and ACES.

`avatar_guides.py` locates eyes, crowns, outer shoulder widths and accessories. `portrait.py` fits inserts to the head surface, returning their edges into the model so the profiles stay connected. `avatars.py` adds a separate body and neck, curved sunglass lenses, a layered umbrella with ribs and rolled edge, a fluted cactus, tapered fur and individual facial details. The rear of each bust is an interpretation of the front art. All crowns and backs are geometry. A 22-direction overhead visibility pass supplements the cavity bake on these models. Blinking eyes are excluded from this pass so they do not leave a mark.

The four-second idle runs on the native display clock. The shoulders stay planted. The neck glances sideways and leans, the umbrella and crest respond with a short lag, and both parts of each blinking eye close together. The sun's shades and the snowman's coal stay rigid. The studio glimmer movie includes a score reflection near the two-second mark.

## City medallions

`island_guides.py` measures the island width, silhouette, clear sky and sun or cloud contours where present. An artist marks rooflines in the 310-point view and estimates the hidden depths. The script inverts the perspective projection at each depth to build a local street plan. It uses the waterline and the width of the visible shore to set the plinth. The guide contains a front, side, back and three-quarter construction view before any mesh is built. The Blender script reads the fit from those views.

`diorama.py` supplies the solids, bevels and curved profiles. `town.py` builds land, water, bridges, skyline, pines and weather in that coordinate system. `cities_north.py` and `cities_south.py` add the individual landmarks. Each island has a complete back. Hidden streets, backs of buildings and the far side of the terrain are interpretations. This is a miniature of the supplied artwork. Its weather and layout are illustrative.

The shape budget goes to silhouettes, open spaces and parallax, including the spokes of the observation wheels and New Orleans balcony rails. `city_paint.py` bakes repeating window grids, snow gullies, wet brick and shallow-water caustics into shared charts. The miniature glass, sunset reflections and wet streets are shaded approximations. They need no separate reflection pass. Each city uses one indexed draw with two 512² ASTC mip chains. Tiny solid flakes and drops fold away at both ends of a fall. Their per-vertex offsets fit into the unused color bytes. The material uses the same reduced-motion clock as the joints and the score glint.

For a single city, run `tool/cast/build.sh seattleIsland`. The comparison uses that plate's camera. The turntable keeps its elevation and leaves side clearance for the widest islands. The local outputs are `CAST_MEDIA/turnaround/<model>-guide.png`, `CAST_MEDIA/turnaround/<model>.png`, and `pair.png`, `turntable.mp4` and `glimmer.mp4` in `CAST_MEDIA/<model>/`. Only the model package and the static fallback ship.

## Measured size

The mascot has 15,833 welded points, 20,364 split vertices, **27,970 triangles**, 59 joints, four facial shapes and one material with two 1024² textures. Its 4,930,996 decoded bytes pack into 1,206,833 bytes. The 39,922-byte fallback brings that to **1,246,755 asset bytes**. After upload the display loop keeps the bind hierarchy and contact points. It releases the CPU copies of the 48-byte vertices, 16-bit indices and four position targets, saving 2,122,764 bytes.

Each weather model uses one material with two 512² ASTC mip chains. All five add **1,823,346 bytes** including the stills. The shared snow gauge has 11,930 welded points, 16,738 split vertices and 25 joints. Its 1,646,736 decoded bytes include an independently moving cap and eleven clumps of powder. Removing the smaller ruler from the mascot saves 4,332 packed bytes. Adding the sockets and cap rig costs 10,290. The net asset change is **+5,958 bytes**. A clean local rebuild in a separate directory reproduced both models and both unchanged fallback files byte for byte. All figures exclude code, shaders and store packaging.

| Model | Triangles | Model bytes | WebP bytes |
|---|---:|---:|---:|
| snowGauge | 23,084 | 471,970 | 62,342 |
| rainGauge | 18,784 | 276,114 | 45,396 |
| heatGauge | 13,244 | 188,165 | 26,434 |
| coldGauge | 15,984 | 372,606 | 46,304 |
| lightning | 16,572 | 299,177 | 34,838 |

The busts add **3,077,645 bytes** including the eight transparent WebPs. Each uses a single material with two 512² ASTC mip chains. The mascot, gauges and busts total **6,147,746 asset bytes**.

| Model | Triangles | Model bytes | WebP bytes |
|---|---:|---:|---:|
| bearAvatar | 23,528 | 342,751 | 29,444 |
| boltAvatar | 18,008 | 292,091 | 28,596 |
| cactusAvatar | 18,100 | 319,173 | 28,052 |
| dropAvatar | 24,695 | 438,258 | 26,610 |
| penguinAvatar | 19,856 | 313,558 | 27,218 |
| snowmanAvatar | 13,970 | 356,333 | 33,718 |
| sunAvatar | 18,800 | 276,784 | 35,696 |
| yetiAvatar | 28,478 | 493,489 | 35,874 |

The eight city islands add **6,930,481 bytes** with their fallbacks. The largest geometry is Miami. The largest compressed model is Seattle.

| Model | Triangles | Model bytes | WebP bytes |
|---|---:|---:|---:|
| buffaloIsland | 28,357 | 817,932 | 80,342 |
| chicagoIsland | 24,538 | 707,225 | 67,632 |
| denverIsland | 27,206 | 829,137 | 76,062 |
| miamiIsland | 28,994 | 820,550 | 70,256 |
| nolaIsland | 27,582 | 734,871 | 93,062 |
| phoenixIsland | 25,734 | 764,416 | 53,478 |
| sanantonioIsland | 26,832 | 804,290 | 63,848 |
| seattleIsland | 28,006 | 875,610 | 71,770 |

The 22 packages and their transparent WebPs total **13,078,227 bytes (12.47 MiB)** before store packaging. The measured source files exclude the renderer, documentation and local gallery. Runtime loading is by requested model.

[Blender's license](https://www.blender.org/about/license/) permits commercial use of the resulting artwork. The Blender-dependent script carries a GPL-3.0-or-later notice. The asset pipeline assumes the project's rights to use the supplied images. No licensed third-party reconstruction model is required.
