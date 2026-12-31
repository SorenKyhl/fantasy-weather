# Cast studio

Use the installed Mac toolchain from [the cast pipeline](../../../docs/cast-pipeline.md). Work in `app/`. The Mac tools and iOS player compile the same [take reader](Take.swift). Android decodes the same files in its [NDK player](../../../android/app/src/main/cpp/cast/cue.cpp). Blender, authoring code, comparison media and the local gallery stay out of the app bundle.

```sh
CAST_REVIEW=0 tool/cast/build.sh avatars    # Eight articulated portrait rigs
tool/cast/build.sh props                    # Stamp, crown and optional powder
tool/cast/build.sh rewards                  # Two trophies, three badges, one ticket
CAST_REVIEW=0 tool/cast/build.sh all        # Rebuild every CST1, WebP, cue and catalog
tool/cast/build.sh all                      # Full build, review, decode and index
python3 tool/cast/studio/models.py           # Film installed pieces and their WebPs
python3 tool/cast/studio/models.py avatars   # Old and new neutral turntables
tool/cast/build.sh motions                  # Bake, verify and film
tool/cast/build.sh motions enter cheerBig   # Same bake, film only these two
CAST_REVIEW=0 tool/cast/build.sh motions    # Bake and verify without movies
python3 tool/cast/studio/roster.py          # All 72 city comparisons
python3 tool/cast/studio/stagger.py         # Eight simultaneous reads, 60 ms offsets
python3 tool/cast/studio/models.py coldGauge
python3 tool/cast/studio/cold.py            # CastLevel live fill and small-size test
python3 tool/cast/studio/collection.py      # Compare quiet poses and test ticket fit
tool/cast/contacts.sh                      # Gauge clearances on the original player
tool/cast/studio/placement.sh              # Commit clocks, anchors, rewards and draft stands
python3 tool/cast/studio/tour.py           # Chaptered reel and 12 moments
python3 tool/cast/studio/parade.py         # 72 toys in one film
python3 tool/cast/studio/signature_reel.py # Shared and individual performances
python3 tool/cast/studio/weather_reel.py   # Weather hits for toy and mascot
python3 tool/cast/studio/rival_reel.py     # Synchronized duels
python3 tool/cast/studio/title_reel.py     # 90 frames from the paired brand take
python3 tool/cast/studio/boards.py         # Proof sheets and the cover
python3 tool/cast/studio/verify.py --complete
python3 tool/cast/studio/gallery.py         # Offline library
python3 tool/cast/studio/inventory.py       # Refresh the marked table in docs/cast.md
```

The normal destination is `assets/cast/`. For byte comparisons set `CAST_OUTPUT` to a fresh absolute directory with `CAST_REVIEW=0`. The `all` build bakes and audits from those fresh meshes. Set `CAST_MEDIA` to an independent media root for a full trial with films. It defaults to `~/orchestrate/fantasy-weather/media/cast`. The player is `studio/index.html` under that root. Each take has its own directory. Keep the shared cache free of concurrent bakes. A standalone motion build uses the checked-in meshes unless you set `CAST_INPUT`.

For a quick replay after a normal build, run `.cache/cast/studio-tools/audit assets/cast` and `python3 tool/cast/studio/review.py enter`. `CAST_REVIEW=0 tool/cast/studio/placement.sh` runs the native request and timing checks without building films. `verify.py --complete` decodes each H.264 stream, checks dimensions, duration, alpha plates and catalog data, and records hashes of the exact shipping files in `verified.json`. `gallery.py` checks those hashes before indexing the films. The art review uses the pre-studio cast in local commit `3dbbcb5` and the local fonts in `assets/fonts`.

### Optional capture comparisons

Run these after the full review, using existing local recordings. They never boot a simulator, contact a phone or modify the originals. Each step can be omitted if the corresponding capture set is unavailable.

```sh
media="$HOME/orchestrate/fantasy-weather/media"
python3 tool/cast/studio/simulator.py "$media/globe/cues"
python3 tool/cast/studio/lab.py "$media/feel/raw"
python3 tool/cast/studio/lab.py --rewards "$media/feel/raw"
python3 tool/cast/studio/platforms.py "$media/android"
python3 tool/cast/studio/flow.py            # With the saved flow/ source windows
python3 tool/cast/studio/verify.py --complete
python3 tool/cast/studio/gallery.py
```

