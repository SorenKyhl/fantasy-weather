# Lighting and detail

Each row compares two shader treatments on the iPhone 18 Pro simulator. The camera pose, UTC illumination, weather, motion time and layer switches stay fixed within a row. Select a frame to inspect its full 1206 × 2622 pixels. These are JPEGs of the ungraded simulator output. Later changes accumulate in the [eight NASA comparisons](../compare/contact-sheet.jpg).

The [capture script](../../../tool/capture-look.sh) lists every pose and switch. From `app/` run `tool/capture-look.sh "$SIM" 06-twilight` for one view or omit the name to make the entire set in an ignored directory. It captures whichever build is installed.

## 06 · Twilight

In [ISS twilight](../../reference/06-iss-twilight.jpg) and the [orbital sunset](../../reference/07-iss-limb.jpg), the brightest warm accents sit on high cloud and at the horizon. Direct light follows the curved atmospheric path to cloud tops at 4–13 km. At those heights the geometric horizon falls 2.0–3.7° below horizontal. The extra warm scattering term has a **4.36° width at half maximum**, down from 10.82°, and fades with optical depth toward the center of the disc. The full twilight transition includes other sources of light. Surface lights reach full intensity at civil dusk.

| View | Before | After |
| --- | --- | --- |
| Equinox, 1.05× | [![Before Equinox, 1.05×](06-twilight-a.jpg)](06-twilight-a.jpg) | [![After Equinox, 1.05×](06-twilight-b.jpg)](06-twilight-b.jpg) |
| Pacific dawn, 6.35× | [![Before Pacific dawn, 6.35×](06-cloudtops-a.jpg)](06-cloudtops-a.jpg) | [![After Pacific dawn, 6.35×](06-cloudtops-b.jpg)](06-cloudtops-b.jpg) |

The first two rows compare the original treatment with `8a992ae` after all six changes. The first narrow band had a colored stripe and two orange marks on the Pacific limb. The next two pairs isolate that correction with the cloud shader held fixed. Warm forward scattering now follows the view toward the sun. A broad, monotonic skylight gradient replaces the warm surface stripe. The sun still colors elevated cloud edges.

| View | Before | After |
| --- | --- | --- |
| Clear Pacific, 1.05× | [![Stripe and ticks](06-falloff-a.jpg)](06-falloff-a.jpg) | [![Continuous transition](06-falloff-b.jpg)](06-falloff-b.jpg) |
| Cloudy Pacific, 6.35× | [![Orange limb at sunrise](06-close-a.jpg)](06-close-a.jpg) | [![Light on cloud crests](06-close-b.jpg)](06-close-b.jpg) |

Run `python3 tool/check-twilight.py "$SIM"` with Pillow and NumPy. This measures raw simulator PNGs with clouds, glint, city lights and weather overlays off. In a 54-row transect across the Pacific from night into day, the [initial red channel](06-falloff-a.json) fell by 7.0, 7.0 and 13.7 levels after a local peak at 1.05×, 2.70× and 6.35×. The [new red channel](06-falloff-b.json) had zero reversal in each test. The maximum red excess over green in the two limb crops dropped from 48 levels to 1 on the 8-bit scale.

A [repeat on the rebuilt app](06-final.json) retained zero red reversal at all three magnifications. The largest adjacent luma step was 0.928 levels. With the clouds, lights and glint back on, the [full Pacific view](06-twilight-b.jpg) shows no orange marks where the terminator crosses the rim.

The final quality controls were checked with the same frames. The native output repeated those numbers. The [2× rendering test](06-efficient.json) also measured zero red reversal at every zoom and a maximum red minus green of zero on the sampled limb. The [check](../../../tool/check-twilight.py) accepts `--efficient` to repeat at 2×.

## 07 · Cloud detail

