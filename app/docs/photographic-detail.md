# Matching the view from orbit

Each pair in the [media folder](captures/README.md#media-folder) under `globe/polish/` uses one camera, a fixed UTC sun, a 0.30 s animation phase and the bundled weather. The simulator is an iPhone 18 Pro at 1206 × 2622. For lighting and clouds, the `a` images have the named effect disabled and the `b` images have it enabled. Texture pairs compare two builds. The gallery has **A/B** for lighting and clouds, and **Detail** for texture comparisons.

## Cloud tops

Compare [NASA target 04](reference/04-iss-clouds.jpg) with `clouds-shelf` and `clouds-close`. The photograph shows low-contrast striations, brighter leading edges and deeper, cooler valleys. In the original renderer a large swirl of broad ridges filled the screen before the finer structure resolved. A first trial repeated the same pattern more densely, producing ripples at 100×. A second had smoother masses but lost contrast at the crests.

**Layers → Weather → Fine cloud structure** controls the final treatment. NOAA infrared observations still determine where the clouds are. [The offline generator](../tool/cloud-relief.swift) joins irregular rounded cells at four scales, bends them around one another and encodes the heights into a 1024² single-channel tile. Its 451 KiB JPEG adds about 1.33 MiB of uncompressed mipmapped texels. [The renderer](../assets/shaders/Earth.metal) compares each height with another about a kilometre toward the sun. Shadowed slopes pick up a little more blue skylight. Above 13×, a finer field resolves shorter folds. At full zoom the optical cover still tapers to let land and lights show through.

The small details are an illustration of the measured cloud field. They carry no additional forecast information. The tile repeats continuously across longitude and uses gradients in the curved cloud coordinates to select its mip level. Turning off clouds removes the whole contribution. Fine structure can also be disabled while keeping the measured cloud decks and their shadows.

| Matched pair | What to inspect | Mean adjacent brightness difference, before → after |
| --- | --- | ---: |
| `clouds-orbit` | Outline of the main fronts at 0.9× | 4.81 → 4.79 |
| `clouds-shelf` | Smooth bands above the Pacific at 6.33× | 5.75 → 5.53 |
| `clouds-close` | Sunlit crests at 22× | 4.72 → 5.51 |
| `clouds-metro` | Separation between small lobes at 100× | 0.57 → 1.66 |
| `clouds-gulf` | City columns, cloud breaks and shadows at 4.97× | 6.18 → 6.29 |

For this contrast check, take the mean absolute difference of adjacent horizontal and vertical pixels in columns 100–1105 and rows 1000–2259 of the PNGs. Weight the sRGB channels by 0.2126, 0.7152 and 0.0722 on a 0–255 scale. Mean brightness changed by at most 0.52 levels in these crops. A higher number measures local contrast only. The close-up frames and the photograph are the visual checks.

Run `bash tool/capture-polish.sh "$SIM" clouds` from `app/` to regenerate the pairs. The script requires the selected simulator to be booted with the build installed and checks that Metal validation is enabled.

With Metal validation and both quality transitions enabled on the simulator, the 16-second City bars loop submitted all 960 frames. Draw intervals measured 16.667 ms median, 16.778 ms p95 and 17.868 ms maximum. None missed the submission deadline. See `globe/polish/clouds-rehearsal` in the media folder. A separate UIKit tap on Bangor, Back and a 100 pt pan exercised the live layers through the game.

## Twilight and sunset

Compare [06, the day and night boundary](reference/06-iss-twilight.jpg) with `twilight-fresh`, and [07, the blue and amber rim](reference/07-iss-limb.jpg) with `sunset` and `sunset-ridge`. The ISS photos show cloud texture through the warm light and a bright, almost white strip between the warm air and the high blue arc.

**Layers → Earth → Twilight color** adds the last direct light to high cloud crests, with a softer lilac haze over the sunlit side. **Sunset limb** warms a much shorter section of the sight line when looking toward the sun. Both use solar elevation at the point being shaded. The existing scattering calculation supplies the optical depth. The added light is an artistic approximation. It rolls off at grazing angles, on the dark side and toward noon. The sunset treatment ramps in on approach above 1.2× and reaches its full strength at 3.5×. It leaves the color of the upper atmosphere intact.

The first trial filled the entire horizon with orange. Narrowing the sunset by viewing angle and solar elevation, letting brighter cloud tops break it up and brightening the sliver above it brought back the layered horizon. The Atlantic comparison uses the evening side of the orbit at 00:42 UTC on May 24. The dawn view looking north from the Gulf of Alaska shows the effect through heavier cloud. All observations are held fixed for these lighting studies.

| Clear Pacific check | Max brightness step, Full / Efficient | Largest dip in red, Full / Efficient |
| --- | ---: | ---: |
| 1.05× | 0.928 / 0.928 | 0 / 0 |
| 2.70× | 0.715 / 0.715 | 0 / 0 |
| 6.35× | 0.066 / 0.078 | 0.019 / 0.019 |

Run `python3 tool/check-twilight.py "$SIM"`, then repeat with `--efficient`. The test averages 54 rows across the clear Pacific on a 0–255 scale. These six runs showed no brightness step above one level. At the ends of the terminator red exceeded green by at most 5 levels in Full and 4 in Efficient. The guard allows 6. The raw readings are in `globe/polish/twilight-{full,efficient}.json`. Run `bash tool/capture-polish.sh "$SIM" light` to reproduce all five comparisons with the clouds back on, including the entire disc in `twilight-orbit` and the close equatorial pass in `twilight`.

The corresponding 16-second simulator rehearsal submitted all 960 frames, including both quality changes. Median, p95 and longest intervals were 16.667, 16.857 and 17.927 ms. No submissions missed the deadline. The trace is in `globe/polish/light-rehearsal`. A separate UIKit session selected Bangor, went back and dragged Home 100 pt. The simulator runs at 60 Hz. A 120 Hz measurement needs the phone.

## Texture compression

The two 4096 × 2048 global maps now stay compressed on the GPU. In the gallery under **Detail**, switch the same patch of the Bahamas or the Himalayas between the JPEG and ASTC builds. The smaller islands have better-defined edges. Look closely at the fjords and the snow line. Day color and relief were both encoded from the original input rasters.

[The offline compiler](../tool/pack-astc.swift) makes all 13 levels from uncompressed samples. It averages sunlight reflectance in linear space, returns color to sRGB for storage, and keeps the tangent normals and ocean coverage linear. It writes KTX with 4×4 ASTC blocks in the Mac SDK, then applies lossless LZFSE to reduce the repeated blocks over water. [The loader](../ios/Runner/TextureStore.swift) removes only the outer compression on an asset worker and asks MetalKit for private, shader-readable textures. A native test checks both formats, both chains and the absence of the old maps in the bundle.

The 63 local tile pairs still stream into six slots. The network atlas stays writable for incoming tiles. Night lights, ocean depth and cloud detail keep their single-channel textures. A 4×4 ASTC block would cost the same eight bits per pixel as each single-channel map, and larger blocks would blur the faintest lights.

### Source and allocation checks

| Encoding of both maps | File bytes | Measured GPU bytes on Apple M3 Ultra | Day PSNR | Relief PSNR | Water classification changes |
| --- | ---: | ---: | ---: | ---: | ---: |
| JPEG decoded to RGBA8 | 2,907,880 | 90,210,304 | 45.18 dB | 31.52 dB | 42,282 |
| ASTC 8×8, trial | 1,974,239 | 5,603,328 | 34.88 dB | 31.45 dB | 33,204 |
| **ASTC 4×4** | **7,475,897** | **22,380,544** | **47.13 dB** | **39.18 dB** | **1,102** |

The 4×4 option costs 4.36 MiB more in packaged assets and saves 64.69 MiB in GPU allocations on the Mac. The app asset directory totals 25.44 MiB by file length. The 8×8 trial softened the ranges and lost color detail across coasts. The 4×4 version kept small land features and beach boundaries much closer to the source.

The GPU measurement uses the sum of the two actual `MTLTexture.allocatedSize` values after loading, including mips and alignment. This measures the two private GPU textures on the **Mac**. It excludes decode buffers and other resources. The simulator reports zeroes for these columns. On iPhone use `earth_bytes` from matched 100× [metro runs](sharpness.md), which also includes the unchanged light, bathymetry and cloud detail maps and the sun lookup table.

For the source check, decode each base level to 8-bit samples. Compare the three stored channels to the inputs to the offline compiler at the same size, before encoding. PSNR uses the mean squared error across all RGB samples with a peak of 255. Count a water change when the blue relief channel crosses 128 in either direction. The files `globe/polish/astc-mac.txt` and `astc-source.txt` in the media folder hold the readings.

### Repeat the comparisons

Run `bash tool/capture-polish.sh "$SIM" astc-a` with the pre-compression app from `c6022d0` installed, then `bash tool/capture-polish.sh "$SIM" astc-b` with the compressed app. Use the current capture script for both. It checks the assets in the installed app and refuses a mixed bundle. The nine `globe/polish/astc-*-{a,b}.jpg` pairs cover the whole planet, Rockies, Himalayas, Bahamas, Greenland, the matchup, Oregon, New York at night and the 100× San Francisco **offline** fallback. The other [100× study](sharpness.md#two-places-three-zooms) includes streamed ground.

The PNGs matched pixel for pixel on a second 4×4 build with both redundant JPEGs removed. In a central 1036 × 900 crop (x = 85, y = 900), the mean absolute per-channel difference from the old renderer was 0.25 of 255 on Home, 1.27 in the Himalayas and 0.0013 in the New York night study. Individual coastal pixels can change much more. `astc-render.csv` includes the maxima.

The 16-second simulator loop submitted all 960 frames through both quality transitions. Intervals were 16.666 ms median, 16.784 ms p95 and 18.025 ms maximum. The separate 22-second San Francisco metro route submitted all 1,320 frames at 60 Hz. Of 513 page uploads, 512 came from cache and one from the network. The 345 intervals adjacent to an upload measured 16.749 ms p95 with a maximum of 18.169 ms. See `globe/polish/astc-rehearsal` and `astc-metro`. A real UIKit tap opened Bangor, Back returned to Home and a drag moved the map.