- `flow/` pairs eight scenes from d2919ad and 04cbed5 with independent Metal renders. The normal replay uses `flow/sources.json` and the eight lossless `*-windows.png` strips in the proof archive. To import from the same originals, run `flow.py --cuts <folder>` with the original 02, 03, 04, 05, 06, 07 and 08 movies, `01-welcome-a.png` and the preserved `launch-samples.png`. Some recordings in the shared folder have since been replaced. The importer checks fingerprints before using the cut points. Recheck the actor windows, timestamps and privacy crop before adapting the shot list to new footage.
- `stage-fit/` needs no recording. The native `placement --stages` run tests all 72 city stems, three pick strengths, eight character selections and arrivals, the turn and the paired stamp. The first column keeps the d2919ad anchors. The second uses the 7cedf90 placement with identical cues. The native run sweeps 6,858 placements across nine viewports. `headroom.py` checks title margins and writes a separate illustrated comparison. The recorded flow and the stand study are independent.
- `simulator/` compares the Mac studio and globe lane’s iOS simulator renders at the same playheads. Lenses, shading and backgrounds differ.
- `lab/` and `lab-rewards/` align the original Flutter simulator pictures by their white start marker. The right panel plays a separate Metal take. The 12 original moments tag hits. The four rewards tag starts. The guide beside each film gives the scene and elapsed times and flags incomplete tails. A native take keeps playing during the lab’s hitstop.
- `platforms/` reads completed, verified freeze captures with the 402 × 874 pt card camera. It checks the raw iOS and Android events against the catalog, recomputes the mean absolute RGB error on the uncropped source region, and compares both with an independent Mac render. The two Android lab rig reports are checked against the full cue and model mapping. Coverage is recorded in the local index.

Open `studio/index.html` directly for offline review. To view it over private Wi-Fi, use `cd tool/cast/studio` from `app/` and run `HOST=0.0.0.0 PORT=4359 npm start` with a free port. The optional dependency-free viewer reads the generated proofs. Restart it after adding new files. It serves no Blender files, models, source tree or app endpoints. The fragment links `#enter`, `#cities/cityCheyenne/drop`, `#framing`, `#pickClock` and `#reward-fit` open individual studies. The lab cuts use `#lab` and `#lab-rewards` when present. Open `#flow` for the simulator recording pairs or `#stage-fit` for the old and new stands.

## Cue v1

