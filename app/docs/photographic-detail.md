# Matching the view from orbit

Each pair in the [media folder](captures/README.md#media-folder) under `globe/polish/` uses one camera, a fixed UTC sun, a 0.30 s animation phase and the bundled weather. The simulator is an iPhone 18 Pro at 1206 × 2622. The `a` images have the named effect disabled. The `b` images have it enabled. Tap the images under **A/B** in the gallery to open the full frames.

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
