# Lighting and detail

Each row compares two consecutive shader treatments on the iPhone 18 Pro simulator. The camera pose, UTC illumination, weather, motion time and layer switches stay fixed within a row. Select a frame to inspect its full 1206 × 2622 pixels. These are JPEGs of the ungraded simulator output. Later changes accumulate in the [eight NASA comparisons](../compare/contact-sheet.jpg).

The [capture script](../../../tool/capture-look.sh) lists every pose and switch. From `app/` run `tool/capture-look.sh "$SIM" 06-twilight` for one view or omit the name to make the entire set in an ignored directory. It captures whichever build is installed. The left side of each row uses the preceding build.

## 06 · Twilight

In [ISS twilight](../../reference/06-iss-twilight.jpg) and the [orbital sunset](../../reference/07-iss-limb.jpg), the brightest warm accents sit on high cloud and at the horizon. Direct light follows the curved atmospheric path to cloud tops at 4–13 km. At those heights the geometric horizon falls 2.0–3.7° below horizontal. The extra warm scattering term has a **4.36° width at half maximum**, down from 10.82°, and fades with optical depth toward the center of the disc. The full twilight transition includes other sources of light. Surface lights reach full intensity at civil dusk.

| View | Before | After |
| --- | --- | --- |
| Equinox, 1.05× | [![Before Equinox, 1.05×](06-twilight-a.jpg)](06-twilight-a.jpg) | [![After Equinox, 1.05×](06-twilight-b.jpg)](06-twilight-b.jpg) |
| Pacific dawn, 6.35× | [![Before Pacific dawn, 6.35×](06-cloudtops-a.jpg)](06-cloudtops-a.jpg) | [![After Pacific dawn, 6.35×](06-cloudtops-b.jpg)](06-cloudtops-b.jpg) |

## 07 · Cloud detail

[Blue Marble](../../reference/01-blue-marble.jpg) shows broken fronts at orbit. The [ISS deck](../../reference/04-iss-clouds.jpg) has low-contrast interiors with filaments and small bright tops. The upload kernel separates local and broad contrast before mip generation. A gentler shoulder preserves differences within cold fronts. Two filtered scales of a wrapping cellular texture travel with the upper shell. Sampling toward the sun gives the smaller ridges directional shading. Ground shadows, independent shell heights and drift remain active.

Satellite observations determine coverage. The subpixel structure is synthesized and cannot resolve individual observed clouds below the source map's resolution. The regenerated 1024² texture also modulates sea roughness. Its JPEG uses 568,345 bytes, down from 594,152.

| View | Before | After |
| --- | --- | --- |
| Americas, 0.90× | [![Before Americas, 0.90×](07-orbit-a.jpg)](07-orbit-a.jpg) | [![After Americas, 0.90×](07-orbit-b.jpg)](07-orbit-b.jpg) |
| Pacific front, 6.33× | [![Before Pacific front, 6.33×](07-clouds-a.jpg)](07-clouds-a.jpg) | [![After Pacific front, 6.33×](07-clouds-b.jpg)](07-clouds-b.jpg) |
| Gulf and City bars, 4.97× | [![Before Gulf and City bars, 4.97×](07-gulf-a.jpg)](07-gulf-a.jpg) | [![After Gulf and City bars, 4.97×](07-gulf-b.jpg)](07-gulf-b.jpg) |
