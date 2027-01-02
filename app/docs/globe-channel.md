# Globe channel

Use [GlobeController](../lib/globe/controller.dart) as a Listenable. It owns the platform view's MethodChannel `earth/<viewId>`. All offsets and anchor positions are relative to the platform view. Keep the label stack in the same coordinate space, with any safe area applied to the controls separately.

## Stable city indices

The [catalog](../lib/globe/city.dart) has all 72 scoring stations. Use the backend `city_id` (for example `new-orleans` or `st-louis`) for game data. `cityId(city.name)` maps the sample's display names to these IDs. `globeCityIndex[id]` is the local platform index. It is independent of lineup order and the backend's pool index. `anchor.city.name` works across the full pool.

The [draft](../lib/globe/city.dart) concatenates `myDraft` and `opponentDraft` into `sampleDraft`. The [snapshot](../assets/draft/city-bars.json) contains the same rosters by name and observations from the same scorer. Index identity never changes with visibility, a missing report or a different metric.

| Index | Mine · teal | Index | Opponent · white |
| --- | --- | --- | --- |
| 0 | Buffalo | 8 | Portland |
| 1 | Seattle | 9 | Orlando |
| 2 | Phoenix | 10 | Cleveland |
| 3 | San Antonio | 11 | Reno |
| 4 | Miami | 12 | Kansas City |
| 5 | Denver | 13 | Sioux Falls |
| 6 | Chicago | 14 | Bangor |
| 7 | New Orleans | 15 | Los Angeles |

## Flutter to native

