# A home for the wave in Fantasy Snowfall

**Build the Monday win first.** Give the headline one quick sweep when the manager first sees a final win. A week of changes has just become a fact. This is one of the few places where a visual finish tells the player something. Keep the score, share image and next action ready from the first frame.

[Distortion Waves by Jakub Antalik](https://libraries.dev/waves) is a single transition. A permanent wave would need a new animation, an idle power budget and a reason for it to keep moving. Keep the globe as the background of This week, and keep its dim still behind My cities and League. Keep all three tabs and the cloud.

## Ranked studies

Each number matches a Flutter render below. The [capture harness](../studies/tool/placements_test.dart) puts `DistortionWave` over real game captures or onboarding boards. It uses two captured faces only for 02 and 05. Everywhere else the wave draws colour over a still, without refracting the type. The studies are proposals. No app dependency or screen has changed.

Costs are estimates for adding the effect to an existing surface, including the relevant motion and interaction tests. Pixel counts are the maximum painted area at 3× per frame. Memory figures cover just two sharp RGBA images. Filters, masks and engine layers cost extra. Times beside filenames are the exact still positions.

![1 Monday result, 2 avatar change, 3 landing after the draft, 4 Buffalo’s daily snow chart](placements-1-4.jpg)

### 1 · First Monday win — Should build first

`01-monday.png` · 176 ms · 440 × 212 pt · 0.84 million pixels · about 1 day

Sweep from the start of “You won.” toward the full stop. The small teal and ice crest clears the letters early, then a few specks settle. Stop at 684 ms. No blur, animated rim, haptic or extra audio. Losses and ties get the existing quiet result.

Use the first automatic visit to [ResultPage](../../../app/lib/game/league_page.dart), once per account, `League.id` and `lastWeek.week`. Wait for `lastWeek` and use its [computed result](../../../app/lib/game/model.dart), including its tie tolerance. Never infer a final from a lead, the device clock or a forecast. Record that the result was seen even if motion was disabled. Skip history, League reopens, background resumes and repeated repository updates. The sample controller’s Monday preview is a useful test fixture. Production needs a durable first-view signal.

Place a non-interactive colour layer behind the headline, outside the share `RepaintBoundary`. Prepare it before the result opens. If it is still loading, skip the sweep. Derive its size from the headline and score block. Keep text as normal Flutter text, with no change to reading order. Share and Choose next week’s cities must respond during the first frame. The automatic Monday capture predates the separate Share button. The proposed layer ends above either button.

### 2 · Choosing a character — Should try

`02-character.png` · 82 ms · 132 pt circle · 1.2 MiB · about half a day

In O4 → S3, grow a ring from the new character’s nose through the old portrait. This is a direct two-picture use of the effect. Clip it inside the existing teal ring and put the camera badge above it. Start only after the chosen character asset has decoded and the selection differs. A second choice should settle the first immediately. Replace the existing scale treatment for this experiment. The name fields, focus and keyboard stay still. Skip the effect if the photo is unavailable. The two local frames never need to leave the device.

The board shows the onboarding penguin. With the [new avatar set](../../../app/docs/cast.md), composite each local WebP portrait over the same opaque backdrop. Keep the Metal bust and its four-second idle cycle out of the capture. If the picker uses the moving model, let its own entrance carry the change.

### 3 · Landing after the eighth city — Should try as a substitute for confetti

`03-landing.png` · 150 ms · 390 × 246 pt · 0.86 million pixels · about 1 day

Let a snow-coloured arc run from the cloud across the top of the O7 sheet when Done leaves S8. Anchor it to the sheet so a drag carries it away. The cloud keeps its entrance. The confetti drawn on the supplied board would be omitted in this version. Eight confirmed picks, draft completion, the first landing and the league’s lock time drive the sheet. The [sample draft](../../../app/lib/game/draft.dart) exposes the eight-pick state. The full onboarding handoff is still a design. Skip repeats, individual picks and returning from My cities. “Choose my 7” stays tappable.

### 4 · A reported rain or snow day — Should prototype on demand

`04-buffalo.png` · 86 ms · 400 × 98 pt · 0.35 million pixels · about 1–2 days

On an explicit tap of a reported day, pulse behind that column in [DayBars](../../../app/lib/game/design/components/day_bars.dart). Here Buffalo has 7.3 in of snow against a 3.2 in weekly normal. Keep the column height, day labels and numbers exact. Use the metric that scored, including `Reading.winner` for a flex slot. Choose ice for snow and blue for rain.

A first mapping could use `q = clamp(selectedInches / (3 × weeklyNormal), 0, 1)`, `strength = 0.20 + 0.40 × q` and `speed = 0.8 + 0.4 × q`. This gives about 0.50 and 1.10 in the example. Skip missing or zero readings and unavailable or zero normals. A dashed bar still means no report. Do not apply an inches formula to temperature. Only add this when a tap also exposes the exact daily reading. Otherwise it suggests a control with no useful action.

![5 invite preview, 6 saved lineup, 7 League tab, 8 temperature over the globe](placements-5-8.jpg)

### 5 · A matched invite code — Should not ship

`05-code.png` · 247 ms · 358 × 76 pt · 1.87 MiB · about 1 day

In S6, a horizontal lens reveals the league name, seats and faces from the league mark. It would need a matching, current lookup response for the entered code and cancellation on edit. A match still leaves the user to check the name and choose Join league. This treatment looks like success too early and briefly obscures the information needed to verify the invitation. Show the result plainly.

### 6 · “Saved” in My cities — Should not ship

`06-saved.png` · 95 ms · 130 × 70 pt · 0.08 million pixels · about half a day

A small ring could start at the check after [useBest, exchange or undo](../../../app/lib/game/game_controller.dart) completes. It would need a new successful operation, since `saved` can remain true across consecutive edits. On a successful exchange, the [rows move into place](../../../app/lib/game/my_cities.dart), the guess rolls and the controller plays `Haptic.success`. The check already has its own appearance treatment. Players often make several edits together. Repeated light near the deadline competes with the rows. Never signal success on a refusal or an optimistic tap.

### 7 · Behind My cities and League — Should not replace the still globe

`07-list-tabs.png` · 177 ms · 440 × 820 pt · 3.25 million pixels · about 1 day for a single pass

The capture tests the gentlest version, one arc from the selected tab across the existing dim still on `GameTab` change. Even this places a bright moving line under the standings. Replacing the still with repeated waves would also erase the geographic connection between tabs and spend energy while the user reads. Keep the dim globe. Leave list scrolling and pull-to-refresh free of this effect.

### 8 · Changing weather on the globe — Should not ship

`08-globe.png` · 205 ms · 440 × 782 pt · 3.10 million pixels · at least 2 days including native gesture and performance checks

An arc from the selected weather control could borrow `Ink.metric` on a user-initiated `setMetric`. Here coral means temperature. It must never mean the opponent. The arc resembles a front at a geographic location even though it carries no georeferenced weather. It also overlaps Metal rendering and the bars’ existing transition. Flutter cannot capture the live UIKit globe as a widget texture. Even a transparent colour overlay needs real pan, zoom and bar-tap checks. The small control fill already explains the selection.

## Conditions for a first trial

- Follow the [game design system](../../../app/docs/screens/design-system.md). Put a reusable effect and timing in the design layer, resolve colours from `Ink` and keep the screen declarative. Let `Tap` own the action and haptic. No hex values or animation curves in a game screen.
- Use `capture: false` for Monday, a transparent child, a passive pointer layer and the existing final UI above it. The [Monday preset](../studies/lib/study.dart) supplies the style, emitter and soft edges. Use logical measurements from the real layout when integrating.
- With Reduce Motion, show final content immediately for decorative passes. The package’s standard two-face fallback is a 300 ms crossfade. Use the game’s [180 ms reduced fade](../../../app/lib/game/design/motion.dart) when the flow calls for it instead.
- Check a win, loss, tie, missing week, repeat open, interrupted navigation and a share taken during the pass. Drop the effect if the score becomes slower to read or if it misses budget on the target phone. No animation should run while someone is deciding what to tap.

The original benchmark ran the Monday preset in isolation on a 402 × 212 pt strip. Across three prepared runs (129 frames), the highest per-run p95 was 1.106 ms for UI and 1.308 ms for raster. This was a 60 Hz iPhone 17 simulator in debug mode. Check cold starts and 120 Hz playback on a ProMotion device before shipping.

## Reproduce the captures

The [study harness](../studies/pubspec.yaml) uses [flutter_distortion_waves v0.1.0](https://github.com/michaelmcroskey/flutter_distortion_waves/tree/v0.1.0). The input files live outside git in the project’s `media/screens` and `ux/onboarding` folders. The full-size PNGs and clips with these same stems are in `media/waves/placements/`. From `labs/waves/studies`, on a machine with the supplied captures, run the following.

```sh
FLUTTER="$HOME/fvm/versions/3.50.4/bin/flutter"
STUDY="$HOME/orchestrate/fantasy-weather"
"$FLUTTER" pub get
"$FLUTTER" test tool/placements_test.dart --dart-define=WAVES_STUDY="$STUDY"
"$FLUTTER" test tool/placements_test.dart --dart-define=WAVES_STUDY="$STUDY" --dart-define=WAVES_SEQUENCE=01-monday
```

The first test renders all eight stills. The second writes a 60 fps sequence. Use another stem or `all` to render more. These are deterministic widget renders over still screens. The simulator recording and benchmark are separate.