[Blue Marble](../../reference/01-blue-marble.jpg) shows broken fronts at orbit. The [ISS deck](../../reference/04-iss-clouds.jpg) has low-contrast interiors with filaments and small bright tops. The upload kernel separates local and broad contrast before mip generation. A gentler shoulder preserves differences within cold fronts. Two filtered scales of a wrapping cellular texture travel with the upper shell. Sampling toward the sun gives the smaller ridges directional shading. Ground shadows, independent shell heights and drift remain active.

Satellite observations determine coverage. The subpixel structure is synthesized and cannot resolve individual observed clouds below the source map's resolution. The regenerated 1024² texture also modulates sea roughness. Its JPEG uses 568,345 bytes, down from 594,152.

| View | Before | After |
| --- | --- | --- |
| Americas, 0.90× | [![Before Americas, 0.90×](07-orbit-a.jpg)](07-orbit-a.jpg) | [![After Americas, 0.90×](07-orbit-b.jpg)](07-orbit-b.jpg) |
| Pacific front, 6.33× | [![Before Pacific front, 6.33×](07-clouds-a.jpg)](07-clouds-a.jpg) | [![After Pacific front, 6.33×](07-clouds-b.jpg)](07-clouds-b.jpg) |
| Gulf and City bars, 4.97× | [![Before Gulf and City bars, 4.97×](07-gulf-a.jpg)](07-gulf-a.jpg) | [![After Gulf and City bars, 4.97×](07-gulf-b.jpg)](07-gulf-b.jpg) |

## 08 · Ocean reflection

The [ISS photo](../../reference/05-iss-glint.jpg) shows a broad, pale path between cloud banks. An anisotropic Beckmann distribution now carries most of the reflection with a narrower GGX component for fine highlights. The sun, view direction, water Fresnel and the roughness of the wave facets set its shape. The wave pattern is procedural. The sky reflection and underlying ocean are less saturated.

Across the South Pacific image the reflection grew from **327 to 420 pixels** at half height above the local background. The peak fell from 230 to 188 on an 8-bit scale. This measurement uses the 30th percentile of display luma per column over rows 1856–1895, columns 120–1029, with the 5th percentile as background. In a separate clear-water check at 5° N, 125° W, 1.25×, advancing UTC on March 19 from 20:20 to 21:45 moved the center of the bright patch from x = 607 to 467 while the camera stayed fixed.

| View | Before | After |
| --- | --- | --- |
| Eastern Pacific, 1.25× | [![Before Eastern Pacific, 1.25×](08-ocean-a.jpg)](08-ocean-a.jpg) | [![After Eastern Pacific, 1.25×](08-ocean-b.jpg)](08-ocean-b.jpg) |
| South Pacific, 4.35× | [![Before South Pacific, 4.35×](08-glint-a.jpg)](08-glint-a.jpg) | [![After South Pacific, 4.35×](08-glint-b.jpg)](08-glint-b.jpg) |

## 09 · Land detail

In [Blue Marble](../../reference/01-blue-marble.jpg), the basins, snow and changes in vegetation carry much of the detail. The coarse elevation map now contributes less at high zoom and in low light. At 6× its slope multiplier is 0.14–0.47, down from 0.43–1.20. The close-up tiles retain more local contrast through downsampling and JPEG encoding. The shader blends in a bounded luminance difference with the high-resolution page as it arrives. It also accounts for black water in mixed shoreline pixels. There is no artificial terrain noise or extra texture lookup.

In the southwest scene, mean two-axis luma gradient rose from **5.55 to 8.63** while mean luma stayed near 128 (8-bit color, 600 × 300 crop at x = 300, y = 1145, forward differences). With terrain relief switched off in the new version the median absolute change across the central land was only 1.14 luma codes. The 63 day tiles cost an additional 1.58 MiB compressed with the same six-slot GPU cache. The night images are unchanged.