The plain [catalog](../../../assets/cast/motion-catalog.json) maps a cue name to its rig, timing and optional pair. Only request a matching rig, or `city` on a city model. File names are `motion-<cue>.cue`. Each is an LZFSE stream of UTF-8 JSON. Decompress and validate once on the asset worker. See the [channel contract](../../../docs/globe-channel.md#cast-playback-and-feedback) for placement, interruption and feedback. CST1 stays unchanged.

- `version` is 1. The sheet includes `rig`, `name`, `loop`, `duration`, `still`, `impacts`, `seconds`, `hit` and `curves`.
- `duration`, `still` and each strictly ascending entry in `impacts` are integer ticks at **600 ticks per second**. `seconds` is duration in seconds. `hit` is first impact in seconds, or 0 if `impacts` is empty. An empty array is silent. Use the display clock and fractional ticks. A one-shot holds its last sample. A loop wraps without repeating the endpoint. A screen can follow a returning gesture with an idle. Hold the bench pose until `backIn`.
- Keys are flattened integer tuples, starting at tick zero. The tick is followed by three values for `joint.t` (shift) or `joint.s` (scale), four for `joint.q` (quaternion in xyzw order). Divide values by 10,000. Interpolate each component linearly, then normalize rotations. Signs are continuous. Hold the final value. Missing channels retain the input pose. Start the mascot at identity. Keep city details from the existing idle, with the authored base transform taking priority.
- Four-component channels `$.f`, `$.d`, `$.a` and `$.g` carry expression, material detail, accent and the tuple (shadow, shadow width, studio time, light). Use normal CastPose defaults for missing values. The zero scale vector hides an accessory. Reduce Motion samples `still` with zero light, no flash and no moving idle.
- A companion uses the same clock and world transform. Its cue names its own rig, duration and still tick match the actor, and its impact list stays empty. Deliver feedback only for primary impacts. The integration contract names the callback `castHit` with `slot`, `cue`, `index`, `tick`, `hit`, `seconds`, `reduced`. Queue it at the first rendered frame that crosses a tick. Reduce Motion reports the first contact with `reduced` true.

## Paired takes

The catalog lists `prop` and `propCue` on the primary. The real draft includes the optional snow puff. The original Play table mask supplies its own dust ring. The same cast space goes to both skins. Use the camera settings in `pieces` only for a standalone icon. Its pitch is in degrees. The offline viewer takes `TAKE` and `PROP_TAKE` as paths to the two cues. A companion’s film shows the isolated action beside the synchronized pair. Its sheet shows the pair. For `puffBurst` the transparent icon samples the burst at 0.286 s because the actual quiet pose is invisible.

The stamp has side pads at ±0.902 units. Its reach solver uses supporting vertices from the shipped finger mesh. The crown rests on its lining at 0.01 units. The audit checks both sockets and conservative collision volumes at each tick after curve reduction and compression. The neutral camera for the standalone stamp is in `studio/stampModel`. The performance uses `studio/stamp`.

`leanClose` and `spinFront` use the existing snow gauge with a decorative 73% reading. The first uses the top vertex of the deforming cap. The second moves the wrist in front of the enamel. The bank cancels the staff transform. `GaugeCheck.swift` measures the wrist, the full sleeve and collisions at 600 Hz. Keep using the variable live gauge for actual readings.

## City signatures

`Signature.swift` and `SignatureScores.swift` operate on the shipped model names. The seven roster tracks and the four city weather reactions inherit the procedural city details. Each exact-stem cue specifies its own. `ToyFloor` computes the lowest transformed vertex relative to the original contact plane for every 600 Hz sample. `SignatureCheck` replays the packed curves to test the splice, the support and the lobster’s claw separation. The bison uses a mandatory silent `snowPuff` take. The previous `drop` powder is still optional.

For this subset, run `python3 tool/cast/studio/review.py $(cd tool/cast/studio && python3 -c 'from signatures import SIGNATURES; print(*SIGNATURES)')` after baking. Then run `signature_reel.py`, `verify.py --complete` and `gallery.py` as above. The reel at `#signatures` starts both scores at the same moment, 2 s into each group. Only the right contact lights the timer. Each separate film includes a second comparison at half speed. The two samples from the wider pool follow Cheyenne in the table.

## Optional storage study

Run `tool/cast/studio/packing.sh` from `app/` after the local studio build, with the original onboarding PNGs and `.cache/cast/guide/` plates available. Use `CAST_SOURCE` to point at the local onboarding assets if needed. This script checks that the encoder still reproduces every shipped WebP before measuring changes. It also needs the existing `.cache/cast/studio-tools/takes.json`, Pillow, NumPy, cwebp and the usual Metal and movie tools. The script writes scratch trials under `.cache/cast/studio-tools/packing/` and review files under `studio/cut/`. Rebuild the local gallery with `python3 tool/cast/studio/verify.py --complete` and `python3 tool/cast/studio/gallery.py`.

`PackingTrial.swift` runs two reversible LZFSE tests wholly in memory. The lab prefixes are private to this tool. Keep them out of the loaders and the bundle. The recovered bytes and one trial with rounded floats use standard CST1. `packing_clips.py` fits a temporary copy of the authoring source and keeps the original tracks when the new fit is larger or a contact needs it. `packing_stills.py` measures RGB changes over navy after checking every alpha byte. `packing_reel.py` reads all three folders with the existing offline Metal pass, including both tracks of a paired take. `packing_notes.py` prices the options, checks the actual trial totals against the folder and writes the comparison. The [proposal](../../../docs/cast.md#two-megabyte-cut-proposal) records the measured baseline. Rerun the study after any change to that set before using its figures.

## Local store drafts

After the studio build, run `python3 tool/cast/studio/store_reel.py`, then `verify.py --complete` and `gallery.py`. For private iteration use `--review-only` and inspect `.cache/cast/studio-tools/store-drafts/`. The normal run copies the 12 posters, film, comparisons and indexes to `~/orchestrate/fantasy-weather/media/store/` and the local gallery’s `studio/store/`. Override `CAST_STORE` to change the first directory. With an isolated `CAST_MEDIA` it defaults to `store/` inside that tree. No images, movie or poster records go into the bundle.

`store_scenes.py` selects exact camera pivots on the Metal alpha plates and samples the two actor clocks together. `store_art.py` draws the sets and the Nunito display type. `store_reel.py` stages six moving shots and overlaps them by twelve frames per transition. The two poster sizes use the identical clock as the film. It checks the final stream for a single video track, then decodes the six selected frames at 540 × 1170 to compare with both original print renders. Keep the source hashes and the shot list in `review.json`. The contact sheet, comparison and 36-frame strip let a reviewer see the encoded result beside the key art. Use `--index-only` to remake review pages from the last local output.

## Title beat

Use `tool/cast/build.sh titleGauge` and bake the motions. Run `models.py titleGauge`, `review.py titleBeat titleSet`, then `title_reel.py` from the studio tools. The meter uses the existing icon model. The partner has the enamel wordmark. `title_type.py` uses the local fontTools 4.63.0 to read the bundled Nunito at weight 1000 (SIL Open Font License 1.1, `assets/fonts/Nunito-OFL.txt`). Blender triangulates those outlines in `title_piece.py`. No font files are copied.

`TitleCheck` tests the fixed bank, squash volume, hidden geometry before its entrance, the finished quiet pose and the gold strip between the words at 2.45°. The film uses the actual skins on a 60 fps clock with a camera push, a procedural night sky and snow for the pitch. The exact comparison and quiet plates in `titleBeat/` and `titleSet/` keep the camera fixed. The two tracks share an anchor. Only the meter sends a hit.

## Rivalry

`Rivals.swift` solves the grip from the supporting vertex of each actual mitten at the shared orientation. The umbrella changes hands when Drop leads. Each member of `rivalry.DUELS` names a primary, its opposite model and that model's track. To film only these, run `python3 tool/cast/studio/review.py $(cd tool/cast/studio && python3 -c 'from rivalry import ROLES; print(*ROLES)')`, then `python3 tool/cast/studio/rival_reel.py`. The comparison on the primary holds the opening pose of the pair at left. The right track shows its isolated actor beside the pair.

New rivalry curves use a forward fit at the existing tolerances. Preserve both grip edges (ticks 288 and 619) even for the silent partner. `Bake.swift` decodes all integer keys and compares the pose on every tick. `RivalCheck.swift` checks the seam and support of both sides. The 8 × 8 test in `rivalry/grips.png` intentionally runs in the authoring tool. Teal marks the default opponent for each row. With the rivalry override both actors can be any of the eight avatars, including mirrors. Use `duel<Beat><Left>` on the exact left avatar, then set both `prop` and `propCue` to the right avatar and its `rival<Beat><Right>` for the same beat. Only the primary sends `castHit`. Omit both fields for the default opponent. Other pair bindings stay exact.

## Weather rewards

Run `tool/cast/build.sh weather` before baking. Then use `models.py snowDump rainBurst heatShimmer coldSnap` and the eight primaries and eight partners in `catalogue.WEATHER_PAIRS` with `review.py`. Run `weather_reel.py` for the overview and the four contact sheets with all 72 toys. The overview holds each exact hit for 24 frames. The separate films preserve the original clocks.

The primary sets the timing in `WeatherActors.swift`. Its partner follows in `WeatherProps.swift`. The companion has no hits. `WeatherCheck.swift` checks the entrance and exit of every joint with vertices, a visible Reduce Motion pose, the vertical overlap of the leading snow and rain with each actor at impact and the projected eye clearance throughout heat. `placement.sh` exercises each partner through the primary with both inferred and explicit prop arguments. A registered standalone model also gets its independent calls. The log lists any companion-only tracks by name.

## Collectibles

The six rewards use at most three of the existing toy pigments. The profiles, inlays, ribbon cuts and wings are modelled in `awards.py`. The ticket’s blank panel takes app text after the flip. The camera in `motion-catalog.json` matches the square WebP, including the margins. Check `inviteTicket/code-guide.json` in the local media tree. The code overlay is only an example. The still frame is the final pose of each reveal.

## Portraits

Keep the eight avatar stems and the original idle and fallback. The three-quarter poses use real elbow weights. Mouth shapes and hands park inside the bust at bind, so the original player still draws a single neutral figure. The cue names combine an action and the title-case character, e.g. `pickedBear` on `bearAvatar`. The selection stretches to 115% at tick 108 and lands facing front at tick 192. The seat entrance rises from below the rim and waves at tick 120. Mask the lower part at the UI rim. Hold one of the five expressions on a lobby card until the game state changes. The short taunt and cheer return to neutral.

## Review

The bake reduces vector tracks independently and protects exact contact and still samples. It decodes the result and compares poses across the complete 600 Hz grid. The audit loads the shipping mesh, both ASTC chains and every cue, checks rig names, clocks, reduced poses, finiteness, root volume and key contacts, and samples the actual skin matrices at 120 Hz.

The review films show the previous action on the left and the new asset on the right. They use the same fixed camera and Metal pass. After the real-time front view, the second shot samples at 120 Hz for half-speed playback at 60 fps. Both use silent H.264. The eight-pose sheet uses exact stops, including the impact. The untrimmed key and hit PNGs preserve camera registration. Every new action frame must have depth coverage and clear all four image edges. Two Reduce Motion frames 7.3 seconds apart must match pixel for pixel. The first is saved as `reduced.png`. Avatar and cold gauge comparisons use the original packages from `3dbbcb5`. Trimmed transparent PNGs use point sizes at 1×, 2× and 3×. `review.json` gives the anchor, fit, sample times, geometry, added bytes and movie metadata. Offline results cannot establish phone performance.
