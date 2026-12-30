# One object per city

Each city gets a toy with a distinct silhouette, a maximum of three pigments and a small movement. The body and all visible details are 3D. The list pictures use transparent Metal renders of the bundled models. There is no island, stand, background or text on the object.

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

The [model registry](../tool/cast/city_catalog.py) is ordered like `globeCities`. After adding a shape, run `python3 tool/cast/city_catalog.py --sync` to refresh the Swift and Dart cases and the inventory below. The package contains one mesh, named joints, a vertex cavity bake and two 128² ASTC mip chains. Pigments come from the D1 palette. The Blender builder precomputes the exposure for the globe’s ACES curve. Moving studio reflections, sky fill, local city lights and the sun act on the surfaces in Metal.

[The studio](../tool/cast/Studio.swift) reads depth to separate solids from clear pixels. A 1152 px render supplies coverage for the edges of each smaller silhouette. [The row builder](../tool/cast/build_cities.py) checks clipping and lossless alpha. It decodes the finished WebPs for `media/cast/city-objects/proof.png` and the transparent 1× PNGs under `28/`, `44/` and `96/`. The media root is described [here](captures/README.md#media-folder).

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
<!-- End city list -->
