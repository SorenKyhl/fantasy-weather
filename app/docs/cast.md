# The 3D cast on the globe

The iOS stage is inside the existing Metal view. Flutter owns placement and sends explicit commands on the existing `earth/<id>` channel. The display link handles skeletal motion, facial shapes, transitions, glimmer, shadow placement and depth. No actor is created in a normal launch until the screen asks for one. No new view intercepts map gestures.

## Cast studio

[Build and verify the animation assets](../tool/cast/studio/README.md) or read the [cue catalog](../assets/cast/motion-catalog.json). These sidecars use the existing skinned models. A cue name is separate from the original `CastClip` enum. The app needs the cue-enabled native channel to play them. Use the older clip or still on a build that lacks that channel.

The local proof for each row is under `media/cast/studio/<cue>/`. Open `film.mp4` for a synchronized Metal comparison, `contact-sheet.png` for the poses or `phone.png` for the 390 px pair. The directory includes transparent renders at the interface sizes and measured costs in `review.json`. These are Mac captures. Phone presentation, loading, compositing, touch and feedback timing require a device pass.

For paired performances, request the primary `cue` and its `prop` and `propCue` together. `stamp` uses `stamp` with `stampStrike`. `win` uses `crown` with `crownLift`. A standalone `drop` may add `snowPuff` with `puffBurst`. Omit the optional pair when the draft already draws its own dust ring. Use a single anchor and playback clock. Only primary impacts send `castHit`. In Reduce Motion the pair holds its matching still ticks and feedback reports `reduced`. The first crown and stamp timings are landing at 0.90 s and strike at 0.42 s.

The portrait cues append a character to the action name. Use `pickedBear` or `arriveBear` on `bearAvatar`, for example. The choosing pose stretches to 115% with arms out at 0.18 s, the hit comes on landing at 0.32 s, and the wave peaks at 0.20 s for a new arrival. The application draws the seat rim. Hold `happy`, `smug`, `worried`, `shocked` or `sad` until the game state changes. Only `taunt`, `cheer`, `arrive` and `picked` have feedback marks.

For ambient life, start with `idleBreath`, then vary the pause with `idleLook`, `idleTap` or `idleStretch`. Switch on a loop boundary. These four idles share their visible neutral pose with the end of all 15 unpaired mascot reactions. Only the hero holds its trophy pose after `win`. The three pick strengths have different silhouettes and contact times. Keep `cheerBig` for the last city. `weatherSnow` catches the first flakes, while `weatherCold` huddles against the wind.

The paired gauge studies use `leanClose` with `snowGauge` and `gaugeLean`, or `spinFront` with `snowGauge` and `gaugeSpin`. These decorative takes show the original review’s 73% reading. Keep the existing live instrument for real scores. On the shipped mascot, the longest shoulder-to-wrist reach changed from 1.377 to 0.889 units on the lean and 1.689 to 1.150 on the spin. The new wrist stays at least 0.174 units in front of the dial through the grip. All 3,692 samples clear the ruler and snow cap. The original `interact` commands still use their procedural paths.

`coldGauge` retains the original reading pivots. The new column and pointer change 11 pixels on the first step at 44 px, up from 6 at a 24/255 channel threshold. See `studio/coldGauge/readings/` for the old and new live fill animation. Every city has a comparison with its local idle under `studio/cities/<stem>/`. Use `studio/lineUp/eight.mp4` to check the stagger. Each start is 36 ticks after the last.

### Collections and invites

The game selects the earned reward. For a week or season win, use `revealWeek` on `weekTrophy` or `revealSeason` on `seasonTrophy`. The badges use `revealSnow`, `revealUpset` and `revealLineup` on `snowBadge`, `upsetBadge` and `lineupBadge`. A model at rest and the last and reduced frames of its cue share the same front pose. Use the model’s WebP in a static collection. Each model stem has a turntable and each cue has a separate comparison film.

