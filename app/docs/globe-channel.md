# Globe channel

Use [GlobeController](../lib/globe/controller.dart) as a Listenable. It owns the platform view's MethodChannel `earth/<viewId>`. All offsets and anchor positions are relative to the platform view. Keep the label stack in the same coordinate space, with any safe area applied to the controls separately.

## Stable city indices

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
| `attach` | Existing observation map | The existing configuration also contains `rosters`. |
| `rosters` | null | `{mine: [0,1,2,3,4,5,6,7], opponent: [8,9,10,11,12,13,14,15]}`, also in `controller.rosters` |
| `pose` | `"home"` | Clear selection and temporary shifts. Frame North America at 1.92× with the upper limb at 41.8% of height. |
| `focus` | int from 0 through 15 | Save the current pose, select that city and fly in. |
| `back` | null | Clear the selection. Fly back to the saved pose, consuming it. Without a saved pose the camera stays put. |
| `home` | null | Original centered view. |
| `offset` | `[dx, dy]` as fractions of width and height | Apply a temporary sheet shift, positive downward. |

Use `controller.pose('home')` once the globe is ready. Remove the earlier `0.13` vertical shift. `controller.center(Offset.zero)` clears only the temporary shift. `back()` restores the saved home layout even across a resize. It does not reopen a sheet. Calls acknowledge scheduling, so wait for the next anchor list to position labels.

## Native to Flutter

| Event | Payload | Controller |
| --- | --- | --- |
| `city` | `{index: int, roster: "mine"}` or `{index: int, roster: "opponent"}`. Clearing sends `{index: -1, roster: null}`. | `selected`, `selectedRoster` and `city` are nullable. |
| `moving` | null, once on motion start, including idle rotation | `moving == true` |
| `anchors` | List of 16 maps `{index: int, x: double, y: double, visible: bool}` | `anchors` contains `CityAnchor` objects. `moving` returns to false. |

The renderer projects each solid roof, or its marker when the bar is absent. Points use logical pixels from the top left. Skip hidden and off-screen anchors, including those on the far side. A new list arrives after the view settles, the size changes or the bars finish growing for a metric, period or visibility change. A flight or drag sends no per-frame positions. Reduce Motion skips the flight and still publishes the final list.

```dart
Map<String, Offset>? labelPositions(GlobeController controller) {
  if (controller.moving || controller.anchors.isEmpty) return null;
  return {
    for (final a in controller.anchors)
      if (a.visible) sampleDraft[a.index].name: Offset(a.x, a.y),
  };
}
```

## Matchup framing

The first game view follows the close, tilted North American composition of H1. Its five-column Gulf crop excludes much of the West Coast and Northeast. To keep all sixteen stations in frame the camera instead looks toward 36° N, 97.45° W at 1.92×. The 40° tilt leaves a band of sky between the limb and the score card. The tangent to the sphere sets the vertical shift for the current aspect ratio. The surface continues behind the metric selector and tab bar.

The matchup lens begins tilting at 1×, easing toward 62° at high zoom. It stays in effect during pan, pinch, focus and return, so interrupting a flight does not replace the lens. Choosing a separate look preset eases back to the standard tilt curve. Both picking and Metal draw from the same projection.

In the [media folder](captures/README.md#media-folder), `media/globe/home/` includes the new game view at night and the daylight study with a fixed sun at 22:15 UTC on December 27. `events.log` records taps on Bangor, Seattle, Portland and Los Angeles. All four dismissals returned 16 visible anchors. See `#home` in the local gallery.

The [native tests](../ios/RunnerTests/RunnerTests.swift) load the bundled scoring snapshot. They check both rosters, all three metrics and both periods on five portrait phone sizes from 320 to 440 points wide. Every station must have a visible anchor. For a column the base, cap and normal tick must clear the screen edges, and a ray along the column must pick that station.

## Simulator integration

With the game shell at `856357a`, tapping Bangor selected index 14 and placed the 4.19-inch label beside the roof. Back restored both home labels and all 16 projected positions. See `media/globe/teams/game-home.jpg`, `game-bangor.jpg`, `game-back.jpg` and `game-events.log`.

The fixed capture and benchmark modes bypass the game’s initial offset and City bars. The 16 s route with a simulated thermal transition produced 955, 960 and 960 draw callbacks in three runs. The first had a single 98.290 ms interval at 14.151 s in the season totals flight. Display callbacks were 98.277 ms apart and GPU work on the adjacent frames took 0.262 and 0.389 ms. The cause is unresolved. The next two runs averaged 60.000 Hz with maxima of 18.321 and 17.944 ms. All three CSVs and JSON reports are in `media/globe/teams/` as `guard-bars-first`, `guard-repeat` and `guard-final`.

On the simulator set `GLOBE_TRACE_LABELS=1` to log counts and indices. See `media/globe/teams/anchors.log` for flights and `metrics-and-pan.log` for two metric changes, a period change and one pan. The [media folder](captures/README.md#media-folder) also contains the matching simulator views.