| View | Before | After |
| --- | --- | --- |
| Southwest, 6.28× | [![Before Southwest, 6.28×](09-land-a.jpg)](09-land-a.jpg) | [![After Southwest, 6.28×](09-land-b.jpg)](09-land-b.jpg) |
| Low sun over Utah, 5.9× | [![Before Low sun over Utah, 5.9×](09-terrain-a.jpg)](09-terrain-a.jpg) | [![After Low sun over Utah, 5.9×](09-terrain-b.jpg)](09-terrain-b.jpg) |
| Alps and Mediterranean, 5.8× | [![Before Alps and Mediterranean, 5.8×](09-alps-a.jpg)](09-alps-a.jpg) | [![After Alps and Mediterranean, 5.8×](09-alps-b.jpg)](09-alps-b.jpg) |

## 10 · Night limb

The dark edge of [Black Marble](../../reference/02-black-marble.jpg) is barely visible next to the sunlit crescent. A thin, cool airglow layer follows the tangent rays around the curved Earth. Its modeled height is compressed to keep the line close to the surface. A faint inner shoulder and pixel filtering prevent a detached ring. Its width at half peak is **2 display pixels** at the west edge of the Europe view and **8 pixels** at the center of the tilted horizon. Turn off Blue limb glow in Layers to remove it.

The nearly backlit pose also exposed a pink patch in space at the right edge. Switching off water isolated the cause. Reflection and glint bloom now fade as the visible surface shrinks below a pixel. In the crescent view the number of pixels with red exceeding green by more than 16 codes in the 60 × 126 patch at x = 1080, y = 1250 fell from 1,738 to 164. The warm light inside the blue line remains.

| View | Before | After |
| --- | --- | --- |
| Americas, 0.87× | [![Before Americas, 0.87×](10-crescent-a.jpg)](10-crescent-a.jpg) | [![After Americas, 0.87×](10-crescent-b.jpg)](10-crescent-b.jpg) |
| Europe, 1.03× | [![Before Europe, 1.03×](10-orbit-a.jpg)](10-orbit-a.jpg) | [![After Europe, 1.03×](10-orbit-b.jpg)](10-orbit-b.jpg) |
| Northern horizon, 6.22× | [![Before Northern horizon, 6.22×](10-atmosphere-a.jpg)](10-atmosphere-a.jpg) | [![After Northern horizon, 6.22×](10-atmosphere-b.jpg)](10-atmosphere-b.jpg) |

## 11 · City light bloom

The [night photograph](../../reference/03-iss-night.jpg) has dark space between amber roads, even close to a bright core. Between 1.35× and 5.35×, a smooth curve raises the threshold for light entering the bloom buffer from 0 to 0.41 of the Black Marble sample. A gentler exposure for resolved sources reveals variation inside dense cities. The cap, glint and flash contributions use their own emission values.

On the Gulf Coast, pixels above 170 in display luma fell from **9.68% to 3.17%** of a 400 × 290 land crop at x = 280, y = 1000, between the columns. The two whole-globe checks were pixel-identical before and after below the simulator cutout (Americas 0.87× and Pacific 1.05×). The source is still a historical, finite-resolution light map. The brightest urban centers can merge, especially along the Nile.

| View | Before | After |
| --- | --- | --- |
| Gulf Coast with City bars, 4.97× | [![Before Gulf Coast with City bars, 4.97×](11-gulf-a.jpg)](11-gulf-a.jpg) | [![After Gulf Coast with City bars, 4.97×](11-gulf-b.jpg)](11-gulf-b.jpg) |
| European cities, 6.24× | [![Before European cities, 6.24×](11-cities-a.jpg)](11-cities-a.jpg) | [![After European cities, 6.24×](11-cities-b.jpg)](11-cities-b.jpg) |
| Eastern Mediterranean, 6.35× | [![Before Eastern Mediterranean, 6.35×](11-lights-a.jpg)](11-lights-a.jpg) | [![After Eastern Mediterranean, 6.35×](11-lights-b.jpg)](11-lights-b.jpg) |