| Method | Argument | Result |
| --- | --- | --- |
| `map` | `{layer, bytes, observed?, encoding?}` | Replace a weather texture after decoding. `observed` is UTC epoch seconds, omitted for samples. On iOS, only prepared radar sends `encoding: "r8_png"` for an 8-bit grayscale 2048 × 1024 PNG. The native replay after GPU recovery retains this field. Other inputs remain unchanged, including the original NOAA color radar PNG when `encoding` is absent. |
| `attach` | `{sample, extraCities}` from `controller.attach` | Appends the other 56 stations once and returns the initial configuration and `rosters`. Views that signal [first presentation](#first-textured-frame) include `firstFrameEvent: true`. The view creation parameters still hold the original 16. |
| `setBarValues` | One full weekly snapshot, below | Applies atomically. Acknowledges acceptance before the animation settles. |
| `mood` | Raw string `"snow"`, `"rain"`, `"heat"`, `"cold"` or null | Stage [welcome weather](#welcome-weather) or clear it. Returns null on acceptance. |
| `focusPair` | Two IDs with scores, metrics, optional rings and destination insets | Enter or retarget the [duel](#two-city-duel). |
| `clearFocus` | null | Return to the previous camera and restore anchors. Safe while already clear. |
| `bars` | `{metric: "rain"/"snow"/"temperature", period: "week"/"season"}` | Changes the comparison without resending the lineup. |
| `rosters` | null | Active indices by team in `controller.rosters`. Initially mine 0–7 and opponent 8–15. `setBarValues` adds a `none` list for unowned cities. |
| `pose` | `"home"` | Clear selection and temporary shifts. Frame North America at 1.92× with the upper limb at 41.8% of height. |
| `focus` | int in the active roster, or use `controller.focusCity(id)` | Save the current pose, select that city and fly in. |
| `back` | null | Clear the selection. Fly back to the saved pose, consuming it. Without a saved pose the camera stays put. |
| `home` | null | Original centered view. |
| `offset` | `[dx, dy]` as fractions of width and height | Apply a temporary sheet shift, positive downward. |
| `sheetActive` | A single bool | Send true when the first overlaid sheet begins moving. Send false when the last drag or snap ends, including cancellation or dismissal. The controller omits repeated values. This signal reduces close [weather cost](weather-cost.md) without shifting the globe. |

Use `controller.pose('home')` once the globe is ready. Remove the earlier `0.13` vertical shift. `controller.center(Offset.zero)` clears only the temporary shift. `back()` restores the saved home layout even across a resize. It does not reopen a sheet. Calls acknowledge scheduling, so wait for the next anchor list to position labels.

## Weekly values from Flutter

Once `controller.ready` is true, send the **entire lineup** once per week, moment or roster change. Keep the existing nonempty `controller.mode` guard on game actions. One call carries all three metrics. Pass `animate: false` for initial placement. The call itself enables City bars for a nonempty set, so no preceding layer toggle is needed. It leaves the camera, selection of a retained city, saved pose and `center` offset alone.

```dart
import '../globe/bar_values.dart';

// Inside the screens adapter. 'league' and 'Metric' are the game's models.
await controller.setBarValues([
  for (final team in [league.home, league.away])
    for (final c in team.cities)
      CityBarValues(
        id: cityId(c.name),
        ring: team == league.home ? DraftRoster.mine : DraftRoster.opponent,
        readings: {
          for (final type in Metric.values)
            BarMetric.values.byName(type.name): switch (c.weather(type)) {
              null => null,
              final r => BarReading.report(r.actual, r.normal, r.days),
            },
        },
      ),
], animate: !firstSet, liveWeather: isCurrentWeek);

// Existing switch, another week at the same pose, or a clean background.
controller.setBars(metric: BarMetric.snow);
await controller.hideBars();
```

- Use `ring` to override ownership after swaps. Omitting it keeps the sample team or defaults to `DraftRoster.none` for another city. None has no team ring. A muted dot represents an unowned station without a reading.
- Leave `metric` unset to follow the switch. Give a row an explicit `BarMetric` to pin its color and height to one measurement in a mixed lineup. The Season switch in look development still uses the bundled season totals for matching cities. Returning to Week restores the supplied readings.
- Rain and snow are inches, temperature is the signed mean in °F. Use the scorer's normal in the same units. A measured zero gets a solid base. A null report, missing comparison or zero reported days gives a marker if markers are enabled. Omitting a city removes it. `hideBars()` sends an empty lineup, removing markers, weather at bars, hits and anchors. Send a nonempty lineup to restore it.
- Optional `weather: const BarWeather(rain: .67, thunder: 1)` sets independent rain, snow and thunder intensities in [0, 1]. Omitted strengths are zero. Never derive active weather from weekly totals. The default `liveWeather: false` keeps present-day local effects out of past weeks. With `true`, rows without explicit weather follow the existing live sources. The fixed airport batch covers the original 16. Recent lightning is sampled across the catalog. The Weather layer switch still applies.
- Optional `bottomInset: 190` ignores touches starting in the bottom 190 logical points of the native view. Each call defaults to zero. Existing Flutter sheets consume their own touches and can omit it. Update once at rest if needed. Pans already in progress can finish normally.
- The native display clock eases each roof, normal tick, color and ring from its last frame over 300 ms. A replacement mid-animation starts there. A removed station shrinks in place while its replacement rises at its own coordinates. Reduce Motion and `animate: false` apply the destination immediately. A change of weather or inset alone does not restart moving bars.
- Raw `setBarValues` arguments are `{cities: List, animate: bool, liveWeather: bool, bottomInset: double}`. Each city is `{id: String, ring?: "mine"|"opponent"|"none", metric?: String, weather?: {rain, snow, thunder}, readings: {rain, snow, temperature}}`. Each reading is null or `{actual: number, normal: number, days: int}` with 0–7 days. Unknown or repeated IDs throw `ArgumentError` in Dart. Native rejects invalid batches with `PlatformException(code: 'bar_values')` and keeps the prior week.

## Two-city duel

Send the destination sheet geometry once at row selection. The globe view stays full screen. The header, one-row caption and tab bar are Flutter controls. The command accepts any two different catalog IDs, including a pair outside the current lineup.

```dart
import 'package:fantasy_weather/globe/duel.dart';

await controller.focusPair(
  left: const DuelBar(id: 'buffalo', points: 36.5, metric: BarMetric.snow),
  right: const DuelBar(id: 'cleveland', points: 0.5, metric: BarMetric.snow),
  insets: const EdgeInsets.only(top: 210, bottom: 190),
);
// A tap or caption swipe to another row sends another focusPair.
// On dismissal, including leaving the tab, restore the previous globe.
await controller.clearFocus();
```

- Send each city's **points in this place**, including its winning type for Any weather. No normal or raw measurement goes in this command. Use `setBarValues` for the underlying list and optional station weather. Zero is an earned score. Leave a pair with missing scores in the list until both are reported.
- `left` defaults to `ring: DraftRoster.mine`, `right` to `DraftRoster.opponent`. A per-side override accepts either or `.none`. The channel payload has `left` and `right` maps with `id`, `points` (finite, nonnegative), `metric` and optional `ring`. `insets` is [left, top, right, bottom] in logical points relative to the full platform view. Malformed pairs return `PlatformException(code: 'pair')` without changing the current view.
- `labels: true` keeps the four native pills visible in the comparison. Send `labels: false` with `focusPair` for a clean plate. Both choices work with the same insets, score events and gestures. The native renderer uses the two catalog names and current points. No separate text updates are needed.
- Optional `segment` enables one of the [two cap studies](duel.md#what-the-glass-measures). Leave it out for the usual city comparison. Keep both `points` fields at their city values. Add `segment: const DuelSegment.team(leftTotal: 106.9, rightTotal: 104.6)` to compare teams with the cities lit, or `segment: const DuelSegment.day(leftDelta: 1.4, rightDelta: 0.4)` for Chicago and Kansas City’s most recent gains. On the wire this is `"segment": {"mode":"team","left":106.9,"right":104.6}` or `"segment": {"mode":"day","left":1.4,"right":0.4}`. The native side requires two finite numbers. Team totals must cover each city. Each signed gain must be at most its city score. Zero and negative changes remain visible in text and leave the material alone. The caller owns the scoring window and deltas.
- The remaining options are `elevation: 13` in degrees (0–45 requested, lifted above the horizon as necessary), `aid: DuelAid.arc` and `animate: true`. The leader’s altitude arc fades for a projected gap under 16 pt and disappears at 2 pt or closer. The mutually exclusive `plain` and `weather` settings are look-study alternatives. The two cities retain their actual radial axes. Both feet have identical camera depth, and radial lengths are corrected for the projection. [Geometry, examples and measurements](duel.md).
- Native owns the single light haptic for an animated row request. `animate: false` applies a cut without haptics. iOS Reduce Motion replaces flight with a 220 ms dissolve. Horizontal paging belongs on the Flutter caption. A vertical map drag changes elevation. Pinching either way or twisting both fingers gives a small, elastic camera response. Reducing the starting span to 60% commits the exit with one light haptic. All smaller gestures spring back silently. The underlying camera stays parked. During the duel, refrain from sending map offsets or focus/pose commands for the caption.
- Completion of the method acknowledges acceptance. Listen for a **new** `controller.pair` object (compare by identity). `PairState.settled` means the camera has arrived. `PairState.cleared` covers both the command and a pinch exit. A superseded flight never emits a stale completion. The normal `moving` event hides all map labels until fresh `anchors` arrive after exit. No per-frame messages.

## First textured frame

`controller.ready` means you can send commands, including `cast.prepare`. To time the welcome mascot's entrance, wait for the first visible Earth on the same view.

```dart
final shown = await cast.firstFrame;
if (!shown || !mounted) return;
// Recheck the welcome page and current actor, then place the mascot.
```

The `firstFrame` event on `earth/<viewId>` has a null payload. Native sends it once after a successful attach and the first presented textured globe. It includes the bundled maps and never waits for live feeds. On iPhone the renderer requires successful GPU completion and a positive Metal presentation timestamp. A skipped drawable reports zero. Simulator Metal lacks presentation callbacks, so the proxy is the next visible display tick after GPU completion. A GPU rebuild can finish an outstanding wait but cannot repeat the event.

`GlobeController.firstFrame` and `GlobeCast.firstFrame` share a cached `Future<bool>`. Late listeners see the result immediately. Replacement, disposal or an attach error resolves a pending wait with `false`. Native views without `firstFrameEvent: true` keep the previous behavior and resolve `true` at attach. Standalone cast test doubles resolve `true`. The signal is independent of the `client.globe.ready` telemetry and never rebuilds the widget tree.

## Welcome weather

Use `await cast.mood('rain')` as the mascot starts `weatherRain`. The other pairs are `snow` with `weatherSnow`, `heat` with `weatherHeat` and `cold` with `weatherCold`. `GlobeController.mood` and `GlobeCast.mood` send the same command on `earth/<viewId>`. Call one of them once per change after the view is ready. On leaving Welcome, including disposal, call `cast.mood(null)`. No cast slot or frame callback is needed.

For feet on the top of the whole planet use the centered orbit (`controller.home()`). Its upper tangent in screen fractions is `0.5 + offset.dy - 0.467 * shortestSide / height`. At 402 × 874 it is about 0.285. The tilted matchup lens `pose('home')` has a different horizon at 0.418.

- The caller owns page visibility. Use only on Welcome with no league open. A valid nonempty `setBarValues` clears the effect before the next frame. While the roster is populated, native ignores further looks. Clearing the roster does not resume the previous look.
- A 400 ms smooth blend starts from the current mix, including during an interrupted change. A repeat leaves the animation clock alone. With Reduce Motion choose one look and hold it. Native uses a fixed pose, including steady light for rain.
- The [Metal pass](../assets/shaders/Welcome.metal) uses bundled cloud relief and the globe projection. Snow brings a white front and flakes, rain a storm with a localized flash, heat an amber wash with rising shimmer, and cold a frosted rim and wind trails. This is staged imagery. Selecting a look never requests data, replaces a map, changes the camera or toggles a live layer. At neutral the renderer skips both draws.
- Invalid arguments return `PlatformException(code: 'mood')` without changing the look. Flutter ignores a missing handler on older Android builds so the mascot can still play. The native contract is identical on both platforms.

## Cast playback and feedback

Call `controller.cast.place` or `controller.cast.play` after the view is ready. Both use the existing `cast` method. A place requires a model, an anchor and a height. Play targets an existing slot. The default slot is `hero`. On iOS the optional `cue` key selects an authored [motion take](../tool/cast/studio/README.md) for that rig. Keep the existing `clip` as the mascot fallback. An older bundle can still display its native clip or the non-mascot model’s idle motion when an asset is unavailable or incompatible.

```dart
final actor = controller.cast;
actor.onHit = (hit) {
  if (hit.slot != 'hero' || hit.reduced) return;
  // Trigger the screen's feedback here. The display clock owns the timing.
};
await actor.place(clip: CastClip.cheer, cue: 'stamp');
await actor.play(CastClip.cheer, cue: 'win'); // On a later user action.
```

| Argument | Meaning |
| --- | --- |
| `cue` | Key in the [motion catalog](../assets/cast/motion-catalog.json). The rig must match the model stem, or `city` for any city. |
| `prop`, `propCue` | Supply both or omit both. The catalog entry fixes the pair except for the [rivalry roles](#avatar-rivalry) below. Names allow 1–64 ASCII letters, digits or underscores. Files, paths and URLs are never accepted. |
| `clip` | Existing mascot clip. Does not affect the duration of the authored take. |
| `slot` | Existing local identifier of up to 48 UTF-8 bytes. Repeat the same model, cue and partner arguments to move the slot without restarting it. A changed partner or a play command starts a new take. |

The first submitted frame to reach a contact sends **`castHit`** to Flutter on `earth/<viewId>`. Register `actor.onHit` before placing the actor. The callback is independent of widget rebuilds. This feedback channel is separate from telemetry. On a dropped frame contacts wait for the next submission. A command’s future acknowledges scheduling only. Clear, replacement or another play cancels pending hits. A loop reports contacts once on the first cycle. A take with no authored impacts stays silent.

| Field | Type and units |
| --- | --- |
| `slot`, `cue` | Placement slot and primary take name |
| `index`, `tick` | Zero-based contact number and integer offset at 600 ticks per second |
| `hit`, `seconds` | Contact offset and total take duration in seconds |
| `reduced` | True when Reduce Motion selects the authored still. No animated light. A single first contact lets the interface suppress flash and motion. |

The native asset worker validates curves and joint names before playback. Both skins share the primary anchor, scale, clock and depth policy. A graphics rebuild replaces the GPU resources and preserves the contact cursor. An unavailable drawable, a thermal fallback plate or a hidden geographic anchor cannot fire a hit by itself.

| Primary | Model | Secondary track | First hit |
| --- | --- | --- | --- |
| `stamp` | mascot | stamp / stampStrike, automatic | 252 ticks, 0.420 s |
| `win` | mascot | crown / crownLift, automatic | 540 ticks, 0.900 s |
| `drop` | any city | snowPuff / puffBurst, opt in | 132 ticks, 0.220 s |
| `leanClose` | mascot | snowGauge / gaugeLean, automatic | 426 ticks, 0.710 s |
| `spinFront` | mascot | snowGauge / gaugeSpin, automatic | 1574 ticks, 2.623 s |
| `titleBeat` | snowGauge | titleGauge / titleSet, automatic | 228 ticks, 0.380 s |

Use `cue: 'drop', prop: 'snowPuff', propCue: 'puffBurst'` for a city with a puff. Omit the pair where Flutter already draws dust. City motion overlays the toy's own moving parts. The interface schedules the 60 ms stagger between separate `lineUp` slots. The four `fillPulse` tracks animate a sample fill inside the model without writing game readings.

For the lettering alone, place `CastModel.titleGauge` without a cue. Review it under Layers → Camera → Preview a reward or prop → Fantasy Snowfall title. For the complete title, place `CastModel.snowGauge` with `cue: 'titleBeat'` and leave the reading at zero. The gauge landing sends the only contact. The cap lands silently at 0.640 s. Reduce Motion holds the finished title at 1.500 s. Both models use the gauge anchor for the paired take.

The weather takes also supply a companion automatically. Choose the `City` suffix for any of the 72 city models or `Hero` for the mascot. Only the primary emits `castHit`.

| Primary cues | Companion model | Contact tick | Time |
| --- | --- | ---: | ---: |
| `bigSnowCity`, `bigSnowHero` | `snowDump` | 285 | 0.475 s |
| `bigRainCity`, `bigRainHero` | `rainBurst` | 294 | 0.490 s |
| `bigHeatCity`, `bigHeatHero` | `heatShimmer` | 276 | 0.460 s |
| `bigColdCity`, `bigColdHero` | `coldSnap` | 285 | 0.475 s |

Each companion above is also a standalone `CastModel`. The other pieces are `stamp`, `crown`, `snowPuff`, `weekTrophy`, `seasonTrophy`, `snowBadge`, `upsetBadge`, `lineupBadge` and `inviteTicket`. In Layers → Camera → Preview a reward or prop, the six rewards play their matching reveal once. This private preview slot never sends game feedback. For gameplay choose `revealWeek`, `revealSeason`, `revealSnow`, `revealUpset`, `revealLineup` or `showInvite` explicitly. The ticket contains no personal text.

For repeatable iOS simulator stills use `GLOBE_CAST_DEMO=on`, `GLOBE_CAST_MODEL`, `GLOBE_CAST_CUE` and `GLOBE_CAST_TIME` in seconds. Optional `GLOBE_CAST_PROP` and `GLOBE_CAST_PROP_CUE` select the pair. Set `GLOBE_CAST_REDUCED=1` for the still. Prefix each variable with `SIMCTL_CHILD_` for `tool/capture-simulator.sh`.

### Avatar rivalry

The left avatar owns one slot. Choose either side independently from Bear, Bolt, Cactus, Drop, Penguin, Snowman, Sun and Yeti. All 64 ordered matches work, including two teams with the same avatar. Use `placeRivalry` to establish or replace the left avatar and `playRivalry` for a beat on the existing left avatar. The right avatar can change with either call.

```dart
final cast = controller.cast;
const left = CastModel.bearAvatar, right = CastModel.yetiAvatar;
await cast.placeRivalry(
  slot: 'match', left: left, right: right, beat: RivalryBeat.stare,
  anchor: CastAnchor.card(x: .5, y: .6, height: (.27 * width).floorToDouble()),
);
// When the result arrives, keep the same left model and slot.
await cast.playRivalry(
  slot: 'match', left: left, right: right, beat: RivalryBeat.flex,
);
```

Both helpers send the existing `cast` method with `action: place` or `action: play`. The example places `model: bearAvatar` with `cue: duelStareBear`, `prop: yetiAvatar` and `propCue: rivalStareYeti`. Play omits `model` and sends `duelFlexBear`, `yetiAvatar` and `rivalFlexYeti`. Centre the anchor and leave 1.38 actor heights above it and 0.14 below.

| Beat | Left `cue` | Right `propCue` | Primary contact | Still / end ticks |
| --- | --- | --- | ---: | ---: |
| Stare, face off | `duelStare<Left>` | `rivalStare<Right>` | 246 (0.410 s) | 321 / 720 |
| Flex, left wins | `duelFlex<Left>` | `rivalFlex<Right>` | 330 (0.550 s) | 369 / 990 |
| Slump, right wins | `duelSlump<Left>` | `rivalSlump<Right>` | 330 (0.550 s) | 369 / 990 |
| Shake, close finish | `duelShake<Left>` | `rivalShake<Right>` | 288 (0.480 s) | 429 / 900 |

Only a declared duel pair can substitute its right track. Match the exact beat, role, avatar suffix and rig. Flex and Slump cannot be mixed even though their ticks coincide. The right take must be silent, have no companion of its own and match the primary duration, loop flag and still tick. Omitting both partner keys keeps the catalog default in either direction (Bear/Bolt, Cactus/Penguin, Sun/Snowman and Yeti/Drop). A partial pair is invalid. An incompatible authored request falls back to ordinary motion without a cue hit.

Both actors use one transform and one playhead. Only the left `duel…` key sends `castHit`, once at contact or once with `reduced: true` on the submitted still. Do not start a second slot, timer or haptic for `rival…`. Replacing a beat cancels its pending contact immediately. While the next pair loads, iOS holds both outgoing poses together.

## System week menu

[PullDownMenu.swift](../ios/Runner/PullDownMenu.swift) registers a transparent UIKit button over the Flutter chip. Use a 44 pt or taller hit area. Exclude duplicate chip semantics when the platform view is present. Use the Flutter fallback in widget tests.

```dart
final entries = [
  for (final e in weekEntries(live, shown))
    {
      'id': e.id.toString(),
      'title': e.title,
      'subtitle': e.detail,
      'checked': e.checked,
    },
];

UiKitView(
  viewType: 'pull-down-menu',
  creationParamsCodec: const StandardMessageCodec(),
  creationParams: {'label': 'Choose a week', 'items': entries},
  onPlatformViewCreated: (id) {
    menu = MethodChannel('pull-down-menu/$id');
    menu.setMethodCallHandler((call) async {
      if (call.method == 'opened') onOpen();
      if (call.method == 'closed') onCancel();
      if (call.method == 'selected') pick(int.parse(call.arguments as String));
    });
  },
);

// After a selection or a change of data
await menu.invokeMethod<void>('items', entries);
```

The platform channel is scoped to this menu, independent of the Earth view. Each entry carries a unique, nonempty string ID, a nonempty title, an optional string subtitle and a Boolean checked state. Keep the current week first. UIKit places the first item nearest the button even when the menu opens upward. The checked title supplies the accessibility value. To refresh a label that includes the week, pass `{'label': 'Week 3, choose a week', 'items': entries}` to `items`. An empty list disables the button. A malformed update returns `menu_items` and leaves the menu intact.

The button sends `opened` with null and then either `selected` with the string ID or `closed` with null when dismissed without a choice. Flutter owns the haptic. On disposal clear the Dart method handler on that channel. Changing `creationParams` alone will not update an existing native view.

## Sharing the result

[share.dart](../lib/globe/share.dart) uses an engine-wide channel. No globe needs to be attached. Pass the result card as PNG bytes in a `Uint8List` and the global rectangle of the button in logical points. Flutter can obtain the PNG with `RenderRepaintBoundary.toImage` and `ImageByteFormat.png`.

```dart
import 'package:fantasy_weather/globe/share.dart';

final box = buttonContext.findRenderObject()! as RenderBox;
await shareResult(
  text: 'I won 51.0 to 42.9.',
  png: cardBytes,
  sourceRect: box.localToGlobal(Offset.zero) & box.size,
);
```

Omit `png` for text only. The [iOS method](../ios/Runner/ResultShare.swift) presents `UIActivityViewController`. It passes the card and caption as separate items, with local preview metadata. The receiving activity chooses which items it supports. The iOS reply is `{completed: bool, activity?: String}`. The Dart wrapper returns `Future<ShareOutcome?>` with null for an older host. Cancellation sets completed to false. Activity is limited to copy, save, print, airdrop, messages, mail or other. No application identifier, user text, file or recipient is returned. A second call while presenting returns `share_busy`. Invalid input returns `share_arguments` and an activity failure returns `share_failed`.

Raw channel `fantasy_weather/share`, method `shareResult`, arguments `{text: String, png?: Uint8List, sourceRect?: [left, top, width, height]}`. The presenter clips the iPad anchor to the view and falls back to its center for an absent, empty or offscreen rect. The app creates no file, requests no photo-library permission and sends nothing to a service.

## Native to Flutter

| Event | Payload | Controller |
| --- | --- | --- |
| `firstFrame` | null, once per attached view after [first presentation](#first-textured-frame) | `await controller.firstFrame` or `await cast.firstFrame` |
| `city` | `{id: String, index: int, roster: "mine" / "opponent" / "none"}`. Clearing sends `{index: -1, roster: null}`. | `selected`, `selectedRoster` and `city` are nullable. |
| `moving` | null, once on motion start, including idle rotation or a change in game bar heights | `moving == true` |
| `pair` | `{state: "settled" / "cleared", left: String, right: String}` | `pair` of type `PairEvent?` |
| `anchors` | One map per active city `{id: String, index: int, x: double, y: double, visible: bool}` | `anchors` contains `CityAnchor` objects. `moving` returns to false. |

The renderer projects each solid roof, or its marker when the bar is absent. Points use logical pixels from the top left. Skip hidden and off-screen anchors, including those on the far side. A new list arrives after the view settles, the size changes or the bars finish growing for a metric, period or visibility change. A flight or drag sends no per-frame positions. Reduce Motion skips the flight and still publishes the final list.

```dart
Map<String, Offset>? labelPositions(GlobeController controller) {
  if (controller.moving || controller.anchors.isEmpty) return null;
  return {
    for (final a in controller.anchors)
      if (a.visible) a.city.name: Offset(a.x, a.y),
  };
}
```

## Matchup framing

The first game view follows the close, tilted North American composition of H1. Its five-column Gulf crop excludes much of the West Coast and Northeast. To keep all sixteen stations in frame the camera instead looks toward 36° N, 97.45° W at 1.92×. The 40° tilt leaves a band of sky between the limb and the score card. The tangent to the sphere sets the vertical shift for the current aspect ratio. The surface continues behind the metric selector and tab bar.

The matchup lens begins tilting at 1×, easing toward 62° at high zoom. It stays in effect during pan, pinch, focus and return, so interrupting a flight does not replace the lens. Choosing a separate look preset eases back to the standard tilt curve. Both picking and Metal draw from the same projection.

In the [media folder](captures/README.md#media-folder), `media/globe/home/` includes the new game view at night and the daylight study with a fixed sun at 22:15 UTC on December 27. `events.log` records taps on Bangor, Seattle, Portland and Los Angeles. All four dismissals returned 16 visible anchors. See `#home` in the local gallery.

The [native tests](../ios/RunnerTests/RunnerTests.swift) load the bundled scoring snapshot. They check both rosters, all three metrics and both periods on five portrait phone sizes from 320 to 440 points wide. Every station must have a visible anchor. For a column the base, cap and normal tick must clear the screen edges, and a ray along the column must pick that station.

## Simulator integration

The Task V channel check used a temporary Flutter screen on the 402 × 874 point simulator with Metal validation enabled. Under `media/globe/values/`, `mon.jpg`, `wed.jpg` and `sun.jpg` use the three sample-league moments at one camera pose. `pool.jpg` is a synthetic capacity test, with 72 anchors and 70 roofs inside this crop. `hide.jpg` has zero. A UIKit swipe starting at y = 658 with a 380 point inset left the lens fixed. A second swipe starting at y = 320 panned it. See `inset.jpg`, `guard.jpg` and `pan.jpg`. A synthetic substitution removed Bangor and brought in New York. A tap on the new roof at (359, 414) selected New York as opponent, visible in `ny.jpg` and `events.log`. The tests send no score data to a service.

A second temporary Flutter view on D351 drove both system controls over the same Metal globe. A tap on the upper 44 pt chip opened the menu downward and selected week 3. The lower chip reopened it upward with week 3 checked. Selecting week 4 updated the bars. Buffalo–Cleveland then settled and returned to the weekly view. See `media/globe/system/` for `sysMenuUp.jpg`, `sysMenuDown.jpg`, `sysDuel.jpg` and `sysReturn.jpg`.

The PNG and text-only sheets both presented and canceled. The thumbnail in `sysCardFinal.jpg` fits both scores inside UIKit’s square crop. Only the preview is downscaled. A concurrent presentation returned `share_busy`, invalid PNG data returned `share_arguments` and a bad menu returned `menu_items`. See `sysTextFinal.jpg` and `events.txt`. No result left the simulator.

With the game shell at `856357a`, tapping Bangor selected index 14 and placed the 4.19-inch label beside the roof. Back restored both home labels and all 16 projected positions. See `media/globe/teams/game-home.jpg`, `game-bangor.jpg`, `game-back.jpg` and `game-events.log`.

The fixed capture and benchmark modes bypass the game’s initial offset and City bars. The 16 s route with a simulated thermal transition produced 955, 960 and 960 draw callbacks in three runs. The first had a single 98.290 ms interval at 14.151 s in the season totals flight. Display callbacks were 98.277 ms apart and GPU work on the adjacent frames took 0.262 and 0.389 ms. The cause is unresolved. The next two runs averaged 60.000 Hz with maxima of 18.321 and 17.944 ms. All three CSVs and JSON reports are in `media/globe/teams/` as `guard-bars-first`, `guard-repeat` and `guard-final`.

On the simulator set `GLOBE_TRACE_LABELS=1` to log counts and indices. See `media/globe/teams/anchors.log` for flights and `metrics-and-pan.log` for two metric changes, a period change and one pan. The [media folder](captures/README.md#media-folder) also contains the matching simulator views.

## Native telemetry

On the same platform channel, native calls **telemetry** with a map containing
an **event** string and **properties**, a flat map of up to 30 bounded string,
finite number or boolean fields. Subscribe once with
GlobeController.onTelemetry(event, properties) before attaching the view. The game
tracker owns transport. These events do not invalidate the widget tree.
Never include a person's name, a device identifier, a URL, an arbitrary
exception description, an encoder debug string or a screenshot.

[globe-events.json](globe-events.json) lists the complete native event names
for both iOS and Android as a sorted JSON array. From `app/`, regenerate it
with `dart tool/globe_events.dart` after changing a native name. The exporter
reads the Swift emitter calls. The Flutter tests compare those calls with
the Android emitters in Kotlin and C++, the JSON, the tables below and
the [native catalog](../../backend/docs/events.md#from-the-native-globe)
in both directions. A second check sends each name through the platform codec.

Flutter owns `client.globe.ready` and `client.globe.failed`. These stay in
the app table. Weather loading in Dart shares `client.globe.load_failed`.
Week menu and share outcomes use their own channels and event families.

### Gestures and navigation

| Event | Fields | When |
| --- | --- | --- |
| client.globe.gesture | kind, target, optional city_id, duration_ms, fingers, start_lat, start_lon, start_zoom, start_tilt, start_bearing, end_lat, end_lon, end_zoom, end_tilt, end_bearing, rubber_band, cancelled, duel, pinch_exit, coast, panned, pinched, tilted, rotated, explored, limit_feedback, radar_changed | One snapshot at final finger-up or system cancel. |
| client.globe.flight | phase, source, duration_ms, optional city_id | Each camera flight emits start and then finish or cancel. A second target, a finger or entering a duel interrupts the current flight. |
| client.globe.duel | phase, source, left_id, right_id | The pair enters, settles, exits and clears. A retarget exits the old pair and enters the new one directly. |
| client.globe.sheet_active | active | A change in the combined Flutter sheet state, including a return to false on suspension. Repeated values are silent. |

**Gesture**. Kind is tap, double_tap, pan, pinch, tilt or rotate. One stroke includes changes from one finger to two and back. Fingers is the peak count. The primary kind describes the dominant motion. The four movement flags preserve combined gestures. Turn uses an unordered axis modulo 180°, so iOS enumerating touches in reverse cannot create a twist. On the globe a twist is an input attempt. In a duel it also changes roll. Pinch_exit stays with the gesture through the last finger even if the comparison clears sooner.

Duration measures contact time in milliseconds. Both snapshots refer to the virtual camera. Latitude, longitude, tilt from nadir and bearing are in degrees. Zoom is a factor. Coordinates are camera angles, never a device location or touch pixel. The end snapshot precedes momentum. Coast indicates continuing motion, rubber_band records resistance during contact even if the user reverses, and cancelled marks a system or scene interruption. Duel describes the beginning of the gesture. Explored records leaving a focused city by hand. Limit_feedback and radar_changed describe actual feedback and radar boundary crossings while the stroke was active. No movement callback goes to the tracker.

A single tap saves its data on release. Delivery waits only for the existing 340 ms double-tap window. A matching second tap replaces the saved row with one double_tap spanning both touches. Selection and haptics still execute synchronously. Targets are bar, marker, label (the native duel name or value), toy (a city cast plate), empty or controls. A missed tap reports empty even when no city was selected. Flutter handles its own overlaid Home labels, toy buttons and sheets. The reserved inset target is for platforms receiving an ignored contact. UIKit excludes the sheet inset before delivering touches. A hit-test query alone never counts as a tap.

**Flight**. Source is focus, back, double_tap, pose, home, light, skyline or bars. Only city focus includes city_id. The zero-duration path records start and finish even under Reduce Motion. Back without a saved frame and double taps off the globe have no flight.

**Duel**. Phases are enter, settled, exit and cleared. Source is button for a Flutter command, pinch for the outward return to the game, or replace for a new pair. Reset is reserved for restoring a scene. Each settled or cleared event uses the cause of its transition. City IDs are catalog keys.

For local simulator verification, set GLOBE_TRACE_TELEMETRY=1 to write the bounded native packets to the app console. The normal build has no analytics transport in the renderer. The week menu emits opened then selected or closed through its own channel. The result sheet returns the outcome to its caller. See the [week menu](#system-week-menu) and [share result](#sharing-the-result) sections.

### Effects and animation

| Event | Fields | When |
| --- | --- | --- |
| client.globe.weather_shown | city_id, effect | A local effect first enters a submitted frame with its city on the visible globe. |
| client.globe.cast | action, phase, model, optional clip, cue, move and duration_ms | A cast action starts, completes, is superseded or is rejected. Moving an existing actor during layout emits no event. |

**Weather.** Effect is rain, snow or lightning. A mixed report can start more than one effect. A city qualifies when its base projects inside the viewport and the corresponding curtain has nonzero weight above the fade threshold. This is a visibility estimate at Metal submission. It cannot detect a Flutter sheet obscuring that part of the screen. Changing detail, drifting drops, repeated lightning flashes, a dropped drawable and the same roster in a new order do not repeat the event. Leaving the view or turning the layer off and returning can start another appearance. A forecast, a station observation or a selection alone never counts.

**Cast.** Action is place, play, interact, preview, previewGauge, prepare, fill, score, clear or unknown. Phase is start, finish, cancel or reject. Model, clip and move come from the native enums. An unavailable slot, a clear of all slots or a malformed command can report model unknown. A malformed command reports action unknown. A cue name is included only once verified against the loaded catalog. No slot, user content or unvalidated key is recorded.

Place, play and interact start at acceptance and finish on the first submitted frame that reaches the end of the first phrase. Animation time starts when the rig is ready. The duration_ms field on finish or cancel includes any loading time since acceptance. Static, reduced-motion and still fallback presentations finish on presentation. Replacing or clearing a pending action sends cancel. A reset preserves the same action.

A `place` on an existing slot can update `x`, `y` and `height` every frame. Apply the latest geometry and return success silently when model, cue and companion, applicable mascot clip, target fill, plane and `allowCityOverlap` are unchanged. This includes exact repeats. The running action keeps its clock, `castHit` and single finish or cancellation. A changed fill target, plane or overlap policy alone gets an immediate start and finish without interrupting the action. An explicit `play` always starts a new action, even for the same cue.

Preview tracks the first presentation or the first complete authored cue. Repeated loops and autonomous previews generate no further starts. One-off prepare, score, fill and clear commands acknowledge receipt with finish. A prepare acknowledgement means I/O has been requested. Rejected commands have no start. Exact contact timing remains on the separate castHit channel.

### Loading and renderer health

| Event | Fields | When |
| --- | --- | --- |
| client.globe.load_failed | source, reason, count | A tile, map, wind grid or station batch fails to load. |
| client.globe.quality_changed | mode, from, to, requested_hz, thermal | The quality mode, actual drawable density or lighting or terrain tier changes. |
| client.globe.thermal_changed | from, to | An iOS thermal state transition, including a change observed on resume. |
| client.globe.rate_changed | from_hz, to_hz, reason, thermal, low_power, active | One change to the display link’s requested frequency, including rest and wake. |
| client.globe.frame_budget | duration_ms, frames, over_budget, missed, requested_hz, gpu_ms, max_ms, thermal | A window has accumulated at least 10 seconds of active drawing. |

**Loading.** Source is tile_gibs, tile_eox, tile_local, clouds, goes, radar, wind, lightning or stations. Reasons are timeout, network, http, rate_limit, invalid, decode, upload, stale or cache. Native emits the first failure per source and reason immediately. Further failures of the same kind in a ten-second window become one trailing count. Suspension or a renderer reset flushes pending counts. Sum count across records. A cancelled queue, a cache-only miss and a provider backoff skip are not new network failures. The offline packer lists its 63 day/night pairs in assets/tiles/coverage.json. The nine omitted open-water cells require no request. A damaged index triggers tile_local with reason invalid and retains individual lookups. A failed declared image pair triggers tile_local with reason decode. The shared Dart repositories report feed failures through the same onTelemetry callback, once per failed layer refresh. iOS marks a rejected image that has already emitted load_failed with map error details reported to prevent a duplicate. Missing cache files and valid empty weather reports are normal. No URL, response text, station request, exception message or tile coordinates are logged.

**Quality.** Mode is automatic, full or efficient. Tiers are 1x, 2x, 3x, 3x_sky2x (lighting and air at 2×) and 3x_scene2x (distant ground too). The drawable scale is measured at submission. An internal fade reports its new target once. The continuous motion ramp is excluded. Equal tiers can occur when the mode changes before a delayed drawable resize. Thermal states are 0 nominal, 1 fair, 2 serious and 3 critical. Power notifications that do not change thermal state produce no thermal event.

**Rate changes.** The integers `from_hz` and `to_hz` are consecutive requests in Hz. Use presentation timestamps to measure delivered fps. `active` means the globe is on the interactive clock. `low_power` is a boolean. `thermal` uses the same codes as quality. A new display link that inherits the same target, an unchanged request, a quality fade by itself and a repeated thermal notification produce no rate event. A thermal edge that changes the request has both a thermal event and one rate event.

The reason describes the new request. `idle` and `cool_start` cover quiet drawing and the diagnostic preflight. `thermal`, `low_power` and `display` identify an active limit. `welcome` caps staged weather at 60 Hz on a cool ProMotion display. `gpu_pressure` covers active overload at nominal temperature and `recovery` covers waking while limited. `headroom` means the active clock went back to 120 Hz. `active` means the usual full-speed wake. See [the recovery thresholds](automatic-quality.md#interactive-refresh).

**Frame budget.** The frames field counts submitted draws. The over_budget field counts GPU completions taking longer than 1000 divided by that frame's requested rate. The gpu_ms field measures mean GPU time in milliseconds, or zero without a usable sample. Completion callbacks can cross a window boundary. The missed field adds callbacks that could not submit and estimated missing display slots from rounded intervals at a stable requested rate. The max_ms field is the longest such callback interval. These signals can overlap. The requested rate is the latest request, not measured panel refresh. The duration_ms field accumulates active intervals only. Inactive time and background gaps are excluded. The globe keeps counters locally, with no per-frame channel calls or periodic reports at rest. The active window can include the route harness’s 1.5 seconds of warm-up before the first recorded CSV row (5.5 seconds for replay).

### GPU faults

Both platforms use the following names and signed error field. A reset is
the app deciding to replace an unusable renderer. Only a platform report
can identify a hardware reset.

| Event | Properties | When |
| --- | --- | --- |
| client.globe.gpu_reset | reason, pass, gpu_code, simulated, attempt, roster_size, bars, foreground_cast, motion, active, thermal | Once per affected renderer, including a second fault during reconstruction. Multiple in-flight failures coalesce. |
| client.globe.renderer_recovered | attempt, duration_ms, simulated | First successfully completed frame from the replacement. Asset restoration may continue after this frame. |
| client.globe.renderer_failed | reason, pass, gpu_code, simulated | Retry budget exhausted. A fresh foreground session can try again. |

* **gpu_code** is the signed platform error number. Examples include Metal timeout 2 and Vulkan device lost −4. Zero means there is no platform code.
* **reason** is one of command_error, no_frame, allocation, encoder, device, initialization or surface_lost. **pass** is an app-owned category. Use display, frame, rebuild, atmosphere, scenery, surface, surface_cast, bloom, composite, markers, masked_markers, weather, tiles, clouds, goes, cloud_mips, texture_upload, storm or sunlight. If the driver omits encoder details, use the known job, usually frame.
* **attempt** counts rebuild requests in the 30-second retry window, starting at one. A third request is refused. **duration_ms** runs from detection through first frame completion, including any wait for foreground.
* **roster_size** is −1 for the built-in demo and 0–72 for weekly data. **bars** counts visible columns. **foreground_cast**, **motion** and **active** are booleans. **thermal** is 0 nominal, 1 fair, 2 serious, 3 critical or −1 unknown. **simulated** is true only for a deliberate rehearsal.

See [the black globe investigation](gpu-recovery.md) for device evidence and replay steps.

## Device context

Register `fantasy_weather/device` once per Flutter engine. It is available
before the Earth view opens and after a view is disposed. The method
`info` takes null and returns a flat string map. The game reads it once
through [DeviceInfo.read](../lib/game/backend/device.dart).

| Key | iOS value |
| --- | --- |
| platform | `ios` |
| os_version | System version, for example `27.2.1` |
| device_model | Product model shared by that hardware class, for example `iPhone16,1`. A simulator reports its simulated model. |
| app_version | Short bundle version plus build, for example `0.1.0+1` |
| app_build | Bundle build as a string, for example `1` |

Android uses the same method and keys with `platform` set to `android`.
The method needs no permissions and reads no phone name, serial number,
account, device identifier, location or network address. Calls with
arguments fail with `device_arguments` on iOS. Unknown methods return
FlutterMethodNotImplemented.