`showInvite` flips `inviteTicket` to a blank front. Keep the six-character code as selectable application text. Draw it after 0.9 s or immediately for Reduce Motion. With the catalog camera and the untrimmed square fallback, reserve x = 0.16, y = 0.42, width = 0.48, height = 0.16 as fractions of the square. For the live model these correspond to the flat inset around (−0.225, 0.586, 0.165) in local space. Size the text to fit. Use a separate label for small icons. See `studio/inviteTicket/code-fit.png` and `code-guide.json` for the test. No actual code is stored in the artwork.

### Measured inventory

<!-- Studio index -->
| Model | CST1 bytes | WebP bytes | Net bytes | Triangles | Joints | Design |
|---|---:|---:|---:|---:|---:|---|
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

Models and fallbacks change the bundle by **+1,421,461 bytes** against `3dbbcb5`. Studio adds **2,899,560 bytes** including cues and catalog. The full cast directory is **15,024,584 bytes** before store compression. Films, large PNGs and Blender files stay outside the app.
Portraits already exceed 3 MB (3,482,482 bytes). To trim that set, replace the 512 px fallbacks with 384 px after a visual check. A trial with the same encoder settings saved 69,796 bytes.
Cities already exceed 3 MB (5,977,278 bytes). To trim that set, drop the separate 28 and 44 pt WebPs (723,508 bytes) only after both readers can downsample the 96 pt plates and pass row scrolling checks.

The 117 motion files use **1,464,102 bytes**. The catalog adds **13,997 bytes**. A motion adds zero triangles. The triangle column counts the skinned model. Each city gesture shares one file across all 72 toys.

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
| `drop` | `city` | 0.6 | 0.22 | 2,807 | 1,372–8,432 | Fall 1.5 nominal heights, compress to 72% and bounce once. The interface owns the dust ring. |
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
| `puffBurst` | `snowPuff` | 0.6 | — | 7,204 | 1,620 | Six short powder arcs. Optional partner for standalone drop only. |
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
<!-- End studio index -->

## Flutter

Import `package:fantasy_weather/globe/cast.dart` and use `controller.cast` once the existing `GlobeController` is ready. Prewarming is optional. It queues asset work on a background worker. An early placement starts its clock once the mesh is ready.

```dart
final cast = controller.cast;
await cast.prepare(CastModel.mascot);
await cast.place(
  clip: CastClip.welcome,
  anchor: const CastAnchor.globe(x: .493, y: .295, height: 164),
);
// On a later UI action
await cast.play(CastClip.cheer);
await cast.score();
await cast.clear(slot: 'hero');
```

| Action | Contract |
| --- | --- |
| `prepare(model)` | Queue the signed package for that model. No pose or display update. |
| `place(slot:, model:, anchor:, clip:, fill:, allowCityOverlap:)` | Defaults to `hero`, `mascot`, a globe anchor, `wave`, 0 and false. Reusing a slot updates the anchor and overlap policy. Changing model replaces that actor. Up to 16 named slots share a stage. |
| `play(clip, slot:)` | Mascot only. Blend from the current pose over 250 ms after releasing any grip. `wave`, `point`, `rain`, `snow`, `heat`, `cheer`, `gauge`, `wait`, `oops`, `dance`, `shuffle`, `welcome` and `landing` are available. |
| `interact(action:, prop:, fill:, slot:)` | Play a single gesture with the shared snow gauge. Use `nudge` for a portrait and the other gestures for the mascot. |
| `setFill(fraction, slot:)` | Normalized 0 through 1. The native fill parameter reaches the new value in 1.2 s from its current value. Only a model with a meter reads that parameter. |
| `score(slot:)` | A short glint and bloom, independent of the current clip. |
| `clear(slot:)` | Remove the actor and any prop. `clear()` removes all actors and releases resident meshes. |

The default slot for play, setFill and score is `hero`. Place it before targeting it. The game should request `landing` only on completion of the draft. The actor performs that jump once during its lifetime. `welcome` already includes the 300 ms wait and 40 pt drop. No Flutter timer or animation controller is needed.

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
