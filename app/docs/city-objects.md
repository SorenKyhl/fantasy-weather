# One object per city

Each of the 72 cities has a toy with a distinct silhouette, at most three pigments and a small movement. The body and visible details are 3D. The 216 list pictures use transparent Metal renders of the bundled models. There is no island, stand, background or text on the object.

**Try it on the globe.** In the game open **League → Settings → Look development controls → Layers → Camera → Preview a city**. The first 16 belong to the two sample teams. Scroll to the end to see Cincinnati’s flying pig. Pan and tap a bar while the toy is visible. The sample moves toward the upper left as the camera approaches, leaving the selected bar in view. This placement applies only to the preview. The game controls its own slots.

## Flutter

Use the same stable city ID as `setBarValues`. The lookup returns null for an unknown city. Each row uses an image so lists need no extra platform views. The preview lives in **Look development controls → Layers → Camera → Preview a city**.

```dart
final model = CastModel.forCity('new-orleans');
if (model != null) {
  final thumbnail = Image.asset(model.art(points: 44),
      width: 44, height: 44, excludeFromSemantics: true);
  await controller.cast.prepare(model);
  await controller.cast.place(
    slot: 'city',
    model: model,
    anchor: const CastAnchor.card(x: .5, y: .42, height: 126),
  );
  // When leaving this screen
  await controller.cast.clear(slot: 'city');
}
```

The `art` method chooses a plate for up to 28, up to 44 or over 44 logical points. They ship at 3×, respectively 84, 132 and 288 pixels. Use the row name for accessibility. A standalone image needs a semantic label instead. The 96 pt render also matches the still fallback when the device is under thermal pressure or the optional pipeline is unavailable. Reduce Motion keeps a fixed 3D pose.

## Build and review

Run `tool/cast/build.sh league` for the first two teams, `tool/cast/build.sh cities` for the registry or `tool/cast/build.sh cityBuffalo` for one. The builder uses Blender, Swift, Metal, Python with NumPy and Pillow, and the same GLB and ASTC packer as the mascot. It reads no external art. Editable Blender files and the high-resolution render intermediates stay in `.cache/cast/city-objects/`.

The [model registry](../tool/cast/city_catalog.py) is ordered like `globeCities`. After changing a subject, run `python3 tool/cast/city_catalog.py --sync` to refresh the Swift and Dart cases, the gallery index and the inventory below. The package contains one mesh, named joints, a vertex cavity bake and two 128² ASTC mip chains. Pigments come from the D1 palette. The Blender builder precomputes the exposure for the globe’s ACES curve. Moving studio reflections, sky fill, local city lights and the sun act on the surfaces in Metal.

