# The 3D cast on the globe

The iOS and Android stages run inside the existing Metal and Vulkan views. Flutter owns placement and sends explicit commands on the existing `earth/<id>` channel. The display link handles skeletal motion, facial shapes, transitions, glimmer, shadow placement and depth. No actor is created in a normal launch until the screen asks for one. No new view intercepts map gestures.

## Cast studio

[Build and verify the art](../tool/cast/studio/README.md), find a [cue and its rig](../assets/cast/motion-catalog.json), then follow the [playback and feedback contract](globe-channel.md#cast-playback-and-feedback). The iOS and [Android](android-renderer.md#cast-studio-playback) readers share a single catalog of CST1 packages and motion tracks. The measured inventory below lists each one. The cue selects the performance. Keep the original `CastClip` as the mascot fallback.

Open `media/cast/studio/index.html` for the local review player. `game-feel.mp4` covers the first 12 moments. `film.mp4` has 48 chapters. Each cue and new or revised model has a directory containing `film.mp4`, `contact-sheet.png`, `phone.png`, transparent 1×, 2× and 3× PNGs and a measured `review.json`. Use `stampModel/` for the standalone prop, `stamp/` for the strike. Look under `cities/<stem>/<cue>/` for a specific toy. Motion folders include registered `hit.png` and `reduced.png` frames. For silent cues, the hit image uses the authored still.

Register `controller.cast.onHit` before placement. Check the slot, cue, index and reduced flag. The first committed frame to cross the authored tick sends `castHit`. Its `hit` and `seconds` are the contact offset and full clip duration in seconds. The scheduling future can resolve before a mesh is ready. Use the submitted contact to trigger haptics, sound and the impact frame. Reduce Motion holds the authored still and reports just the first contact with `reduced` true. Suppress motion and flash.

A required companion loads automatically. `stamp` brings the two-grip stamp and `stampStrike`, with contact at 0.42 s. `win` brings the crown and `crownLift`, with a landing at 0.90 s. Only the primary emits hits. Supply both `prop` and `propCue` to ask for an explicit catalog pair. The live draft pairs `drop` with `snowPuff` and `puffBurst`. Omit that optional pair when the interface draws its own dust ring. Both skins share the primary’s anchor, units and clock.

The portrait cues append a character to the action name. Use `pickedBear` or `arriveBear` on `bearAvatar`, for example. The choosing pose stretches to 115% with arms out at 0.18 s, the hit comes on landing at 0.32 s, and the wave peaks at 0.20 s for a new arrival. For an in-seat treatment the application draws the rim. The full-screen arrival waves freely. Hold `happy`, `smug`, `worried`, `shocked` or `sad` until the game state changes. Only `taunt`, `cheer`, `arrive` and `picked` have feedback marks.

For ambient life, start with `idleBreath`, then vary the pause with `idleLook`, `idleTap` or `idleStretch`. Switch on a loop boundary. These four idles share their visible neutral pose with the end of all 15 unpaired mascot reactions. Only the hero holds its trophy pose after `win`. The three pick strengths have different silhouettes and contact times. Keep `cheerBig` for the last city. `weatherSnow` catches the first flakes, while `weatherCold` huddles against the wind.

The paired gauge studies use `leanClose` with `snowGauge` and `gaugeLean`, or `spinFront` with `snowGauge` and `gaugeSpin`. These decorative takes show the original review’s 73% reading. Keep the existing live instrument for real scores. On the shipped mascot, the longest shoulder-to-wrist reach changed from 1.377 to 0.889 units on the lean and 1.689 to 1.150 on the spin. The new wrist stays at least 0.174 units in front of the dial through the grip. All 3,692 samples clear the ruler and snow cap. The original `interact` commands still use their procedural paths.

`coldGauge` retains the original reading pivots. The new column and pointer change 11 pixels on the first step at 44 px, up from 6 at a 24/255 channel threshold. See `studio/coldGauge/readings/` for the old and new live fill animation. Every city has a comparison with its local idle under `studio/cities/<stem>/`. Use `studio/lineUp/eight.mp4` to check the stagger. Each start is 36 ticks after the last.

### Screen fit and scene timing

`framing/index.md` gives clearances from the foot in logical points at two reference cameras. The first studio placement check parsed 690 place/play pairs, including optional props, interrupted submissions and Reduce Motion. It measured 681 distinct performances at 120 Hz plus exact contacts, stills and endpoints. The separate Metal depth check agreed to within 0.38 pt across 44 extreme views. `framing/film.mp4` compares a 220 pt anchor with the smaller fits. At 390 × 844 try a 164 pt centred anchor with 24 pt between the feet and the sheet edge. At 320 × 700 try 132 pt with 20 pt below. Reserve headroom for the entire arc. In `cheerBig` the root reaches its apex at 0.35 s but the stretching hat reaches higher on the way up.

For a Play table lab pick, use separate toy and mascot slots. Keep the hero at 88 pt with 12 pt below its feet in the 150 × 170 pt corner. A 112 pt anchor clips the highest paper by about 27 pt. In the original 12 lab scenes the cast tag marks contact. For the 1.00 s reaction, add **earlier** hitstops to the target and then subtract the authored lead. A native take advances while the scene pauses. All entries below are milliseconds from the beginning of the moment, except the local lead. Use one reaction per pick.

| Cue | Local lead | Continuous start → hit → end | With a 70 ms hold at 700 ms |
|---|---:|---|---|
| `drop` | 220 | 480 → 700 → 1080 | 480 → 700 → 1080 |
| `pickSmall` | 215 | 785 → 1000 → 1335 | 855 → 1070 → 1405 |
| `pickGood` | 305 | 695 → 1000 → 1495 | 765 → 1070 → 1565 |
| `pickGreat` | 440 | 560 → 1000 → 1810 | 630 → 1070 → 1880 |
| `cheerBig` on the last pick | 700 | 800 → 1500 → 1800 | 870 → 1570 → 1870 |

`pickClock/film.mp4` uses a continuous clock. The optional `lab/film.mp4` puts the marked Play table simulator recordings from `c10664c` beside independently timed Metal takes. The sign-in hop, 60 ms wave and return from the bench are timing proposals. The lab’s shelf count is spaced by 110 ms. The original bench and win recordings stop after the takes settle but before the scene tails finish. These comparisons cannot establish timing on a device.

### In the game

The real draft in `d2919ad` starts the drop as the stage opens. The city lands at 220 ms. Starting the mascot at 80, 215 or 305 ms for great, good or small puts every answer at 520 ms. This preserves the lab’s 300 ms spacing. The great take ends at 1330 ms within the 1400 ms stage. The small take ends at 855 ms. The 900 ms limit cuts the last 115 ms of the good recovery. The 480 ms turn cuts the last 220 ms of its recovery. All contacts precede the caps. Let a touch cancel a take. Check the handoff to the page on the phone.

`flow/film.mp4` pairs eight iOS simulator moments with the same 440 pt camera in Metal. The shots come from the screens lane’s `d2919ad` and `04cbed5` passes. The entrance survives as seven 5 fps samples and a separate wave screenshot. The friend’s Snowman waves at 200 ms. Draft completion uses the replay route. The seven moving cuts after launch use the nearest recorded picture. Starts are visual estimates. See `flow/index.md` for limits and `flow/sources.json` for timestamps. These builds gate the staged moments on iOS readiness and motion preference. Both native players also support sampling the still directly.

`stage-fit/film.mp4` compares the original stands and the width adjustment in `7cedf90`. At 320 and 390 pt, the earlier left edge cut 35.5 and 13 pt of `pickGreat` paper at tick 495. The new positions are x = 0.31 on the left and 0.76 on the right. For width w in points, the caps are floor(0.32w) for the mascot, floor(0.38w) for `sitOut` and floor(0.26w) for the right toy. With the 72 toys and three strengths the gap between the actors’ extreme bounds measures at least 10.8 pt across nine reference views. The eight slots now have pitch min(42, (w − 16) / 8) and anchors four points shorter. The same cues play on both sides.

`stage-fit/headroom.png` tests the 27/73 title layout in `7cedf90` with real Metal silhouettes and illustrative Nunito lettering. At 390 × 844 the stamp enters the two-line headline area by 39.3 pt at 300 ms. A suggested limit on the title bottom is foot y − reach × anchor height − 8 pt. Use reach 1.72 for the stamp, 2.68 for the initial drop and 1.34 for a friend. Preserve the safe top and measure the real text after wrapping. See the nine views and assumptions in `stage-fit/index.md`. Check Flutter’s actual type and motion on hardware.

For the original 117 tracks the optional `platforms/` review compares a studio pose with a captured iOS Metal and Android Vulkan view. The 112 primary cases include five companion tracks. The checker reads both sets of submitted events and recomputes the RGB difference inside each camera window. The separate Android rig reports cover all 614 compatible model and track combinations. These measurements concern pose, picture and contact delivery on the supplied lab cases.

### Signature moves for the city toys

Use the full model stem in the catalog to choose the pair of actions. For example, `cityBuffalo` uses the silent loop `idleBuffalo` and the one-shot `scoredBuffalo`. The score brings `snowPuff` with `bisonFlurry` and fires a single impact at tick 192. All these scores settle to the neutral first frame of the matching idle. The app can continue with that loop. A toy without a signature uses the shared `idleWobble` and `scored`. Reserve the whole gesture’s footprint for the duration. The contact plane is the bottom of that toy’s original mesh, including any lower margin.

In `studio/signatures/film.mp4` the shared and specific scores start together after two seconds of idle. Each illuminated time is the right-hand impact. See the individual tracks in `studio/idleBuffalo/`, `studio/scoredBuffalo/` and the equivalent folders for each toy. The offline check verified 730 native place/play pairs and 719 camera studies on this 156-track catalog. It replayed the signature skins every tick. Maximum measured penetration below the resting plane was 0.0021 model units, under 0.14 pt at a nominal 126 pt height. Boston’s two claws close to 0.0011 units apart.

### First-launch title

The optional launch take uses `snowGauge` with `titleBeat`, `prop: titleGauge` and `propCue: titleSet`. Leave the live gauge reading off. The icon gauge lands at tick 228 (0.380 s), the cap lands at 384 (0.640 s) and the letters spring into place in two rows. Use only the first impact for feedback. The actors hold the finished name at tick 900 (1.50 s) for Reduce Motion.

The title adds 201,697 bytes including its catalog rows and 12,402 triangles for the lettering. The pair draws 35,486 triangles. Try a centred anchor at 71.5% of screen height with a height of floor(0.53 × screen width). All nine measured layouts from 320 × 568 through 440 × 956 retained 28.9 pt or more on either side. The `studio/title/` film shows the pitch with camera movement and background art. See the neutral paired proof at `studio/titleBeat/` and the lettering in `studio/titleGauge/`. Lane feel owns the decision to use it.

### Two megabyte cut proposal

Keep the full cast. A reversible change to triangle index storage would save **3,267,166 bytes**. Globe and Android would both need to approve and support the storage before any rollout. The study added zero app bytes and zero triangles. All 584 files remain identical to the title build `27a9c36` (17,096,293 bytes).

| Separate option | Bytes saved | Bytes left | Consequence |
|---|---:|---:|---|
| Index deltas on all models | 3,267,166 | 13,829,127 | Recommended. A running sum recovers the original UInt16 indices. |
| Index deltas on 72 cities and eight avatars | 2,260,291 | 14,836,002 | Same two reader changes, smaller rollout. |
| Deltas on indices and vertex columns | 5,763,008 | 11,333,285 | Larger saving with extra memory and decoding work. |
| Both transforms on cities alone | 2,417,850 | 14,678,443 | Same complexity on 72 models. |
| Keep the existing readers | 2,115,091 | 14,981,202 | Some pixels change. Review small icons, motion and edges on both phones. |
| Remove all four round 2 groups | 2,071,709 | 15,024,584 | Loses the new performances and misses 2 MiB by 25,443 bytes. |

These estimates overlap. The first four include the lab headers and restore the same CST1 bytes. A future rollout would need a versioned envelope, validated spans, dual readers first, release-build sizes and tests of cold start, scratch memory and frame time. GPU geometry and textures stay the same. The present-reader trial saves 856,733 bytes on mesh precision, 294,002 on smaller fits of 162 tracks and 964,356 on fallback quality. All 244 alpha planes match, including every 28 and 44 pt crop. The largest gap across 64 handshakes stays at 0.000132 units with the original mittens.

See `studio/cut/index.html` for the six scenarios, `index.md` for the decision and `review.json` for per-file sizes. The 18.6 s film and 100-model sheets compare the shipped assets, restored bytes and the current-reader trial. All 1,216 shipped and restored views matched before encoding. The [local test](../tool/cast/studio/README.md#optional-storage-study) runs independently of the app build.

A separate host comparison used the Swift and sanitized Android C++ rig programs on both the restored and current-reader trials. Each passed 1,019 cue and rig combinations, 88,512 sampled poses and all 64 grip combinations. Maximum absolute disagreement on the cue samples was below 0.00000334. These are Mac runs. Both phones still need visual and frame-time checks.

### Local store art

`media/store/index.html` has six draft posters, each at 1290 × 2796 and 1320 × 2868, and a 20 s silent preview at 1080 × 2340 (60 fps). `studio/store/comparison.png` places the stills beside the matching decoded frames. The local shot list records the model names, existing catalog cues, triangle counts and file sizes. The sets and typography belong to these renders. No new model or cue, zero added app bytes and zero added triangles. See the [local build](../tool/cast/studio/README.md#local-store-drafts).

### Rivalry

The two avatars share one anchor at the centre of the stage. The left actor owns the cue. Keep the anchor between beats so both players return to the same opening pose. For Bear on the left and Bolt on the right use the four requests below on `bearAvatar`. Each has one hit. The catalog supplies the partner. Each quiet pose shows both characters.

| Primary | Right track | Read | Seconds | Hit tick | Still tick |
|---|---|---|---:|---:|---:|
| `duelStareBear` | `rivalStareBolt` | Both lean in, then Bolt blinks | 1.20 | 246 | 321 |
| `duelFlexBear` | `rivalFlexBolt` | Bear flexes, Bolt slumps | 1.65 | 330 | 369 |
| `duelSlumpBear` | `rivalSlumpBolt` | Bolt flexes, Bear slumps | 1.65 | 330 | 369 |
| `duelShakeBear` | `rivalShakeBolt` | Meet, shake twice and release | 1.50 | 288 | 429 |

Substitute the left avatar’s capitalized name in the primary. The catalog defaults run both ways for Bear and Bolt (48,590 triangles), Cactus and Penguin (45,264), Sun and Snowman (40,542), and Yeti and Drop (56,149). Omit both partner fields to use the default. With globe’s rivalry override, `place` and `play` can pair any two avatars, including mirrors. For example, use `model: bearAvatar`, `cue: duelFlexBear`, `prop: yetiAvatar`, `propCue: rivalFlexYeti`. Both partners must use the same beat (`Stare`, `Flex`, `Slump` or `Shake`). Use `duel<Beat><Left>` on the exact left avatar and `rival<Beat><Right>` on the exact right one. Only the left sends `castHit`. All other pair bindings stay exact. The 64 tracks and their catalog entries add 961,406 bytes. They reuse all eight meshes and add zero triangles.

In nine offline native layouts from 320 to 440 pt wide, a centred anchor of height floor(0.27 × screen width) left at least 21.7 pt free on each side. Reserve 1.62 anchor heights to the left and right, 1.38 above and 0.14 below the foot. Extra tests at widths 320 and 390 pt used anchor heights 44, 96 and 132. Check placement on the actual stage before use. The maximum separation of the supporting mitten vertices was 0.000132 model units for all 332 grip ticks and 64 combinations. `studio/rivalry/index.md` lists each default pair, clock and cost. `studio/rivalry/grips.png` shows all 64 ordered pairs in the offline tool.

### Big weather rewards

For a big score, request the matching primary on any of the 72 cities or the mascot. The catalog attaches the prop and its take. The two actors have one origin and clock. Only the primary fires a contact. Use that event for the impact. Reduce Motion holds both actors with the prop in view. The old solo weather gestures and the shared city score remain available.

| City primary | Mascot primary | Prop | Length | Hit tick and seconds | Still tick | Added bytes | Added triangles |
|---|---|---|---:|---|---:|---:|---:|
| `bigSnowCity` | `bigSnowHero` | `snowDump` | 1.65 s | 285 · 0.475 s | 490 | 196,013 | 6,260 |
| `bigRainCity` | `bigRainHero` | `rainBurst` | 1.55 s | 294 · 0.490 s | 431 | 186,029 | 4,140 |
| `bigHeatCity` | `bigHeatHero` | `heatShimmer` | 1.80 s | 276 · 0.460 s | 424 | 189,442 | 6,470 |
| `bigColdCity` | `bigColdHero` | `coldSnap` | 1.75 s | 285 · 0.475 s | 431 | 216,634 | 7,480 |

These four sets add 788,118 bytes including models, fallback stills, 16 tracks and the v1 catalog delta. Each prop has `City` and `Hero` tracks, e.g. `snowDumpCity` and `snowDumpHero`. The offline native check exercised 1,314 place/play requests and 1,011 camera studies on the 172-track catalog, including all eight partners via their primaries. Standalone weather anchors require native registration. At centered anchors on the 320 and 390 pt reference views reserve 0.90 anchor heights left, 0.94 right and 0.15 below. Reserve 2.51 above for snow, 2.04 for rain, 1.60 for heat and 1.30 for cold, plus a screen margin. Verify other placements independently. `studio/weather/index.md` links to the clock, four all-roster sheets and each film.

### Collections and invites

The game selects the earned reward. For a week or season win, use `revealWeek` on `weekTrophy` or `revealSeason` on `seasonTrophy`. The badges use `revealSnow`, `revealUpset` and `revealLineup` on `snowBadge`, `upsetBadge` and `lineupBadge`. A model at rest and the last and reduced frames of its cue share the same front pose. Use the model’s WebP in a static collection. Each model stem has a turntable and each cue has a separate comparison film.

`showInvite` flips `inviteTicket` to a blank front. Keep the six-character code as selectable application text. Draw it after 0.9 s or immediately for Reduce Motion. With the catalog camera and the untrimmed square fallback, reserve x = 0.16, y = 0.42, width = 0.48, height = 0.16 as fractions of the square. For the live model these correspond to the flat inset around (−0.225, 0.586, 0.165) in local space. Size the text to fit. Use a separate label for small icons. See `studio/inviteTicket/code-fit.png` and `code-guide.json` for the test. No actual code is stored in the artwork.

The four reward scenes in `12150a9` attach each tag to the **start** of a take. Play on the whoosh and use the later hit for feedback. With the lab holds the native starts for the three badges are 150, 1480 and 2810 elapsed ms. The final contact is tick 311, 518⅓ ms into `revealLineup`. The ticket ends at 1200 elapsed ms. Its first letter follows at 1260 elapsed ms. The optional `lab-rewards/film.mp4` compares those scenes.

`reward-fit/index.md` lists 18 tested placements, including their anchor coordinates. At 390 × 844 with 47 pt above, try heights of 262 for the week, 237 for the season, 64 for each badge and 241 for the ticket. The intended static sizes are 310, 350, 86 on the plate, 50 on the shelf and up to 400 pt for the ticket. At the native fit, divide the ticket anchor height by 0.874 to get its reference square. With six equal cells, Inter Black at 6.6% of that square fits repeated wide letters in the 3× plate tests. See `reward-fit/type.png`. Verify text scaling, transitions and actual safe areas on the host screen.

### Hardware review still needed

Compare off/on at the same camera and brightness. Measure cold load, touch-to-first-draw, committed-hit to flash, sound and haptic alignment, missed presentations, GPU time, memory and thermal behaviour. Exercise the paired stamp and crown, eight simultaneous toys, changing faces, the ticket and a sustained weather loop. Check interruptions, close/reopen, Reduce Motion, fallback, and a real pan and tap with a foreground actor. Confirm text clearance and control reach on the narrowest layout. The historic hardware numbers further down describe other builds. No studio movie measures phone presentation rate.

### Measured inventory

<!-- Studio index -->
| Model | CST1 bytes | WebP bytes | Net bytes | Triangles | Joints | Design |
|---|---:|---:|---:|---:|---:|---|
| `titleGauge` | 147,046 | 26,334 | +173,380 | 12,402 | 23 | Two enamel name plates, 15 raised Nunito letters, snow caps and a pair of glints. |
| `snowDump` | 77,042 | 46,066 | +123,108 | 6,260 | 10 | Soft white lobes, blue lip and six little flourishes of powder. |
| `rainBurst` | 54,739 | 35,722 | +90,461 | 4,140 | 13 | Two twisting sleeves and seven independently bouncing drops. |
| `heatShimmer` | 82,297 | 34,340 | +116,637 | 6,470 | 6 | A sunglass sun, pinwheel rays and three curling ribbons of heat. |
| `coldSnap` | 99,972 | 43,586 | +143,558 | 7,480 | 13 | Chattering ice cube, four crystal spires and five puffs of rime. |
| `weekTrophy` | 112,678 | 40,104 | +152,782 | 9,244 | 5 | Two handles, snow-filled bowl and an enamel star. |
| `seasonTrophy` | 122,516 | 44,186 | +166,702 | 9,560 | 5 | Crowned globe on a winged gold and navy plinth. |
| `snowBadge` | 67,745 | 36,106 | +103,851 | 5,256 | 4 | Biggest snow. Six-point snow medal with ribbon tails. |
| `upsetBadge` | 38,317 | 27,902 | +66,219 | 2,616 | 4 | Biggest upset. Rising bolt and a coral shield. |
| `lineupBadge` | 73,343 | 28,630 | +101,973 | 6,084 | 11 | Perfect lineup. Three cards, seven spots and a check. |
| `inviteTicket` | 82,553 | 14,590 | +97,143 | 7,000 | 2 | Hinged stub, star reverse and a blank face for the six-character code. |
| `coldGauge` | 375,962 | 46,304 | +3,356 | 17,096 | 3 | Fixed low and high sockets, wider cyan column, enamel pointer on the moving level. |
| `stamp` | 96,611 | 28,702 | +125,313 | 7,992 | 1 | Brass and teal stamp. Two side grips. See stampModel for its turntable. |
| `crown` | 120,245 | 34,956 | +155,201 | 9,796 | 1 | Five peaks, an enamel jewel and a flat lining for the raised palm. |
| `snowPuff` | 22,842 | 21,242 | +44,084 | 1,620 | 7 | Six independent puffs, each with a trailing grain. |
| `bearAvatar` | 396,927 | 29,444 | +54,176 | 27,034 | 20 | Headphones, soft muzzle, teal mitts and white cuffs. |
| `boltAvatar` | 350,280 | 28,596 | +58,189 | 21,556 | 20 | Storm lobes, springy lightning crest and bright wink. |
| `cactusAvatar` | 383,700 | 28,052 | +64,527 | 21,942 | 21 | Fluted cheeks, waving green arms and coral cuffs. |
| `dropAvatar` | 477,524 | 26,610 | +39,266 | 26,909 | 17 | Umbrella in one hand, wave with the other. |
| `penguinAvatar` | 368,113 | 27,218 | +54,555 | 23,322 | 21 | Two-part bill, scarf and cream-lined flippers. |
| `snowmanAvatar` | 411,518 | 33,718 | +55,185 | 17,300 | 19 | Articulated coal eyes, carrot and teal gloves. |
| `sunAvatar` | 348,403 | 35,696 | +71,619 | 23,242 | 21 | Sunglasses lift to reveal a second set of eye inserts. |
| `yetiAvatar` | 500,809 | 35,874 | +7,320 | 29,240 | 20 | Raised brows, icy paws, shaggy crest and tusks. |

Models and fallbacks change the bundle by **+2,068,605 bytes** against `3dbbcb5`. Studio adds **4,971,269 bytes** including cues and catalog. The separate city roster change in `5370fa9` contributes **+97,216 bytes**.
The full cast directory grew from 12,027,808 to **17,096,293 bytes** (**+5,068,485 bytes**) before store compression. Films, PNGs and Blender files stay outside the app.

The studio has passed 3 MB. See the [measured cut options](#two-megabyte-cut-proposal) first. Keep the snow puff while Buffalo and the live draft use it. Coordinate the catalog and both readers before removing files.

Portraits already exceed 3 MB in meshes and stills (3,482,482 bytes). To trim that set, replace the 512 px fallbacks with 384 px after a visual check. A trial with the same encoder settings saved 69,796 bytes.
Cities already exceed 3 MB in meshes and stills (5,977,278 bytes). To trim that set, drop the separate 28 and 44 pt WebPs (723,508 bytes) only after both readers can downsample the 96 pt plates and pass row scrolling checks.

The 238 motion files use **2,872,300 bytes**. The catalog adds **30,364 bytes**. A motion adds zero triangles. The triangle column counts the skinned model. The rig named `city` covers all 72 toys. A full city stem selects one specific toy.

| Cue | Rig | Seconds | Hit (s) | Cue bytes | Triangles | Pose |
|---|---|---:|---:|---:|---:|---|
| `enter` | `mascot` | 1.2 | 0.35 | 47,748 | 27,970 | Tucked drop, closed-eye landing, open wave and wink. |
| `cheerBig` | `mascot` | 1 | 0.7 | 27,968 | 27,970 | Final pick. Fists and feet spread at 0.35 s. One landing. The interface owns confetti. |
| `idleBreath` | `mascot` | 1.5 | — | 1,948 | 27,970 | A light inhale and trailing band. Loop. |
| `thumbsUp` | `mascot` | 0.6 | 0.25 | 17,622 | 27,970 | Sign-in hop, independent thumb and wink. |
| `yourTurn` | `mascot` | 0.7 | 0.3 | 22,416 | 27,970 | Both index fingers point at the player. |
| `pointAtYou` | `mascot` | 0.95 | 0.35 | 21,184 | 27,970 | One finger comes forward as the shoulders turn. |
| `beckon` | `mascot` | 1.25 | 0.45 | 26,913 | 27,970 | A palm opens and curls twice. |
| `lineupNudge` | `mascot` | 1.55 | 0.565 | 20,677 | 27,970 | A sidelong glance, two taps at the empty slot and a wink. |
| `drop` | `city` | 0.6 | 0.22 | 2,807 | 1,372–8,432 | Fall 1.5 nominal heights, compress to 72% and bounce once. Add powder unless the interface supplies the ring. |
| `lineUp` | `city` | 0.3 | 0.14 | 2,064 | 1,372–8,432 | One hop. Start the next slot 60 ms later. |
| `sitOut` | `city` | 0.5 | 0.2667 | 1,397 | 1,372–8,432 | Lean, exhale and hold at 85% height. |
| `backIn` | `city` | 0.5 | 0.32 | 2,054 | 1,372–8,432 | Starts on the exact bench hold, then springs upright. |
| `pickPop` | `city` | 0.45 | 0.17 | 2,374 | 1,372–8,432 | Anticipation, twist and rebound on selection. |
| `scored` | `city` | 0.55 | 0.135 | 2,096 | 1,372–8,432 | Quick chest pulse and moving highlight. |
| `idleWobble` | `city` | 2 | — | 1,619 | 1,372–8,432 | Soft turn on a pedestal. Loop. |
| `stamp` | `mascot` | 0.8 | 0.42 | 46,951 | 27,970 | Two-handed lift, hard strike and recoil. Pair with stampStrike. |
| `stampStrike` | `stamp` | 0.8 | — | 2,671 | 7,992 | Silent stamp partner. Matched to the two outer grip pads. |
| `win` | `mascot` | 1.4 | 0.9 | 29,672 | 27,970 | Full turn and a wink, then hold the hero pose. Pair with crownLift. |
| `crownLift` | `crown` | 1.4 | — | 4,311 | 9,796 | Silent partner. The lining settles onto the upturned palm. |
| `puffBurst` | `snowPuff` | 0.6 | — | 7,204 | 1,620 | Six short powder arcs. Optional partner on a city drop. |
| `pickSmall` | `mascot` | 0.55 | 0.215 | 34,527 | 27,970 | One quiet clap, both mitts meet in front of the chest. |
| `pickGood` | `mascot` | 0.8 | 0.305 | 24,968 | 27,970 | A fist pump, single kick and wink. |
| `pickGreat` | `mascot` | 1.25 | 0.44 | 49,544 | 27,970 | A split kick, open hand, star eyes and paper burst. |
| `loss` | `mascot` | 1.75 | 0.435 | 29,297 | 27,970 | A slump, one rolling tear and a reassuring pat with a wink. |
| `idleLook` | `mascot` | 2.85 | — | 16,578 | 27,970 | The eyes lead two changes of direction. Loop. |
| `idleStretch` | `mascot` | 3.6 | — | 33,549 | 27,970 | Staggered overhead stretch, yawn and exhale. Loop. |
| `idleTap` | `mascot` | 2.25 | — | 28,384 | 27,970 | Lean onto the left foot and tap a syncopated beat. Loop. |
| `weatherSnow` | `mascot` | 1.65 | 0.475 | 37,334 | 27,970 | Spots a flake, catches a capful and checks both palms. |
| `weatherRain` | `mascot` | 1.4 | 0.4267 | 58,309 | 27,970 | Jumps into a puddle, splashes and shakes dry. |
| `weatherHeat` | `mascot` | 1.8 | 0.46 | 40,764 | 27,970 | Wilts, snaps out the folding fan and sighs with relief. |
| `weatherCold` | `mascot` | 1.55 | 0.275 | 47,959 | 27,970 | Tucks the mitts in, shivers and shakes off the frost. |
| `leanClose` | `mascot` | 2.9 | 0.71 | 41,296 | 27,970 | Shorter reach onto the snow cap. Use with gaugeLean. |
| `gaugeLean` | `snowGauge` | 2.9 | — | 1,871 | 23,084 | Silent snowGauge partner. The cap presses down under the palm. |
| `spinFront` | `mascot` | 3.25 | 2.623 | 64,312 | 27,970 | Front grip, two turns and a cushioned return. Use with gaugeSpin. |
| `gaugeSpin` | `snowGauge` | 3.25 | — | 11,046 | 23,084 | Silent snowGauge partner. The bank stays on the ground. |
| `revealWeek` | `weekTrophy` | 1.05 | 0.48 | 4,954 | 9,244 | Lift the cup, land and let the snow and handles bounce. |
| `revealSeason` | `seasonTrophy` | 1.55 | 0.85 | 6,577 | 9,560 | One full turn, wings flare and the globe coasts to rest. |
| `revealSnow` | `snowBadge` | 0.9 | 0.375 | 3,950 | 5,256 | A half-roll into the light with trailing ribbons. |
| `revealUpset` | `upsetBadge` | 0.85 | 0.335 | 5,122 | 2,616 | The arrow breaks out of the shield at the top of a leap. |
| `revealLineup` | `lineupBadge` | 1.05 | 0.5183 | 6,419 | 6,084 | Fan out the cards, fill seven studs and snap in the check. |
| `showInvite` | `inviteTicket` | 0.9 | 0.45 | 3,595 | 7,000 | Turn from the star to the code face. The stub follows. Place text at rest. |
| `fillPulseRain` | `rainGauge` | 0.35 | 0.1 | 3,052 | 18,784 | First point on a ten-step scale. The case swells to 108% width. |
| `fillPulseSnow` | `snowGauge` | 0.35 | 0.1 | 2,893 | 23,084 | First point on a ten-step scale. The case swells to 108% width. |
| `fillPulseHeat` | `heatGauge` | 0.35 | 0.1 | 2,227 | 13,244 | First point on a ten-step scale. The case swells to 108% width. |
| `fillPulseCold` | `coldGauge` | 0.35 | 0.1 | 2,053 | 17,096 | First point on a ten-step scale. The case swells to 108% width. |
| `pickedBear` | `bearAvatar` | 0.5 | 0.32 | 11,679 | 27,034 | Half turn, 115% high with arms out at 0.18 s, then land facing front. |
| `arriveBear` | `bearAvatar` | 0.45 | 0.2 | 9,190 | 27,034 | Pop above the seat and wave, then settle on the rim. |
| `happyBear` | `bearAvatar` | 0.65 | — | 3,085 | 27,034 | Eyes curve into crescents or shades tilt, then hold the grin. |
| `smugBear` | `bearAvatar` | 0.75 | — | 3,684 | 27,034 | Chin up, side smile and wink or tilt of the glasses. |
| `worriedBear` | `bearAvatar` | 0.85 | — | 11,270 | 27,034 | A quick look around, hands up and a small frown. |
| `shockedBear` | `bearAvatar` | 0.6 | — | 5,169 | 27,034 | An intake of breath, open mouth and raised arms. |
| `sadBear` | `bearAvatar` | 0.95 | — | 3,976 | 27,034 | Slump into a held pout with one rolling tear. |
| `tauntBear` | `bearAvatar` | 1.1 | 0.365 | 13,356 | 27,034 | Two little laughs and a raised mitt, then neutral. |
| `cheerBear` | `bearAvatar` | 0.95 | 0.6 | 15,776 | 27,034 | Staggered arms, jump, land and settle. |
| `pickedBolt` | `boltAvatar` | 0.5 | 0.32 | 11,180 | 21,556 | Half turn, 115% high with arms out at 0.18 s, then land facing front. |
| `arriveBolt` | `boltAvatar` | 0.45 | 0.2 | 8,666 | 21,556 | Pop above the seat and wave, then settle on the rim. |
| `happyBolt` | `boltAvatar` | 0.65 | — | 3,014 | 21,556 | Eyes curve into crescents or shades tilt, then hold the grin. |
| `smugBolt` | `boltAvatar` | 0.75 | — | 4,248 | 21,556 | Chin up, side smile and wink or tilt of the glasses. |
| `worriedBolt` | `boltAvatar` | 0.85 | — | 12,075 | 21,556 | A quick look around, hands up and a small frown. |
| `shockedBolt` | `boltAvatar` | 0.6 | — | 5,863 | 21,556 | An intake of breath, open mouth and raised arms. |
| `sadBolt` | `boltAvatar` | 0.95 | — | 4,612 | 21,556 | Slump into a held pout with one rolling tear. |
| `tauntBolt` | `boltAvatar` | 1.1 | 0.365 | 13,977 | 21,556 | Two little laughs and a raised mitt, then neutral. |
| `cheerBolt` | `boltAvatar` | 0.95 | 0.6 | 15,178 | 21,556 | Staggered arms, jump, land and settle. |
| `pickedCactus` | `cactusAvatar` | 0.5 | 0.32 | 12,336 | 21,942 | Half turn, 115% high with arms out at 0.18 s, then land facing front. |
| `arriveCactus` | `cactusAvatar` | 0.45 | 0.2 | 9,755 | 21,942 | Pop above the seat and wave, then settle on the rim. |
| `happyCactus` | `cactusAvatar` | 0.65 | — | 3,675 | 21,942 | Eyes curve into crescents or shades tilt, then hold the grin. |
| `smugCactus` | `cactusAvatar` | 0.75 | — | 4,860 | 21,942 | Chin up, side smile and wink or tilt of the glasses. |
| `worriedCactus` | `cactusAvatar` | 0.85 | — | 12,520 | 21,942 | A quick look around, hands up and a small frown. |
| `shockedCactus` | `cactusAvatar` | 0.6 | — | 6,042 | 21,942 | An intake of breath, open mouth and raised arms. |
| `sadCactus` | `cactusAvatar` | 0.95 | — | 5,077 | 21,942 | Slump into a held pout with one rolling tear. |
| `tauntCactus` | `cactusAvatar` | 1.1 | 0.365 | 15,200 | 21,942 | Two little laughs and a raised mitt, then neutral. |
| `cheerCactus` | `cactusAvatar` | 0.95 | 0.6 | 16,419 | 21,942 | Staggered arms, jump, land and settle. |
| `pickedDrop` | `dropAvatar` | 0.5 | 0.32 | 8,649 | 26,909 | Half turn, 115% high with arms out at 0.18 s, then land facing front. |
| `arriveDrop` | `dropAvatar` | 0.45 | 0.2 | 8,183 | 26,909 | Pop above the seat and wave, then settle on the rim. |
| `happyDrop` | `dropAvatar` | 0.65 | — | 2,663 | 26,909 | Eyes curve into crescents or shades tilt, then hold the grin. |
| `smugDrop` | `dropAvatar` | 0.75 | — | 4,053 | 26,909 | Chin up, side smile and wink or tilt of the glasses. |
| `worriedDrop` | `dropAvatar` | 0.85 | — | 8,552 | 26,909 | A quick look around, hands up and a small frown. |
| `shockedDrop` | `dropAvatar` | 0.6 | — | 5,143 | 26,909 | An intake of breath, open mouth and raised arms. |
| `sadDrop` | `dropAvatar` | 0.95 | — | 4,381 | 26,909 | Slump into a held pout with one rolling tear. |
| `tauntDrop` | `dropAvatar` | 1.1 | 0.365 | 13,930 | 26,909 | Two little laughs and a raised mitt, then neutral. |
| `cheerDrop` | `dropAvatar` | 0.95 | 0.6 | 9,979 | 26,909 | Staggered arms, jump, land and settle. |
| `pickedPenguin` | `penguinAvatar` | 0.5 | 0.32 | 10,769 | 23,322 | Half turn, 115% high with arms out at 0.18 s, then land facing front. |
| `arrivePenguin` | `penguinAvatar` | 0.45 | 0.2 | 8,322 | 23,322 | Pop above the seat and wave, then settle on the rim. |
| `happyPenguin` | `penguinAvatar` | 0.65 | — | 2,887 | 23,322 | Eyes curve into crescents or shades tilt, then hold the grin. |
| `smugPenguin` | `penguinAvatar` | 0.75 | — | 4,887 | 23,322 | Chin up, side smile and wink or tilt of the glasses. |
| `worriedPenguin` | `penguinAvatar` | 0.85 | — | 12,603 | 23,322 | A quick look around, hands up and a small frown. |
| `shockedPenguin` | `penguinAvatar` | 0.6 | — | 6,192 | 23,322 | An intake of breath, open mouth and raised arms. |
| `sadPenguin` | `penguinAvatar` | 0.95 | — | 5,475 | 23,322 | Slump into a held pout with one rolling tear. |
| `tauntPenguin` | `penguinAvatar` | 1.1 | 0.365 | 15,129 | 23,322 | Two little laughs and a raised mitt, then neutral. |
| `cheerPenguin` | `penguinAvatar` | 0.95 | 0.6 | 14,871 | 23,322 | Staggered arms, jump, land and settle. |
| `pickedSnowman` | `snowmanAvatar` | 0.5 | 0.32 | 10,252 | 17,300 | Half turn, 115% high with arms out at 0.18 s, then land facing front. |
| `arriveSnowman` | `snowmanAvatar` | 0.45 | 0.2 | 7,739 | 17,300 | Pop above the seat and wave, then settle on the rim. |
| `happySnowman` | `snowmanAvatar` | 0.65 | — | 2,276 | 17,300 | Eyes curve into crescents or shades tilt, then hold the grin. |
| `smugSnowman` | `snowmanAvatar` | 0.75 | — | 4,273 | 17,300 | Chin up, side smile and wink or tilt of the glasses. |
| `worriedSnowman` | `snowmanAvatar` | 0.85 | — | 11,785 | 17,300 | A quick look around, hands up and a small frown. |
| `shockedSnowman` | `snowmanAvatar` | 0.6 | — | 5,445 | 17,300 | An intake of breath, open mouth and raised arms. |
| `sadSnowman` | `snowmanAvatar` | 0.95 | — | 4,523 | 17,300 | Slump into a held pout with one rolling tear. |
| `tauntSnowman` | `snowmanAvatar` | 1.1 | 0.365 | 14,597 | 17,300 | Two little laughs and a raised mitt, then neutral. |
| `cheerSnowman` | `snowmanAvatar` | 0.95 | 0.6 | 14,132 | 17,300 | Staggered arms, jump, land and settle. |
| `pickedSun` | `sunAvatar` | 0.5 | 0.32 | 11,201 | 23,242 | Half turn, 115% high with arms out at 0.18 s, then land facing front. |
| `arriveSun` | `sunAvatar` | 0.45 | 0.2 | 8,952 | 23,242 | Pop above the seat and wave, then settle on the rim. |
| `happySun` | `sunAvatar` | 0.65 | — | 2,451 | 23,242 | Eyes curve into crescents or shades tilt, then hold the grin. |
| `smugSun` | `sunAvatar` | 0.75 | — | 2,420 | 23,242 | Chin up, side smile and wink or tilt of the glasses. |
| `worriedSun` | `sunAvatar` | 0.85 | — | 11,115 | 23,242 | A quick look around, hands up and a small frown. |
| `shockedSun` | `sunAvatar` | 0.6 | — | 5,367 | 23,242 | An intake of breath, open mouth and raised arms. |
| `sadSun` | `sunAvatar` | 0.95 | — | 4,134 | 23,242 | Slump into a held pout with one rolling tear. |
| `tauntSun` | `sunAvatar` | 1.1 | 0.365 | 11,223 | 23,242 | Two little laughs and a raised mitt, then neutral. |
| `cheerSun` | `sunAvatar` | 0.95 | 0.6 | 14,704 | 23,242 | Staggered arms, jump, land and settle. |
| `pickedYeti` | `yetiAvatar` | 0.5 | 0.32 | 10,631 | 29,240 | Half turn, 115% high with arms out at 0.18 s, then land facing front. |
| `arriveYeti` | `yetiAvatar` | 0.45 | 0.2 | 8,195 | 29,240 | Pop above the seat and wave, then settle on the rim. |
| `happyYeti` | `yetiAvatar` | 0.65 | — | 2,797 | 29,240 | Eyes curve into crescents or shades tilt, then hold the grin. |
| `smugYeti` | `yetiAvatar` | 0.75 | — | 4,232 | 29,240 | Chin up, side smile and wink or tilt of the glasses. |
| `worriedYeti` | `yetiAvatar` | 0.85 | — | 11,967 | 29,240 | A quick look around, hands up and a small frown. |
| `shockedYeti` | `yetiAvatar` | 0.6 | — | 5,770 | 29,240 | An intake of breath, open mouth and raised arms. |
| `sadYeti` | `yetiAvatar` | 0.95 | — | 4,523 | 29,240 | Slump into a held pout with one rolling tear. |
| `tauntYeti` | `yetiAvatar` | 1.1 | 0.365 | 13,848 | 29,240 | Two little laughs and a raised mitt, then neutral. |
| `cheerYeti` | `yetiAvatar` | 0.95 | 0.6 | 14,724 | 29,240 | Staggered arms, jump, land and settle. |
| `idleBuffalo` | `cityBuffalo` | 2.4 | — | 2,427 | 8,432 | Sniff twice and flick the tail. Loop. |
| `scoredBuffalo` | `cityBuffalo` | 1.1 | 0.32 | 5,156 | 8,432 | Dip the horns, snort and shake snow from the hump. |
| `bisonFlurry` | `snowPuff` | 1.1 | — | 5,061 | 1,620 | Silent snowPuff companion. Two jets at the muzzle and four arcs off the hump. |
| `idleSeattle` | `citySeattle` | 2.5 | — | 1,765 | 6,084 | The deck scans the horizon and glances back. Loop. |
| `scoredSeattle` | `citySeattle` | 1 | 0.43 | 3,618 | 6,084 | Spin the deck and lock it home. |
| `idlePhoenix` | `cityPhoenix` | 2.2 | — | 1,604 | 2,800 | Turn the blossom toward the sun. Loop. |
| `scoredPhoenix` | `cityPhoenix` | 0.9 | 0.28 | 3,537 | 2,800 | The cactus contracts and the flower springs open. |
| `idleSanAntonio` | `citySanAntonio` | 2 | — | 1,616 | 5,132 | Two toe taps on a planted heel. Loop. |
| `scoredSanAntonio` | `citySanAntonio` | 0.9 | 0.43 | 4,668 | 5,132 | Kick, stamp the sole and spin the badge. |
| `idleMiami` | `cityMiami` | 2.6 | — | 1,630 | 4,248 | The leaves trail the trunk in a breeze. Loop. |
| `scoredMiami` | `cityMiami` | 1.1 | 0.35 | 3,396 | 4,248 | A gust bends the trunk. The fronds lash back. |
| `idleDenver` | `cityDenver` | 2.4 | — | 1,703 | 3,240 | Turn the snowy side into the morning light. Loop. |
| `scoredDenver` | `cityDenver` | 1.05 | 0.39 | 2,877 | 3,240 | Rock back and thrust the tallest summit upward. |
| `idleChicago` | `cityChicago` | 2 | — | 1,841 | 4,136 | The aerials take turns sending a signal. Loop. |
| `scoredChicago` | `cityChicago` | 0.85 | 0.26 | 3,273 | 4,136 | Extend the tower and splay the twin antennae. |
| `idleNewOrleans` | `cityNewOrleans` | 2.1 | — | 2,047 | 4,456 | Run down the three valves and tap them together. Loop. |
| `scoredNewOrleans` | `cityNewOrleans` | 0.95 | 0.29 | 3,494 | 4,456 | Tip the bell out for one swelling note. The valves spring back. |
| `idlePortland` | `cityPortland` | 2.5 | — | 1,728 | 2,700 | Bow the bud and turn on the stem. Loop. |
| `scoredPortland` | `cityPortland` | 1 | 0.37 | 3,626 | 2,700 | Unfurl the rose with a twist of the outer petals. |
| `idleOrlando` | `cityOrlando` | 2.1 | — | 1,488 | 1,616 | Roll on the rind. The leaf follows. Loop. |
| `scoredOrlando` | `cityOrlando` | 0.9 | 0.38 | 4,020 | 1,616 | Squeeze into two juicy bounces. |
| `idleCleveland` | `cityCleveland` | 2.2 | — | 1,956 | 2,624 | Rock gently through three strums. Loop. |
| `scoredCleveland` | `cityCleveland` | 0.9 | 0.24 | 3,824 | 2,624 | Strike the long chord. The bar vibrates. |
| `idleReno` | `cityReno` | 2 | — | 1,520 | 5,484 | Balance on a pip-side corner. Loop. |
| `scoredReno` | `cityReno` | 1.1 | 0.41 | 4,079 | 5,484 | Roll one face, hold the result and rock back. |
| `idleKansasCity` | `cityKansasCity` | 2.3 | — | 1,816 | 3,768 | Let the three jets rise and fall. Loop. |
| `scoredKansasCity` | `cityKansasCity` | 0.9 | 0.32 | 3,027 | 3,768 | Draw the water in, then send the jet high. |
| `idleSiouxFalls` | `citySiouxFalls` | 2 | — | 1,954 | 4,156 | Foam wells up and drifts across the falls. Loop. |
| `scoredSiouxFalls` | `citySiouxFalls` | 0.95 | 0.35 | 4,088 | 4,156 | A surge hits the pool and throws up a crest. |
| `idleBangor` | `cityBangor` | 2.2 | — | 1,607 | 1,652 | Balance the axe on the handle. Loop. |
| `scoredBangor` | `cityBangor` | 1 | 0.42 | 3,865 | 1,652 | Swing the edge down and let the shaft ring. |
| `idleLosAngeles` | `cityLosAngeles` | 2.4 | — | 3,573 | 2,768 | Wind the reels one after the other. Loop. |
| `scoredLosAngeles` | `cityLosAngeles` | 1 | 0.36 | 5,284 | 2,768 | Swing the lens toward the player. The second reel coasts. |
| `idleCheyenne` | `cityCheyenne` | 2.3 | — | 2,242 | 8,092 | Paw, nod and lash the tail. Loop. |
| `scoredCheyenne` | `cityCheyenne` | 1.1 | 0.57 | 5,517 | 8,092 | Rear, kick the hind hooves high and land. |
| `idleBoston` | `cityBoston` | 2.15 | — | 1,648 | 4,200 | Offer one claw, then the other. Loop. |
| `scoredBoston` | `cityBoston` | 0.9 | 0.31 | 3,278 | 4,200 | Snap the pincers in together. |
| `idleHouston` | `cityHouston` | 2.1 | — | 2,224 | 3,860 | Feather the three engines. Loop. |
| `scoredHouston` | `cityHouston` | 1.1 | 0.39 | 3,858 | 3,860 | Ignite and lift off, then ease back onto the pad. |
| `bigSnowCity` | `city` | 1.65 | 0.475 | 3,830 | 1,372–8,432 | Carry the extra hat, then fling it away in a burst of powder. |
| `snowDumpCity` | `snowDump` | 1.65 | — | 18,224 | 6,260 | Silent partner for bigSnowCity. |
| `bigSnowHero` | `mascot` | 1.65 | 0.475 | 32,280 | 27,970 | Carry the extra hat, then fling it away in a burst of powder. |
| `snowDumpHero` | `snowDump` | 1.65 | — | 17,976 | 6,260 | Silent partner for bigSnowHero. |
| `bigRainCity` | `city` | 1.55 | 0.49 | 4,017 | 1,372–8,432 | Buckle under the first drop, then spring clear. |
| `rainBurstCity` | `rainBurst` | 1.55 | — | 23,377 | 4,140 | Silent partner for bigRainCity. |
| `bigRainHero` | `mascot` | 1.55 | 0.49 | 44,514 | 27,970 | Catch the shower in both mitts and shake dry. |
| `rainBurstHero` | `rainBurst` | 1.55 | — | 23,058 | 4,140 | Silent partner for bigRainHero. |
| `bigHeatCity` | `city` | 1.8 | 0.46 | 3,135 | 1,372–8,432 | Wilt and pant in the heat, then stand tall. |
| `heatShimmerCity` | `heatShimmer` | 1.8 | — | 15,260 | 6,470 | Silent partner for bigHeatCity. |
| `bigHeatHero` | `mascot` | 1.8 | 0.46 | 38,446 | 27,970 | Fan away the hot air and grin. |
| `heatShimmerHero` | `heatShimmer` | 1.8 | — | 15,344 | 6,470 | Silent partner for bigHeatHero. |
| `bigColdCity` | `city` | 1.75 | 0.475 | 4,731 | 1,372–8,432 | Shudder in the ice, then jump clear. |
| `coldSnapCity` | `coldSnap` | 1.75 | — | 12,345 | 7,480 | Silent partner for bigColdCity. |
| `bigColdHero` | `mascot` | 1.75 | 0.475 | 43,231 | 27,970 | Hug tight, shiver and break out. |
| `coldSnapHero` | `coldSnap` | 1.75 | — | 12,170 | 7,480 | Silent partner for bigColdHero. |
| `titleBeat` | `snowGauge` | 1.5 | 0.38 | 19,143 | 23,084 | Land the original icon gauge at 0.38 s. The snow cap follows. Hold the complete mark. |
| `titleSet` | `titleGauge` | 1.5 | — | 8,848 | 12,402 | Silent title partner. Lift the upper name plate, set the lower word and catch the powder. |
| `duelStareBear` | `bearAvatar` | 1.2 | 0.41 | 11,775 | 27,034 | Bear vs Bolt. Lean in and narrow both eyes. The second player cracks first. |
| `duelFlexBear` | `bearAvatar` | 1.65 | 0.55 | 19,334 | 27,034 | Bear vs Bolt. The winner springs up, flexes and winks. The other player slumps and nods. |
| `duelSlumpBear` | `bearAvatar` | 1.65 | 0.55 | 14,805 | 27,034 | Bear vs Bolt. The right player flexes, the left player slumps. Same clock and contact. |
| `duelShakeBear` | `bearAvatar` | 1.5 | 0.48 | 14,246 | 27,034 | Bear vs Bolt. Meet at the centre, shake twice, nod and release. |
| `rivalStareBear` | `bearAvatar` | 1.2 | — | 11,688 | 27,034 | Bear on the right. Silent partner for duelStareBolt. |
| `rivalFlexBear` | `bearAvatar` | 1.65 | — | 14,724 | 27,034 | Bear on the right. Silent partner for duelFlexBolt. |
| `rivalSlumpBear` | `bearAvatar` | 1.65 | — | 19,292 | 27,034 | Bear on the right. Silent partner for duelSlumpBolt. |
| `rivalShakeBear` | `bearAvatar` | 1.5 | — | 14,258 | 27,034 | Bear on the right. Silent partner for duelShakeBolt. |
| `duelStareBolt` | `boltAvatar` | 1.2 | 0.41 | 12,213 | 21,556 | Bolt vs Bear. Lean in and narrow both eyes. The second player cracks first. |
| `duelFlexBolt` | `boltAvatar` | 1.65 | 0.55 | 19,972 | 21,556 | Bolt vs Bear. The winner springs up, flexes and winks. The other player slumps and nods. |
| `duelSlumpBolt` | `boltAvatar` | 1.65 | 0.55 | 15,690 | 21,556 | Bolt vs Bear. The right player flexes, the left player slumps. Same clock and contact. |
| `duelShakeBolt` | `boltAvatar` | 1.5 | 0.48 | 13,477 | 21,556 | Bolt vs Bear. Meet at the centre, shake twice, nod and release. |
| `rivalStareBolt` | `boltAvatar` | 1.2 | — | 12,145 | 21,556 | Bolt on the right. Silent partner for duelStareBear. |
| `rivalFlexBolt` | `boltAvatar` | 1.65 | — | 15,569 | 21,556 | Bolt on the right. Silent partner for duelFlexBear. |
| `rivalSlumpBolt` | `boltAvatar` | 1.65 | — | 19,915 | 21,556 | Bolt on the right. Silent partner for duelSlumpBear. |
| `rivalShakeBolt` | `boltAvatar` | 1.5 | — | 13,462 | 21,556 | Bolt on the right. Silent partner for duelShakeBear. |
| `duelStareCactus` | `cactusAvatar` | 1.2 | 0.41 | 13,444 | 21,942 | Cactus vs Penguin. Lean in and narrow both eyes. The second player cracks first. |
| `duelFlexCactus` | `cactusAvatar` | 1.65 | 0.55 | 20,877 | 21,942 | Cactus vs Penguin. The winner springs up, flexes and winks. The other player slumps and nods. |
| `duelSlumpCactus` | `cactusAvatar` | 1.65 | 0.55 | 16,538 | 21,942 | Cactus vs Penguin. The right player flexes, the left player slumps. Same clock and contact. |
| `duelShakeCactus` | `cactusAvatar` | 1.5 | 0.48 | 14,933 | 21,942 | Cactus vs Penguin. Meet at the centre, shake twice, nod and release. |
| `rivalStareCactus` | `cactusAvatar` | 1.2 | — | 13,416 | 21,942 | Cactus on the right. Silent partner for duelStarePenguin. |
| `rivalFlexCactus` | `cactusAvatar` | 1.65 | — | 16,415 | 21,942 | Cactus on the right. Silent partner for duelFlexPenguin. |
| `rivalSlumpCactus` | `cactusAvatar` | 1.65 | — | 20,773 | 21,942 | Cactus on the right. Silent partner for duelSlumpPenguin. |
| `rivalShakeCactus` | `cactusAvatar` | 1.5 | — | 14,961 | 21,942 | Cactus on the right. Silent partner for duelShakePenguin. |
| `duelStareDrop` | `dropAvatar` | 1.2 | 0.41 | 10,030 | 26,909 | Drop vs Yeti. Lean in and narrow both eyes. The second player cracks first. |
| `duelFlexDrop` | `dropAvatar` | 1.65 | 0.55 | 14,510 | 26,909 | Drop vs Yeti. The winner springs up, flexes and winks. The other player slumps and nods. |
| `duelSlumpDrop` | `dropAvatar` | 1.65 | 0.55 | 14,236 | 26,909 | Drop vs Yeti. The right player flexes, the left player slumps. Same clock and contact. |
| `duelShakeDrop` | `dropAvatar` | 1.5 | 0.48 | 8,881 | 26,909 | Drop vs Yeti. Meet at the centre, shake twice, nod and release. |
| `rivalStareDrop` | `dropAvatar` | 1.2 | — | 9,976 | 26,909 | Drop on the right. Silent partner for duelStareYeti. |
| `rivalFlexDrop` | `dropAvatar` | 1.65 | — | 14,265 | 26,909 | Drop on the right. Silent partner for duelFlexYeti. |
| `rivalSlumpDrop` | `dropAvatar` | 1.65 | — | 14,484 | 26,909 | Drop on the right. Silent partner for duelSlumpYeti. |
| `rivalShakeDrop` | `dropAvatar` | 1.5 | — | 8,950 | 26,909 | Drop on the right. Silent partner for duelShakeYeti. |
| `duelStarePenguin` | `penguinAvatar` | 1.2 | 0.41 | 13,461 | 23,322 | Penguin vs Cactus. Lean in and narrow both eyes. The second player cracks first. |
| `duelFlexPenguin` | `penguinAvatar` | 1.65 | 0.55 | 20,732 | 23,322 | Penguin vs Cactus. The winner springs up, flexes and winks. The other player slumps and nods. |
| `duelSlumpPenguin` | `penguinAvatar` | 1.65 | 0.55 | 17,126 | 23,322 | Penguin vs Cactus. The right player flexes, the left player slumps. Same clock and contact. |
| `duelShakePenguin` | `penguinAvatar` | 1.5 | 0.48 | 13,195 | 23,322 | Penguin vs Cactus. Meet at the centre, shake twice, nod and release. |
| `rivalStarePenguin` | `penguinAvatar` | 1.2 | — | 13,397 | 23,322 | Penguin on the right. Silent partner for duelStareCactus. |
| `rivalFlexPenguin` | `penguinAvatar` | 1.65 | — | 17,000 | 23,322 | Penguin on the right. Silent partner for duelFlexCactus. |
| `rivalSlumpPenguin` | `penguinAvatar` | 1.65 | — | 20,638 | 23,322 | Penguin on the right. Silent partner for duelSlumpCactus. |
| `rivalShakePenguin` | `penguinAvatar` | 1.5 | — | 13,221 | 23,322 | Penguin on the right. Silent partner for duelShakeCactus. |
| `duelStareSnowman` | `snowmanAvatar` | 1.2 | 0.41 | 12,780 | 17,300 | Snowman vs Sun. Lean in and narrow both eyes. The second player cracks first. |
| `duelFlexSnowman` | `snowmanAvatar` | 1.65 | 0.55 | 20,263 | 17,300 | Snowman vs Sun. The winner springs up, flexes and winks. The other player slumps and nods. |
| `duelSlumpSnowman` | `snowmanAvatar` | 1.65 | 0.55 | 15,724 | 17,300 | Snowman vs Sun. The right player flexes, the left player slumps. Same clock and contact. |
| `duelShakeSnowman` | `snowmanAvatar` | 1.5 | 0.48 | 12,529 | 17,300 | Snowman vs Sun. Meet at the centre, shake twice, nod and release. |
| `rivalStareSnowman` | `snowmanAvatar` | 1.2 | — | 12,685 | 17,300 | Snowman on the right. Silent partner for duelStareSun. |
| `rivalFlexSnowman` | `snowmanAvatar` | 1.65 | — | 15,633 | 17,300 | Snowman on the right. Silent partner for duelFlexSun. |
| `rivalSlumpSnowman` | `snowmanAvatar` | 1.65 | — | 20,135 | 17,300 | Snowman on the right. Silent partner for duelSlumpSun. |
| `rivalShakeSnowman` | `snowmanAvatar` | 1.5 | — | 12,515 | 17,300 | Snowman on the right. Silent partner for duelShakeSun. |
| `duelStareSun` | `sunAvatar` | 1.2 | 0.41 | 11,237 | 23,242 | Sun vs Snowman. Lean in and narrow both eyes. The second player cracks first. |
| `duelFlexSun` | `sunAvatar` | 1.65 | 0.55 | 17,047 | 23,242 | Sun vs Snowman. The winner springs up, flexes and winks. The other player slumps and nods. |
| `duelSlumpSun` | `sunAvatar` | 1.65 | 0.55 | 13,912 | 23,242 | Sun vs Snowman. The right player flexes, the left player slumps. Same clock and contact. |
| `duelShakeSun` | `sunAvatar` | 1.5 | 0.48 | 13,728 | 23,242 | Sun vs Snowman. Meet at the centre, shake twice, nod and release. |
| `rivalStareSun` | `sunAvatar` | 1.2 | — | 10,555 | 23,242 | Sun on the right. Silent partner for duelStareSnowman. |
| `rivalFlexSun` | `sunAvatar` | 1.65 | — | 13,803 | 23,242 | Sun on the right. Silent partner for duelFlexSnowman. |
| `rivalSlumpSun` | `sunAvatar` | 1.65 | — | 16,983 | 23,242 | Sun on the right. Silent partner for duelSlumpSnowman. |
| `rivalShakeSun` | `sunAvatar` | 1.5 | — | 13,734 | 23,242 | Sun on the right. Silent partner for duelShakeSnowman. |
| `duelStareYeti` | `yetiAvatar` | 1.2 | 0.41 | 12,381 | 29,240 | Yeti vs Drop. Lean in and narrow both eyes. The second player cracks first. |
| `duelFlexYeti` | `yetiAvatar` | 1.65 | 0.55 | 19,752 | 29,240 | Yeti vs Drop. The winner springs up, flexes and winks. The other player slumps and nods. |
| `duelSlumpYeti` | `yetiAvatar` | 1.65 | 0.55 | 15,465 | 29,240 | Yeti vs Drop. The right player flexes, the left player slumps. Same clock and contact. |
| `duelShakeYeti` | `yetiAvatar` | 1.5 | 0.48 | 13,046 | 29,240 | Yeti vs Drop. Meet at the centre, shake twice, nod and release. |
| `rivalStareYeti` | `yetiAvatar` | 1.2 | — | 12,352 | 29,240 | Yeti on the right. Silent partner for duelStareDrop. |
| `rivalFlexYeti` | `yetiAvatar` | 1.65 | — | 15,312 | 29,240 | Yeti on the right. Silent partner for duelFlexDrop. |
| `rivalSlumpYeti` | `yetiAvatar` | 1.65 | — | 19,652 | 29,240 | Yeti on the right. Silent partner for duelSlumpDrop. |
| `rivalShakeYeti` | `yetiAvatar` | 1.5 | — | 13,087 | 29,240 | Yeti on the right. Silent partner for duelShakeDrop. |

#### Paired performances

Each pair shares a clock. These totals use the default opponents and sum both cue files and both skinned models, including geometry temporarily hidden by the choreography. The primary owns the impact.

| Primary | Companion | Both cues in bytes | Both models in triangles |
|---|---|---:|---:|
| `titleBeat` | `titleGauge` · `titleSet` | 27,991 | 35,486 |
| `scoredBuffalo` | `snowPuff` · `bisonFlurry` | 10,217 | 10,052 |
| `stamp` | `stamp` · `stampStrike` | 49,622 | 35,962 |
| `win` | `crown` · `crownLift` | 33,983 | 37,766 |
| `drop` | `snowPuff` · `puffBurst` | 10,011 | 2,992–10,052 |
| `leanClose` | `snowGauge` · `gaugeLean` | 43,167 | 51,054 |
| `spinFront` | `snowGauge` · `gaugeSpin` | 75,358 | 51,054 |
| `bigSnowCity` | `snowDump` · `snowDumpCity` | 22,054 | 7,632–14,692 |
| `bigSnowHero` | `snowDump` · `snowDumpHero` | 50,256 | 34,230 |
| `bigRainCity` | `rainBurst` · `rainBurstCity` | 27,394 | 5,512–12,572 |
| `bigRainHero` | `rainBurst` · `rainBurstHero` | 67,572 | 32,110 |
| `bigHeatCity` | `heatShimmer` · `heatShimmerCity` | 18,395 | 7,842–14,902 |
| `bigHeatHero` | `heatShimmer` · `heatShimmerHero` | 53,790 | 34,440 |
| `bigColdCity` | `coldSnap` · `coldSnapCity` | 17,076 | 8,852–15,912 |
| `bigColdHero` | `coldSnap` · `coldSnapHero` | 55,401 | 35,450 |
| `duelStareBear` | `boltAvatar` · `rivalStareBolt` | 23,920 | 48,590 |
| `duelStareBolt` | `bearAvatar` · `rivalStareBear` | 23,901 | 48,590 |
| `duelStareSun` | `snowmanAvatar` · `rivalStareSnowman` | 23,922 | 40,542 |
| `duelStareSnowman` | `sunAvatar` · `rivalStareSun` | 23,335 | 40,542 |
| `duelStareYeti` | `dropAvatar` · `rivalStareDrop` | 22,357 | 56,149 |
| `duelStareDrop` | `yetiAvatar` · `rivalStareYeti` | 22,382 | 56,149 |
| `duelStareCactus` | `penguinAvatar` · `rivalStarePenguin` | 26,841 | 45,264 |
| `duelStarePenguin` | `cactusAvatar` · `rivalStareCactus` | 26,877 | 45,264 |
| `duelFlexBear` | `boltAvatar` · `rivalFlexBolt` | 34,903 | 48,590 |
| `duelFlexBolt` | `bearAvatar` · `rivalFlexBear` | 34,696 | 48,590 |
| `duelFlexSun` | `snowmanAvatar` · `rivalFlexSnowman` | 32,680 | 40,542 |
| `duelFlexSnowman` | `sunAvatar` · `rivalFlexSun` | 34,066 | 40,542 |
| `duelFlexYeti` | `dropAvatar` · `rivalFlexDrop` | 34,017 | 56,149 |
| `duelFlexDrop` | `yetiAvatar` · `rivalFlexYeti` | 29,822 | 56,149 |
| `duelFlexCactus` | `penguinAvatar` · `rivalFlexPenguin` | 37,877 | 45,264 |
| `duelFlexPenguin` | `cactusAvatar` · `rivalFlexCactus` | 37,147 | 45,264 |
| `duelSlumpBear` | `boltAvatar` · `rivalSlumpBolt` | 34,720 | 48,590 |
| `duelSlumpBolt` | `bearAvatar` · `rivalSlumpBear` | 34,982 | 48,590 |
| `duelSlumpSun` | `snowmanAvatar` · `rivalSlumpSnowman` | 34,047 | 40,542 |
| `duelSlumpSnowman` | `sunAvatar` · `rivalSlumpSun` | 32,707 | 40,542 |
| `duelSlumpYeti` | `dropAvatar` · `rivalSlumpDrop` | 29,949 | 56,149 |
| `duelSlumpDrop` | `yetiAvatar` · `rivalSlumpYeti` | 33,888 | 56,149 |
| `duelSlumpCactus` | `penguinAvatar` · `rivalSlumpPenguin` | 37,176 | 45,264 |
| `duelSlumpPenguin` | `cactusAvatar` · `rivalSlumpCactus` | 37,899 | 45,264 |
| `duelShakeBear` | `boltAvatar` · `rivalShakeBolt` | 27,708 | 48,590 |
| `duelShakeBolt` | `bearAvatar` · `rivalShakeBear` | 27,735 | 48,590 |
| `duelShakeSun` | `snowmanAvatar` · `rivalShakeSnowman` | 26,243 | 40,542 |
| `duelShakeSnowman` | `sunAvatar` · `rivalShakeSun` | 26,263 | 40,542 |
| `duelShakeYeti` | `dropAvatar` · `rivalShakeDrop` | 21,996 | 56,149 |
| `duelShakeDrop` | `yetiAvatar` · `rivalShakeYeti` | 21,968 | 56,149 |
| `duelShakeCactus` | `penguinAvatar` · `rivalShakePenguin` | 28,154 | 45,264 |
| `duelShakePenguin` | `cactusAvatar` · `rivalShakeCactus` | 28,156 | 45,264 |

<details>
<summary>All 72 toys with the shared rig</summary>

The seven actions cost 14,411 bytes once for the roster. Each city adds zero motion files, zero mesh bytes and zero triangles to use them. The last column includes the optional powder. See [city objects](city-objects.md) for the underlying models. Each row has its own `studio/cities/<stem>/` film, contact sheet and seven action folders.

| Stem | Existing mesh in triangles | With powder |
|---|---:|---:|
| `cityAlbuquerque` | 2,584 | 4,204 |
| `cityAnchorage` | 3,104 | 4,724 |
| `cityAtlanta` | 2,456 | 4,076 |
| `cityAustin` | 4,352 | 5,972 |
| `cityBangor` | 1,652 | 3,272 |
| `cityBillings` | 1,712 | 3,332 |
| `cityBirmingham` | 1,608 | 3,228 |
| `cityBoise` | 3,128 | 4,748 |
| `cityBoston` | 4,200 | 5,820 |
| `cityBuffalo` | 8,432 | 10,052 |
| `cityBurlington` | 2,444 | 4,064 |
| `cityCaribou` | 3,684 | 5,304 |
| `cityCharleston` | 7,016 | 8,636 |
| `cityCharlotte` | 2,924 | 4,544 |
| `cityCheyenne` | 8,092 | 9,712 |
| `cityChicago` | 4,136 | 5,756 |
| `cityCincinnati` | 4,024 | 5,644 |
| `cityCleveland` | 2,624 | 4,244 |
| `cityColumbus` | 3,080 | 4,700 |
| `cityDallas` | 1,912 | 3,532 |
| `cityDenver` | 3,240 | 4,860 |
| `cityDesMoines` | 8,060 | 9,680 |
| `cityDetroit` | 5,708 | 7,328 |
| `cityDuluth` | 3,552 | 5,172 |
| `cityElPaso` | 1,776 | 3,396 |
| `cityErie` | 2,180 | 3,800 |
| `cityFairbanks` | 2,640 | 4,260 |
| `cityFargo` | 2,952 | 4,572 |
| `cityHonolulu` | 4,052 | 5,672 |
| `cityHouston` | 3,860 | 5,480 |
| `cityIndianapolis` | 3,564 | 5,184 |
| `cityJacksonville` | 3,436 | 5,056 |
| `cityJuneau` | 3,592 | 5,212 |
| `cityKansasCity` | 3,768 | 5,388 |
| `cityLasVegas` | 2,792 | 4,412 |
| `cityLosAngeles` | 2,768 | 4,388 |
| `cityLouisville` | 3,888 | 5,508 |
| `cityMadison` | 3,568 | 5,188 |
| `cityMemphis` | 7,456 | 9,076 |
| `cityMiami` | 4,248 | 5,868 |
| `cityMilwaukee` | 2,436 | 4,056 |
| `cityMinneapolis` | 3,464 | 5,084 |
| `cityMobile` | 3,636 | 5,256 |
| `cityNashville` | 5,128 | 6,748 |
| `cityNewOrleans` | 4,456 | 6,076 |
| `cityNewYork` | 4,968 | 6,588 |
| `cityOklahomaCity` | 5,648 | 7,268 |
| `cityOmaha` | 4,952 | 6,572 |
| `cityOrlando` | 1,616 | 3,236 |
| `cityPhiladelphia` | 2,924 | 4,544 |
| `cityPhoenix` | 2,800 | 4,420 |
| `cityPittsburgh` | 2,760 | 4,380 |
| `cityPortland` | 2,700 | 4,320 |
| `cityRaleigh` | 4,472 | 6,092 |
| `cityReno` | 5,484 | 7,104 |
| `cityRichmond` | 3,420 | 5,040 |
| `cityRochester` | 2,964 | 4,584 |
| `citySacramento` | 5,520 | 7,140 |
| `citySaltLakeCity` | 3,232 | 4,852 |
| `citySanAntonio` | 5,132 | 6,752 |
| `citySanDiego` | 2,228 | 3,848 |
| `citySanFrancisco` | 5,000 | 6,620 |
| `citySavannah` | 5,676 | 7,296 |
| `citySeattle` | 6,084 | 7,704 |
| `citySiouxFalls` | 4,156 | 5,776 |
| `citySpokane` | 4,976 | 6,596 |
| `cityStLouis` | 1,372 | 2,992 |
| `citySyracuse` | 5,420 | 7,040 |
| `cityTampa` | 2,528 | 4,148 |
| `cityTucson` | 3,212 | 4,832 |
| `cityTulsa` | 2,436 | 4,056 |
| `cityWashington` | 7,336 | 8,956 |

</details>


#### Signature motion costs

The two sample teams plus Cheyenne use **109,023 bytes** for 17 toys. Boston and Houston from the wider pool add **11,465 bytes**, giving **120,488 bytes** including their catalog entries. No meshes or stills change. These bytes are included in the motion totals above. Buffalo includes the silent flurry. The last column is the draw at the score, with both meshes where applicable.

| Toy | Cue bytes | Catalog bytes | Added bytes | Triangles |
|---|---:|---:|---:|---:|
| Buffalo | 12,644 | 380 | 13,024 | 10,052 |
| Seattle | 5,383 | 228 | 5,611 | 6,084 |
| Phoenix | 5,141 | 230 | 5,371 | 2,800 |
| San Antonio | 6,284 | 240 | 6,524 | 5,132 |
| Miami | 5,026 | 222 | 5,248 | 4,248 |
| Denver | 4,580 | 227 | 4,807 | 3,240 |
| Chicago | 5,114 | 229 | 5,343 | 4,136 |
| New Orleans | 5,541 | 243 | 5,784 | 4,456 |
| Portland | 5,354 | 232 | 5,586 | 2,700 |
| Orlando | 5,508 | 230 | 5,738 | 1,616 |
| Cleveland | 5,780 | 238 | 6,018 | 2,624 |
| Reno | 5,599 | 216 | 5,815 | 5,484 |
| Kansas City | 4,843 | 242 | 5,085 | 3,768 |
| Sioux Falls | 6,042 | 241 | 6,283 | 4,156 |
| Bangor | 5,472 | 224 | 5,696 | 1,652 |
| Los Angeles | 8,857 | 240 | 9,097 | 2,768 |
| Cheyenne | 7,759 | 234 | 7,993 | 8,092 |
| Boston | 4,926 | 227 | 5,153 | 4,200 |
| Houston | 6,082 | 230 | 6,312 | 3,860 |

<!-- End studio index -->

## Flutter

Import `package:fantasy_weather/globe/cast.dart` and use `controller.cast` once the existing `GlobeController` is ready. Prewarming is optional. It queues asset work on a background worker. An early placement starts its clock once the mesh is ready.

```dart
final cast = controller.cast;
await cast.prepare(CastModel.mascot);
await cast.place(
  clip: CastClip.welcome,
  cue: 'enter',
  anchor: const CastAnchor.globe(x: .493, y: .295, height: 164),
);
// On a later UI action
await cast.play(CastClip.cheer, cue: 'cheerBig');
await cast.score();
await cast.clear(slot: 'hero');
```

| Action | Contract |
| --- | --- |
| `prepare(model)` | Queue the signed package for that model. No pose or display update. |
| `place(slot:, model:, anchor:, clip:, cue:, prop:, propCue:, fill:, allowCityOverlap:)` | Defaults to `hero`, `mascot`, a globe anchor, `wave`, 0 and false. Repeating the same model and cue updates the anchor and overlap policy while preserving the playhead. Changing model replaces that actor. Up to 16 named slots share a stage. |
| `play(clip, slot:, cue:, prop:, propCue:)` | Restart an authored take on any matching model. Without a cue, the original mascot player blends from the current pose over 250 ms after releasing any grip. `wave`, `point`, `rain`, `snow`, `heat`, `cheer`, `gauge`, `wait`, `oops`, `dance`, `shuffle`, `welcome` and `landing` are available. |
| `interact(action:, prop:, fill:, slot:)` | Play a single gesture with the shared snow gauge. Use `nudge` for a portrait and the other gestures for the mascot. |
| `setFill(fraction, slot:)` | Normalized 0 through 1. The native fill parameter reaches the new value in 1.2 s from its current value. Only a model with a meter reads that parameter. |
| `score(slot:)` | A short glint and bloom, independent of the current clip. |
| `clear(slot:)` | Remove the actor and any prop. `clear()` removes all actors and releases resident meshes. |

The default slot for play, setFill and score is `hero`. Place it before targeting it. For the original mascot clips, request `landing` only on completion of the draft. The actor performs that jump once during its lifetime. `welcome` already includes the 300 ms wait and 40 pt drop. No Flutter timer or animation controller is needed.

### Playing with the snow gauge

Open **League → Settings → Look development controls → Layers → Camera → Snow gauge moves**. Choose **Play mascot sequence** for all nine gestures in order, any individual gesture to repeat it, or **Yeti checks the gauge**. The picker uses the saved Buffalo sample, 7.3 inches on a 10-inch scale, with 0.62 as a stand-in if the sample is unavailable. The studio examples use 0.73 and a full gauge for the hug. The game supplies its own reading.

```dart
final cast = controller.cast;
await cast.prepare(CastModel.mascot);
await cast.prepare(CastModel.snowGauge);
await cast.place(
  anchor: const CastAnchor.card(x: .5, y: .45, height: 148),
);
await cast.interact(
  prop: CastModel.snowGauge,
  action: CastInteraction.measure,
  fill: .62,
);
// Later, on a score
await cast.interact(action: CastInteraction.bump);
// On the next screen, give the same prop to a bust
await cast.clear(slot: 'hero');
await cast.place(slot: 'coach', model: CastModel.yetiAvatar);
await cast.interact(slot: 'coach', action: CastInteraction.nudge, fill: .62);
```

| CastInteraction | Seconds | What to watch |
|---|---:|---|
| `welcome` | 3.20 | Step in, carry the ruler by its side and plant it in the bank. |
| `lean` | 2.90 | Rest a palm on the cap, wink and give a thumbs-up. |
| `measure` | 3.60 | Follow the rising snow, touch the actual reading at 1.80 s and nod. |
| `hug` | 3.10 | Pull the full ruler in with both mitts and squeeze. |
| `snow` | 3.50 | Tip the cap over the headband, then shake off the powder. |
| `bump` | 2.10 | Wind up, bump the side and light up the marks on contact. |
| `spin` | 3.25 | Turn the gauge twice from its rear hub and catch it. |
| `peek` | 3.30 | Step behind the ruler and lean out. |
| `slip` | 2.70 | Skid, catch the tipping ruler and find balance. |
| `nudge` | 3.00 | Any of the eight busts looks at a smaller gauge that tips and settles. |

One slot holds a pair. The prop follows its anchor and has its own transform, skin, lighting and contact shadow. It shares the standalone meter asset and needs no second Flutter placement. Actor and prop share the same overlap policy. Allow room to either side for the spin. Keep the reading and units accessible in Flutter.

The `cast` payload for the first interaction is `{"action":"interact","slot":"hero","prop":"snowGauge","move":"measure","fill":0.62}`. Only `action` in the Dart call is required. If omitted, `fill` keeps the previous target except for `hug`, which defaults to 1. Pass a finite fraction from 0 to 1. An unknown slot, wrong actor or unsupported prop fails without changing the stage. `setFill` also works on a paired slot.

Each call queues one gesture and returns without waiting for playback. The display link samples continuous curves, including between 60 Hz review frames. While the packages load, the most recent gesture wins. The actor breathes beside the gauge after the action. `play(CastClip.gauge)` holds the lean instead. Another `play` releases the gauge. A new command during a grip first completes or unwinds the reach on its own path, carrying the incoming motion. Repeated commands during release change the destination. This can delay the new gesture by about a second. Use `clear` for immediate removal.

With Reduce Motion, a pair holds one representative pose at the requested level and suppresses accents. If either model fails or the device is under serious thermal pressure, both actors become stills. The fallback art cannot show a precise reading. See [the rig and size measurements](cast-pipeline.md#measured-size) and the [paired checks](#shared-gauge-checks).

### Weather gauges

Try **League → Settings → Look development controls → Layers → Camera → Preview a gauge**. Pick a reading and watch it rise. A brief reflection crosses the face when it settles. Pan through the model to move the planet. **Hide model** or **Back to the game** clears the preview. These controls use a private slot on the existing stage.

Place a meter at a known value with `place(fill:)` or send its next reading with `setFill`. Use your own full-scale value and display the units in Flutter. The response takes 1.2 seconds from the current reading, including if interrupted. With Reduce Motion the reading changes immediately. A separate `score` command triggers the reflection.

```dart
final cast = controller.cast;
await cast.prepare(CastModel.rainGauge);
await cast.place(
  slot: 'rain',
  model: CastModel.rainGauge,
  anchor: const CastAnchor.card(x: .5, y: .43, height: 152),
);
await cast.setFill((inches / 5).clamp(0.0, 1.0), slot: 'rain');
await cast.score(slot: 'rain'); // On a scoring event.
await cast.clear(slot: 'rain'); // When leaving the screen.
```

The picker uses the Dec 21–27 sample, independent of live game state. The ruler capacities below are for this review. Only the picker resolves the saved thunder report automatically. A normal `place` or `setFill` always uses the supplied fraction.

| CastModel | Source in the picker | What changes with the level |
|---|---|---|
| `snowGauge` | Buffalo snow, 7.3 in of 10 | A strip of frost and a small clump rise beside the ticks. |
| `rainGauge` | New Orleans rain, 2.67 in of 5 | Blue liquid, bubbles, meniscus and splash inside a clear tube. |
| `heatGauge` | Chicago above normal by 9.7°F of 12 | Red stem beside a turning sun. |
| `coldGauge` | Phoenix below normal by 3.5°F of 12 | Blue stem inside the frost. |
| `lightning` | KMSY thunder, Dec 23 at 05:33 UTC | The bolt gains intensity. The drops move separately. |

Metal renders the gauges with the same light and depth as the cloud. The flat fallback is the static reference art. Keep the numerical value available in the screen for accessibility and when a fallback is displayed.

The local gallery at `/#gauges` includes the reference pairs, four views, six-second turntables and four-second full-range studies. Those studies sweep through every value. The simulator captures in `media/cast/gauges/simulator2/` use the reference-camera values. The actual menu and touch run is in `media/cast/gauges/picker/`. Two Reduce Motion frames 980 ms apart matched pixel for pixel in the meter region. A simulated missing asset produced the same cold gauge as forcing the still. Device measurements in the earlier studies below refer to the builds listed there.

### Avatar busts

Open **Layers → Camera → Preview an avatar** in the look controls. Tap any portrait to put the corresponding bust on the planet with a score glint. **Hide model** or **Back to the game** removes it.

Use `CastModel.bearAvatar`, `boltAvatar`, `cactusAvatar`, `dropAvatar`, `penguinAvatar`, `snowmanAvatar`, `sunAvatar` or `yetiAvatar`. The base of the shoulders is the anchor. A placement starts its own four-second idle cycle. No `play`, timer or per-frame position updates are needed. For instance, after a player selects a portrait and the layout is known, use the following commands at the corresponding events.

```dart
await controller.cast.prepare(CastModel.penguinAvatar);
await controller.cast.place(
  slot: 'captain',
  model: CastModel.penguinAvatar,
  anchor: const CastAnchor.globe(x: .5, y: .43, height: 126),
);
await controller.cast.score(slot: 'captain'); // When this player scores.
await controller.cast.clear(slot: 'captain'); // On leaving the screen.
```

The local gallery at `/#avatars` has each original beside the rendered model, the finished four views, a six-second turn and a four-second score study. The local archive uses `media/cast/<model>/` and `media/cast/turnaround/`. The simulator images are in `media/cast/avatars/simulator/`. Both the Reduce Motion pair and forced still versus failed load matched pixel for pixel. The regular game test in `media/cast/avatars/picker/` shows a UIKit pan through the yeti, a tap on Buffalo and the return to the game. At the closer angle the front bar passes in front of the bust.

### City objects

Use **League → Settings → Look development controls → Layers → Camera → Preview a city**. Choose a city to see its toy above the globe. The bison nods, trumpet keys move in sequence and film reels turn. A six-second loop runs on the display clock. Reduce Motion holds the model at rest.

The [inventory and code sample](city-objects.md) cover the scorer IDs, display sizes and fallback. Call `CastModel.forCity(id)` for the model and `model.art(points: 44)` for a transparent list image. See the comparison at `/#cities` or `media/cast/city-objects/proof.png`. Earlier timing tables describe the retired skyline build.

### Anchors

Heights are nominal standing heights in logical points, measured from the feet to the head. Arms, props, confetti and jumps can extend past the nominal bounds. Positions use the native globe viewport as their frame of reference.

- `CastAnchor.globe(x:, y:, height:)` projects the feet onto the planet along the specified screen ray. Supply x and y as fractions between 0 and 1. The model follows that slot as the globe rotates beneath it. A ray outside the limb positions it in space.
- `CastAnchor.location(latitude:, longitude:, height:)` is a geographic pin in degrees. An actor on the far hemisphere is culled. The pin tracks camera motion without updates from Flutter.
- `CastAnchor.card(x:, y:, height:)` uses the same screen fractions in a foreground plane with a soft foot shadow. It still belongs to the Metal view. Reserve transparent space for it when laying out Flutter glass, sheets or cards. An opaque Flutter layer drawn above this view covers the actor. Send a new placement when the layout changes.

The plane and model keys are closed sets. The channel method `cast` takes an action string and the named arguments. `place` uses `plane`, `x`, `y`, `height`, `model`, `clip`, `fill` and `slot`. For `location`, x is latitude and y is longitude. The fill action is `fill` with a numeric `value`. Invalid commands return a `cast` error without changing the scene.

### City annotations

The default puts a placed actor and its props in front of the city bars, weather at the bars, markers, duel arc and lettering. This applies to all three anchor types, including the draft’s `landing` clip. A geographic pin still disappears across the horizon. Flutter controls above the Metal view retain their usual stacking order. Touch routing is unchanged.

Pass `allowCityOverlap: true` to `cast.place` for a model that can sit behind a closer bar and under markers and labels. The option is per placement. Playback keeps it. Replacing the placement without the option restores foreground drawing. The channel accepts a boolean and treats an omitted key as false.

The renderer keeps the actor’s contact shadow on the ground, draws the columns, then resets only depth and draws the foreground meshes into the same linear HDR color. The fresh depth preserves occlusion between hands and props. When a marker, duel label or saved transition frame follows, its shader skips the pixels covered by those meshes, including the contributing texels during a reduced-resolution move. Gaps in the silhouette still show the map. In ordinary play depth stays on the GPU tile.

Flutter chooses label widths and sides after projection. At rest, the globe keeps each city’s ID and coordinates but reports `visible: false` for roofs whose label could intersect the actor’s vertical range. This reserves room for the full motion and may hide a pill to the side. Clearing or replacing the placement refreshes the list. No per-frame channel traffic is needed. See the simulator pairs at `/#cast-order` and in `media/cast/compositing/`. Earlier touch studies below show the original layer order.

### Rendering and recovery

Normal draws share the planet's sun, night texture, lightning signal, HDR target and bloom. The studio lights point at the actor. The glow follows its moving highlights. A depth-tested shadow darkens the sphere under the feet. [Pipeline and size](cast-pipeline.md) and [route comparison](cast-route.md) describe the assets and choice of renderer.

A missing or malformed resource, a memory warning or serious/critical thermal pressure switches to the local transparent WebP. The fallback is noninteractive. Normal thermal recovery reuses a loaded model. After a memory warning call `prepare` for each model to reload. The still stays in place until that model is ready, and the animation clock continues through recovery. Clearing the cast also invalidates pending loads, so a late result cannot restore an old screen. Reduce Motion holds one representative pose and suppresses the entrance, dance, confetti and glint. Clear actors before leaving the screen.

## Replay on the phone

In the normal game open **League → Settings → Look development controls → Layers → Camera → Play mascot reel**. Layers is the stack icon at the upper right. The menu closes and the cloud appears by the upper limb. The reel repeats every 16.5 seconds. Both dances lead into a single landing per pass. With Reduce Motion enabled, **Show mascot** displays the still pose.

Use the same menu to stop playback, or tap **Back to the game**. The reel uses its own actor, leaving the controller's named slots, current camera and weather settings intact. Pan and tap city bars during the preview. The internal replay resets the landing gate between passes. Normal placements still play their landing once.

The iPhone timing build `0278c8e` runs the test sequence via launch arguments. The menu came after those traces. The recording in `media/cast/mascot/look-preview1/preview.mp4` shows the simulator crossing into the next pass in the menu version. The stills alongside it show the UIKit pan, Buffalo tap and return to the game.

## Shared gauge checks

The Mac comparison at `/#polish` and `media/cast/polish/reel.mp4` runs for 112 seconds at 60 fps. Shots 1–26 compare the original motion in `dcde12f` with the updated rig and choreography in `97228a4`. Shots 27–36 show the ten new interactions simultaneously from two angles. See the [pipeline](cast-pipeline.md#a-shared-prop) for source and rig details. The local `index.md` has the 36 timecodes, a note for each clip and the critique. `contact-sheet.png` has matching numbers. `gauge-play.mp4` shows just the new motions. `simulator.mp4` shows the phone layout with the nine mascot gestures from the actual picker.

The most convincing weight shifts are the plant, cap press and slip. At a small size, the long reach can read as a rubber hose and the spin hides the rear wrist. The two mitten shapes close together. The cold meter has the quietest response, the yeti's fur moves in groups and the sun and snowman rely mainly on head angle. The two jumps use different timing but share a raised-fist silhouette.

Run `tool/cast/contacts.sh` on the Mac to check the shipped assets. It samples 66,437 poses including four measure heights, the eight busts, all 13 cues entering and leaving each mascot gesture, and an interruption initiated on every 120 Hz frame of each gesture. At each interruption it probes seven points along the release and four in the next blend. The maximum measured incursion was 0.0000007 model units against a limit of 0.0001. This checks skin vertices against the moving cap envelope and a rounded panel. It cannot exclude every possible collision between samples. Separate native tests check active socket error below 0.00001, the hand and finger arcs, loop boundaries, fill changes, memory pressure and reduced motion.

A wider transition sweep caught a waving hand crossing the ruler on entry, even though the individual grips passed. The prop now approaches from the outside with its bank and shadow. The first 16 s mixed route also caught a lingering second draw during `oops` after `gauge` and `wait`. The held lean now releases its palm sooner. Both changes are in `7ac30b5`. The standalone studio gestures and the nine-gesture picker sequence use the same motion as before this transition fix. An additional local stress run tested 328,194 combinations of sampled poses across source phases, repeated commands during the crossfade and early exits. It found no incursion above the same threshold.

For an installed build use a fresh path for each run.

```sh
GLOBE_CAST_ACTION=slip GLOBE_CAST_FILL=.73 \
  tool/cast/measure.sh simulator "$SIMULATOR_UDID" "$MEDIA/slip" mascot
GLOBE_CAST_ACTION=nudge GLOBE_CAST_FILL=.73 \
  tool/cast/measure.sh simulator "$SIMULATOR_UDID" "$MEDIA/nudge" yetiAvatar
```

Replace `simulator` and the target ID only during an authorized phone session holding the shared lock. Both commands collect 16 s off and 16 s on. Omit `GLOBE_CAST_ACTION` for the mixed tour. The harness checks the model identifier, draw count, triangle budget and cue sequence on the frame trace. A mascot and gauge draw 51,054 triangles and a yeti and gauge draw 51,562. Every model has one material.

### iPhone 15 Pro · Slip and catch

On December 29, 2026 (Eastern time) the signed release `6706d6d` ran one off/on pair on an iPhone 15 Pro with iOS 27.2.1. The full globe with city bars and the two active models held **119.98 fps**. The device requested 120 Hz and stayed nominal throughout both runs. Automatic quality kept the sky and ground at the full 1,179-pixel width. No frame reused the scenery.

Each 16 s sample followed 1.5 s of warm-up. The instrumented route used an identical orbit camera, a fixed sun, bundled weather, 11 visible bars and a 1179 × 2556 drawable. The control had no cast. Every active frame drew the mascot and gauge, 51,054 triangles in total. The reading was 0.73. The three numbers in each timing column are median, p95 and maximum in milliseconds, calculated from the microsecond frame CSV.

| Cast | Presentations | fps | Presentation interval | CPU to commit | GPU |
|---|---:|---:|---:|---:|---:|
| Off | 1,919 | 119.98 | 8.335 / 8.336 / 8.336 | 0.494 / 0.700 / 1.066 | 6.537 / 6.897 / 7.107 |
| Slip and catch | 1,919 | 119.98 | 8.335 / 8.336 / 8.336 | 0.724 / 0.900 / 1.280 | 6.465 / 6.874 / 7.134 |

Neither run skipped a submission, committed late, exceeded the GPU budget or used fallback art. CPU p95 increased by 0.200 ms. The small GPU p95 decrease falls within run-to-run variation. The slowest active GPU frame left about 1.20 ms of an 8.33 ms GPU budget. This test measures the short, warmed orbit route only. It does not establish sustained thermal behavior, loading time or frame rate during simultaneous sheet gestures.

The raw `frames.csv` and `metrics.json` pairs, plus `summary.json`, are under `media/cast/polish/phone/`. The CSV rounds individual timestamps to microseconds. That accounts for small differences from the aggregate percentiles in the app's JSON. The normal game was relaunched on **This week** after the pair.

### Simulator measurements

The debug iPhone 18 Pro simulator D351 requested 60 Hz at 1206 × 2622. Each pair below is **off / on** at nominal thermal state. Times are milliseconds. Draw intervals use the start of each callback because the simulator exposes no presentation timestamp. CPU runs from draw start to commit. GPU is command buffer time for the entire globe. Local raw data lives under `media/cast/polish/simulator/<gesture>/`, including `nudge2` for the repeat and `tour-before` for the first rejected tour. The ten individual interactions ran on `97228a4` and the mixed tour on `7ac30b5`.

| Gesture | Frames | fps | Draw p50 | Draw p95 | Draw max | CPU p95 | GPU p95 | GPU max |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| welcome | 960 / 960 | 60.00 / 60.00 | 16.648 / 16.662 | 18.230 / 18.217 | 18.664 / 18.609 | 1.127 / 1.766 | 0.619 / 0.610 | 0.768 / 2.642 |
| lean | 960 / 961 | 60.00 / 60.01 | 16.655 / 16.653 | 18.261 / 18.247 | 18.731 / 18.678 | 1.132 / 1.947 | 0.613 / 0.633 | 0.770 / 3.316 |
| measure | 960 / 960 | 59.99 / 60.00 | 16.664 / 16.663 | 18.223 / 18.230 | 18.651 / 18.671 | 1.128 / 1.885 | 0.614 / 0.619 | 0.708 / 2.936 |
| hug | 960 / 960 | 60.00 / 60.00 | 16.662 / 16.660 | 18.239 / 18.217 | 18.717 / 18.761 | 0.993 / 1.492 | 0.570 / 0.547 | 0.666 / 2.828 |
| snow | 960 / 960 | 60.00 / 60.00 | 16.662 / 16.647 | 18.212 / 18.255 | 18.619 / 18.694 | 1.129 / 1.965 | 0.603 / 0.628 | 0.805 / 2.818 |
| bump | 960 / 960 | 59.99 / 60.00 | 16.661 / 16.660 | 18.236 / 18.227 | 18.747 / 18.633 | 1.087 / 1.978 | 0.596 / 0.626 | 0.673 / 2.696 |
| spin | 960 / 960 | 60.00 / 60.01 | 16.660 / 16.657 | 18.423 / 18.279 | 18.669 / 18.695 | 1.108 / 1.921 | 0.606 / 0.627 | 0.832 / 4.355 |
| peek | 961 / 960 | 60.01 / 60.01 | 16.667 / 16.662 | 18.226 / 18.238 | 18.682 / 18.661 | 1.096 / 1.629 | 0.605 / 0.605 | 0.712 / 2.634 |
| slip | 960 / 960 | 60.00 / 60.00 | 16.662 / 16.657 | 18.236 / 18.230 | 18.717 / 18.672 | 1.124 / 1.962 | 0.600 / 0.631 | 0.705 / 2.995 |
| nudge | 960 / 955 | 60.00 / 59.68 | 16.663 / 16.665 | 18.219 / 18.233 | 18.651 / 89.107 | 1.154 / 1.093 | 0.607 / 0.463 | 0.675 / 1.430 |
| nudge repeat | 960 / 960 | 60.00 / 60.00 | 16.659 / 16.660 | 18.232 / 18.249 | 18.653 / 18.674 | 1.126 / 1.473 | 0.609 / 0.624 | 0.758 / 3.232 |
| tour | 960 / 960 | 60.00 / 60.00 | 16.661 / 16.665 | 18.249 / 18.230 | 18.688 / 18.696 | 1.118 / 1.829 | 0.615 / 0.628 | 0.689 / 3.804 |

No pass used a fallback, skipped a submission or exceeded the requested GPU budget. The first nudge had adjacent 89.107 and 27.572 ms gaps at 4.74 s. The corresponding GPU times were 0.236, 0.303 and 0.245 ms. The gap was already present at the display callback. The repeat had a maximum 18.674 ms interval. Both traces are retained. These short simulator runs cannot establish phone cadence or sustained thermal behavior.

The phone test targets `slip`. It had the highest median GPU time (0.528 ms) and the largest 95th percentile of the per-frame sum of CPU and GPU work (2.580 ms). This sum is a ranking proxy. The two processors can overlap. `lean` had the highest GPU p95 at 0.633 ms, `spin` the largest single GPU time at 4.355 ms, and `nudge` the highest triangle count.

### Touch and accessibility

On D351, a UIKit drag through the active preview rotated the map and a tap on a bar opened Reno. The screen images in `simulator/` include `menu.png`, `pan.png`, `reno.png` and `yeti.png`. In `simulator/access/`, the 984 × 758 actor region at 0.260 and 1.870 s matched pixel for pixel under Reduce Motion. A simulated failed load matched the forced two-still version. The normal moving frames differed over the same interval. The mixed tour on D351 ran at 60.00 fps. The final frame with the gauge came at 10.036 s. Its first frame without the gauge came at 10.053 s, ahead of `oops` at 10.35 s. The recording is in `simulator/combined/simulator.mp4`.

## Reproduce the short reel

The capture harness is opt-in. Set `GLOBE_CAST_DEMO=on` with `GLOBE_MODE=capture` to play the sequence or add `GLOBE_CAST_CLIP=wave` to hold one clip. Set `GLOBE_CAST_TIME=0` for a fixed pose. Use `GLOBE_CAST_REDUCED=1` for a motion-free rehearsal, or `GLOBE_CAST_DEMO=fault` to exercise the missing-model fallback. `GLOBE_CAST_AT=0.5,0.32,150` changes the anchor. With `simctl` prefix these names with `SIMCTL_CHILD_`.

From `app/`, use an installed build and a fresh directory for each run. Device measurements require the shared phone lock. These commands neither sign nor install a build.

```sh
tool/cast/record.sh "$SIMULATOR_UDID" "$MEDIA/reel"
tool/cast/measure.sh simulator "$SIMULATOR_UDID" "$MEDIA/simulator"
tool/cast/measure.sh device "$DEVICE_ID" "$MEDIA/phone"
```

The default 16-second test visits every clip and both dances. Append a model name such as `yetiAvatar` to the measurement command to run a pair with a single idle object. The analysis checks the actual actor identifier and rendered triangle count. It fixes UTC, weather, camera and bars, and requests the same cadence in the off control. `timing.py` checks the model count, triangle budget, slot fallback and cue order in the frame CSV. It uses real presentation timestamps on hardware and draw starts on the simulator. The separate five-minute quality route is outside this study.

## Gauge and avatar cost on the simulator

The iPhone 18 Pro simulator D351 ran the paired 16 s route at nominal thermal state and a requested 60 Hz. This is a debug simulator measurement of draw starts and GPU command buffer timing. It cannot establish iPhone presentation cadence or sustained thermal performance. The targets cover the only transparent gauge and the highest triangle count among the busts. Raw traces are under `media/cast/<model>/sim-bust/`.

| Model | State | Triangles | Draws | fps | Interval p50 / p95 / max (ms) | GPU p50 / p95 / max (ms) |
|---|---|---:|---:|---:|---|---|
| yetiAvatar | Off | 0 | 956 | 59.75 | 16.666 / 18.189 / 85.350 | 0.260 / 0.361 / 0.526 |
| yetiAvatar | On | 28,478 | 960 | 60.00 | 16.666 / 18.158 / 18.823 | 0.257 / 0.368 / 1.472 |
| rainGauge | Off | 0 | 960 | 60.00 | 16.666 / 18.162 / 18.670 | 0.253 / 0.368 / 0.469 |
| rainGauge | On | 18,784 | 960 | 60.00 | 16.666 / 18.214 / 18.651 | 0.305 / 0.415 / 1.162 |

The 85.350 ms outlier occurred with the stage empty. All four runs had zero reported skipped submissions, zero GPU overruns and no fallbacks. The GPU p95 changes were +0.007 ms for the yeti and +0.047 ms for the rain gauge. These are single pairs. The traces do not isolate the cause of callback jitter.

## Earlier city islands on the simulator (retired)

On December 29, 2026 the same iPhone 18 Pro simulator D351 ran a 16 s off/on pair for Miami, which has the most triangles, and Seattle, which has the largest package and independent rain, cloud, ferry and wheel motion. All four traces were nominal and requested 60 Hz under Automatic quality. This is draw timing on the simulator. It cannot verify 120 Hz on hardware.

| Model | State | Triangles | Draws | fps | Interval p50 / p95 / max (ms) | GPU p50 / p95 / max (ms) |
|---|---|---:|---:|---:|---|---|
| miamiIsland | Off | 0 | 960 | 60.00 | 16.667 / 17.376 / 17.673 | 0.239 / 0.320 / 0.435 |
| miamiIsland | On | 28,994 | 959 | 60.00 | 16.667 / 17.299 / 17.663 | 0.240 / 0.316 / 1.521 |
| seattleIsland | Off | 0 | 960 | 60.00 | 16.666 / 17.244 / 17.657 | 0.237 / 0.324 / 0.479 |
| seattleIsland | On | 28,006 | 959 | 60.00 | 16.666 / 17.941 / 18.637 | 0.235 / 0.317 / 0.389 |

Each active frame reported the correct model and full triangle count. There were no skipped submissions, GPU overruns or fallbacks. The Seattle interval p95 rose by 0.697 ms. The small differences in GPU p95 are within run-to-run variation. The data cover a warm renderer with one island at a time. The local traces are under `media/cast/<model>/sim-islands/`. The earlier physical-device pair below measured the mascot only.

## Production mascot on the simulator

On December 29, 2026 the iPhone 18 Pro simulator D351 requested 60 Hz at 1206 × 2622. All three pairs kept the 13 cue labels in order. No callback switched to a fallback, skipped submission or exceeded the requested GPU budget. The initial and repeat traces used 27,734 triangles. The final pair on `586921f` used 29,858, including the new snow and rain details. Each figure uses a single indexed draw, with inactive attachments clipped in the vertex stage.

| Trial | Model | Thermal | Frames | Draw Hz | Median / p95 / max interval, ms | Median / p95 GPU, ms |
| --- | --- | --- | ---: | ---: | --- | --- |
| Initial | Off | nominal | 960 | 60.00 | 16.667 / 18.223 / 18.640 | 0.422 / 0.550 |
| Initial | On | nominal | 957 | 59.75 | 16.664 / 18.264 / 78.583 | 0.305 / 0.548 |
| Repeat | Off | nominal | 960 | 60.00 | 16.666 / 18.240 / 18.683 | 0.220 / 0.319 |
| Repeat | On | nominal | 960 | 60.01 | 16.663 / 18.245 / 18.639 | 0.418 / 0.551 |
| Final | Off | nominal | 959 | 59.99 | 16.663 / 18.244 / 18.648 | 0.292 / 0.530 |
| Final | On | nominal | 960 | 60.00 | 16.658 / 18.214 / 18.653 | 0.432 / 0.554 |

In the final pair, CPU time to commit at p95 was 1.074 ms off and 1.716 ms on, both nominal. Dance and shuffle accounted for 105 and 108 frames respectively, with GPU p95 of 0.550 ms and 0.542 ms at nominal. The highest GPU time was 2.615 ms in snow. The control window had one fewer display callback. Neither side had a draw interval longer than 1.5 requested frames.

At 12.97 s in the first dance trace the simulator delayed the next display callback by 78.584 ms. The preceding frame took 0.707 ms to commit and 0.210 ms in the GPU proxy. The next frame took 0.680 and 0.273 ms respectively. The trace establishes where the delay occurred. It cannot identify the host cause. The repeat and final pairs had no comparable gap. Zero presentation timestamps were available on the simulator.

The [local review gallery](../tool/preview.html) serves the reel, turntable, dance studies and all nine reference pairs at `/#cast` with the external archive present. Run `npm start` from `app/` as described in the [project guide](../README.md).

The underlying CSVs and JSON are in the project's local `media/cast/mascot/` folder under `trial-a/`, `sim-timing/` and `fit-sim-586921f/`. `reel/simulator.mp4` shows the GPU-rendered clips on the planet in sequence. `touch/` records a UIKit drag starting on the mascot and a real bar tap which opened Buffalo. The selection column passes in front of the model. The final touch sequence is `castV2.png`, `castV2Pan.png` and `castV2Tap.png`.

In `checks/`, the two Reduce Motion dance captures at 0.4 and 1.1 seconds agree pixel-for-pixel across the upper 795 rows. The forced missing-model and forced flat-path captures also agree there. The flat-path test does not heat the phone. Other stills cover the day and night studio lighting, snow interaction and a foreground rain pose.


## iPhone 15 Pro

Development release `0278c8e` ran on December 29, 2026. Both 16-second trials requested 120 Hz throughout under Automatic quality. The drawable stayed at 1179 × 2556 with full-width sky and ground. All 3,839 submitted frames presented. Neither trace dropped a submission, went over the requested GPU budget or had an interval longer than 1.5 requested frames. The difference in counts comes from the boundaries of the timing windows.

| Mascot | Thermal | Presented | Hz | Interval ms p50 / p95 / max | GPU ms p50 / p95 / max | CPU to commit ms p50 / p95 |
| --- | --- | ---: | ---: | --- | --- | --- |
| Off | nominal | 1,920 | 119.98 | 8.335 / 8.336 / 8.336 | 6.436 / 6.862 / 7.097 | 0.566 / 0.689 |
| On | nominal | 1,919 | 119.98 | 8.335 / 8.336 / 8.339 | 6.357 / 6.822 / 7.298 | 0.677 / 0.831 |

All 13 cues ran in sequence. Each presented on-frame recorded one 29,858-triangle actor and zero flat layers. The two dances produced 210 and 216 frames. Their GPU p95 times at nominal were 6.782 ms for dance and 6.810 ms for shuffle. Cheer had the highest GPU time at 7.298 ms, also nominal. The CPU p95 rose by 0.142 ms. The small decrease in GPU p95 is within run-to-run variation. This pair measures a warm renderer over the short orbit sequence with bundled weather. It does not measure loading latency or sustained thermal behavior.

The raw evidence is under `media/cast/mascot/phone-0278c8e/` in the local archive. It contains `off/` and `on/`, each with `frames.csv` and `metrics.json`. Run `python3 tool/cast/timing.py <folder>` on the parent to regenerate `summary.json` with the full cue breakdown.
