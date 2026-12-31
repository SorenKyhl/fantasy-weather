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

Open `/#cities` in the local gallery to play the loop and expand the alphabetical size comparisons. The 18 strips in `rows/` each show four cities at 96, 44 and 28 points. The tables use the original 3× assets at 280 CSS pixels across. Open `/#cheyenne` to play the bronco on its own and compare it with Billings and Louisville at the same three sizes. Only the models and transparent WebPs ship with the app.

## Motion and small sizes

All 72 move gently on the same six-second display clock. The 55 with moving parts also have individual gestures. Boston lifts its claws in turn, the bridge span rises in Sacramento, and Tulsa’s pump rod stays upright as the walking beam tilts. The baked list art holds a neutral pose. The app loads a mesh only when a screen requests it.

Cheyenne’s coral bronco rocks forward, nods and flicks its tail. Four staggered white hooves keep the kick readable at 28 pt. Its arched neck and curled tail distinguish it from Billings’ gold hat and Louisville’s horseshoe. It takes the old Wyoming slot without changing the other cities or their order.

The 28 pt review led to thicker tower legs, a wider trumpet throat, extra clearance around deep models and a broader crest on the St. Louis arch. The plate builder measures the rendered silhouette before cropping. The [catalog test](../tool/city-objects.test.mjs) checks scorer IDs, Swift cases, the inventory and all assets. Flutter checks the last selection at 320 × 568. The native suite opens every package, verifies pigment and triangle limits, and checks the loop boundary, Reduce Motion and every moving joint separately.

The six-second motion review caught an error invisible in the stills. Oklahoma City’s funnel turned end over end, and the record highlights on Memphis could leave the disc. Tilted joints now carry their authoring axes in the glTF node’s optional `extras.motionBasis`. The loader checks the nine numbers for a right-handed orthonormal basis. The [pose evaluator](../ios/Runner/CastPose.swift) turns, scales and translates along those axes around the bind pivot. A regression test follows the funnel, record, propeller, camera reel, lens and trumpet keys through a complete cycle.

## Inventory

The first eight subjects come from the approved D1 reference sheet. Michael accepted the remaining 64 subjects on December 30, 2026.

| City | City ID | Toy | Status |
|---|---|---|---|
| Buffalo | `buffalo` | Bison with a snowy hump | D1 reference |
| Seattle | `seattle` | Space Needle | D1 reference |
| Phoenix | `phoenix` | Flowering saguaro | D1 reference |
| San Antonio | `san-antonio` | Starred cowboy boot | D1 reference |
| Miami | `miami` | Bent palm | D1 reference |
| Denver | `denver` | Three snowcapped peaks | D1 reference |
| Chicago | `chicago` | Twin-antenna tower | D1 reference |
| New Orleans | `new-orleans` | Brass trumpet | D1 reference |
| Portland | `portland` | Rose | accepted |
| Orlando | `orlando` | Orange | accepted |
| Cleveland | `cleveland` | Electric guitar | accepted |
| Reno | `reno` | Die | accepted |
| Kansas City | `kansas-city` | Fountain | accepted |
| Sioux Falls | `sioux-falls` | Split waterfall | accepted |
| Bangor | `bangor` | Lumberjack axe | accepted |
| Los Angeles | `los-angeles` | Movie camera | accepted |
| Boston | `boston` | Lobster | accepted |
| Minneapolis | `minneapolis` | Snowflake mitten | accepted |
| Salt Lake City | `salt-lake-city` | Beehive | accepted |
| Atlanta | `atlanta` | Peach | accepted |
| Fargo | `fargo` | Fleece trapper hat | accepted |
| Las Vegas | `las-vegas` | Slot machine | accepted |
| Pittsburgh | `pittsburgh` | Steelworker’s hard hat | accepted |
| San Francisco | `san-francisco` | Cable car | accepted |
| Detroit | `detroit` | Motor City sedan | accepted |
| Nashville | `nashville` | Stage microphone | accepted |
| Boise | `boise` | Baked potato | accepted |
| Albuquerque | `albuquerque` | Hot air balloon | accepted |
| New York | `new-york` | Liberty torch | accepted |
| Raleigh | `raleigh` | Acorn | accepted |
| Houston | `houston` | Space shuttle | accepted |
| Billings | `billings` | Cowboy hat | accepted |
| Omaha | `omaha` | T-bone steak | accepted |
| Spokane | `spokane` | Lilac spray | accepted |
| Tampa | `tampa` | Bay sloop | accepted |
| El Paso | `el-paso` | Chile pepper | accepted |
| Milwaukee | `milwaukee` | Cheese wedge | accepted |
| Philadelphia | `philadelphia` | Liberty Bell | accepted |
| Dallas | `dallas` | Lone star | accepted |
| San Diego | `san-diego` | Striped surfboard | accepted |
| Burlington | `burlington` | Maple leaf | accepted |
| Cheyenne | `cheyenne` | Bucking bronco | accepted |
| Charleston | `charleston` | Pineapple | accepted |
| St. Louis | `st-louis` | Gateway Arch | accepted |
| Syracuse | `syracuse` | Snowplow | accepted |
| Rochester | `rochester` | Film camera | accepted |
| Erie | `erie` | Striped lighthouse | accepted |
| Duluth | `duluth` | Ore freighter | accepted |
| Indianapolis | `indianapolis` | Checkered flag | accepted |
| Columbus | `columbus` | Buckeye in its husk | accepted |
| Washington | `washington` | Capitol dome | accepted |
| Caribou | `caribou` | Caribou | accepted |
| Charlotte | `charlotte` | Jeweled crown | accepted |
| Memphis | `memphis` | Blues record | accepted |
| Jacksonville | `jacksonville` | Big cat paw | accepted |
| Mobile | `mobile` | Carnival mask | accepted |
| Austin | `austin` | Bat | accepted |
| Oklahoma City | `oklahoma-city` | Tornado | accepted |
| Tucson | `tucson` | Desert sun | accepted |
| Sacramento | `sacramento` | Tower Bridge | accepted |
| Anchorage | `anchorage` | Bush plane | accepted |
| Fairbanks | `fairbanks` | Snow crystal | accepted |
| Juneau | `juneau` | Humpback whale | accepted |
| Honolulu | `honolulu` | Hibiscus | accepted |
| Savannah | `savannah` | Magnolia blossom | accepted |
| Richmond | `richmond` | Cardinal | accepted |
| Birmingham | `birmingham` | Steel anvil | accepted |
| Tulsa | `tulsa` | Pumpjack | accepted |
| Madison | `madison` | Dairy barn | accepted |
| Des Moines | `des-moines` | Sweet corn | accepted |
| Louisville | `louisville` | Horseshoe | accepted |
| Cincinnati | `cincinnati` | Flying pig | accepted |
<!-- End city list -->