[The studio](../tool/cast/Studio.swift) reads depth to separate solids from clear pixels. A 1152 px render supplies coverage for the edges of each smaller silhouette. [The row builder](../tool/cast/build_cities.py) checks clipping and lossless alpha. It decodes the finished WebPs for `media/cast/city-objects/proof.png` and the transparent 1× PNGs under `28/`, `44/` and `96/`. The media root is described [here](captures/README.md#media-folder).

After the full build, run [`python3 tool/cast/review_cities.py`](../tool/cast/review_cities.py) with FFmpeg available. It produces the 48-second `idles.mp4` in the same folder, eight groups of nine in roster order. The studio renders 360 frames per model at 60 fps and checks a separate endpoint against the first frame pixel for pixel. It also checks for motion, blank frames and cropped edges. The frame rate here describes the offline render. Device frame times require a separate run.

Open `/#cities` in the local gallery to play the loop and expand the alphabetical size comparisons. The 18 strips in `rows/` each show four cities at 96, 44 and 28 points. The tables use the original 3× assets at 280 CSS pixels across. Only the models and transparent WebPs ship with the app.

## Motion and small sizes

All 72 move gently on the same six-second display clock. The 54 with moving parts also have individual gestures. Boston lifts its claws in turn, the bridge span rises in Sacramento, and Tulsa’s pump rod stays upright as the walking beam tilts. The baked list art holds a neutral pose. The app loads a mesh only when a screen requests it.

The 28 pt review led to thicker tower legs, a wider trumpet throat, extra clearance around deep models and a broader crest on the St. Louis arch. The plate builder measures the rendered silhouette before cropping. The [catalog test](../tool/city-objects.test.mjs) checks scorer IDs, Swift cases, the inventory and all assets. Flutter checks the last selection at 320 × 568. The native suite opens every package, verifies pigment and triangle limits, and checks the loop boundary, Reduce Motion and every moving joint separately.

The six-second motion review caught an error invisible in the stills. Oklahoma City’s funnel turned end over end, and the record highlights on Memphis could leave the disc. Tilted joints now carry their authoring axes in the glTF node’s optional `extras.motionBasis`. The loader checks the nine numbers for a right-handed orthonormal basis. The [pose evaluator](../ios/Runner/CastPose.swift) turns, scales and translates along those axes around the bind pivot. A regression test follows the funnel, record, propeller, camera reel, lens and trumpet keys through a complete cycle.

## Inventory

The first eight subjects come from the approved D1 reference sheet. Other subject choices are proposals for art review.

| City | City ID | Toy | Basis |
|---|---|---|---|
| Buffalo | `buffalo` | Bison with a snowy hump | D1 reference |
| Seattle | `seattle` | Space Needle | D1 reference |
| Phoenix | `phoenix` | Flowering saguaro | D1 reference |
| San Antonio | `san-antonio` | Starred cowboy boot | D1 reference |
| Miami | `miami` | Bent palm | D1 reference |
| Denver | `denver` | Three snowcapped peaks | D1 reference |
| Chicago | `chicago` | Twin-antenna tower | D1 reference |
| New Orleans | `new-orleans` | Brass trumpet | D1 reference |
| Portland | `portland` | Rose | proposal |
| Orlando | `orlando` | Orange | proposal |
| Cleveland | `cleveland` | Electric guitar | proposal |
| Reno | `reno` | Die | proposal |
| Kansas City | `kansas-city` | Fountain | proposal |
| Sioux Falls | `sioux-falls` | Split waterfall | proposal |
| Bangor | `bangor` | Lumberjack axe | proposal |
| Los Angeles | `los-angeles` | Movie camera | proposal |
| Boston | `boston` | Lobster | proposal |
| Minneapolis | `minneapolis` | Snowflake mitten | proposal |
| Salt Lake City | `salt-lake-city` | Beehive | proposal |
| Atlanta | `atlanta` | Peach | proposal |
| Fargo | `fargo` | Fleece trapper hat | proposal |
| Las Vegas | `las-vegas` | Slot machine | proposal |
| Pittsburgh | `pittsburgh` | Steelworker’s hard hat | proposal |
| San Francisco | `san-francisco` | Cable car | proposal |
| Detroit | `detroit` | Motor City sedan | proposal |
| Nashville | `nashville` | Stage microphone | proposal |
| Boise | `boise` | Baked potato | proposal |
| Albuquerque | `albuquerque` | Hot air balloon | proposal |
| New York | `new-york` | Liberty torch | proposal |
| Raleigh | `raleigh` | Acorn | proposal |
| Houston | `houston` | Space shuttle | proposal |
| Billings | `billings` | Cowboy hat | proposal |
| Omaha | `omaha` | T-bone steak | proposal |
| Spokane | `spokane` | Lilac spray | proposal |
| Tampa | `tampa` | Bay sloop | proposal |
| El Paso | `el-paso` | Chile pepper | proposal |
| Milwaukee | `milwaukee` | Cheese wedge | proposal |
| Philadelphia | `philadelphia` | Liberty Bell | proposal |
| Dallas | `dallas` | Lone star | proposal |
| San Diego | `san-diego` | Striped surfboard | proposal |
| Burlington | `burlington` | Maple leaf | proposal |
| Jackson | `jackson` | Ski goggles | proposal |
| Charleston | `charleston` | Pineapple | proposal |
| St. Louis | `st-louis` | Gateway Arch | proposal |
| Syracuse | `syracuse` | Snowplow | proposal |
| Rochester | `rochester` | Film camera | proposal |
| Erie | `erie` | Striped lighthouse | proposal |
| Duluth | `duluth` | Ore freighter | proposal |
| Indianapolis | `indianapolis` | Checkered flag | proposal |
| Columbus | `columbus` | Buckeye in its husk | proposal |
| Washington | `washington` | Capitol dome | proposal |
| Caribou | `caribou` | Caribou | proposal |
| Charlotte | `charlotte` | Jeweled crown | proposal |
| Memphis | `memphis` | Blues record | proposal |
| Jacksonville | `jacksonville` | Big cat paw | proposal |
| Mobile | `mobile` | Carnival mask | proposal |
| Austin | `austin` | Bat | proposal |
| Oklahoma City | `oklahoma-city` | Tornado | proposal |
| Tucson | `tucson` | Desert sun | proposal |
| Sacramento | `sacramento` | Tower Bridge | proposal |
| Anchorage | `anchorage` | Bush plane | proposal |
| Fairbanks | `fairbanks` | Snow crystal | proposal |
| Juneau | `juneau` | Humpback whale | proposal |
| Honolulu | `honolulu` | Hibiscus | proposal |
| Savannah | `savannah` | Magnolia blossom | proposal |
| Richmond | `richmond` | Cardinal | proposal |
| Birmingham | `birmingham` | Steel anvil | proposal |
| Tulsa | `tulsa` | Pumpjack | proposal |
| Madison | `madison` | Dairy barn | proposal |
| Des Moines | `des-moines` | Sweet corn | proposal |
| Louisville | `louisville` | Horseshoe | proposal |
| Cincinnati | `cincinnati` | Flying pig | proposal |
<!-- End city list -->
