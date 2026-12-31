# Cast studio

Use the installed Mac toolchain from [the cast pipeline](../../../docs/cast-pipeline.md). Work in `app/`. The authoring code evaluates the app's rig without linking any authoring tools into the game.

```sh
CAST_REVIEW=0 tool/cast/build.sh avatars    # Eight articulated portrait rigs
tool/cast/build.sh props                    # Stamp, crown and optional powder
python3 tool/cast/studio/models.py           # Film installed pieces and their WebPs
python3 tool/cast/studio/models.py avatars   # Old and new neutral turntables
tool/cast/build.sh motions                  # Bake, verify and film
tool/cast/build.sh motions enter cheerBig   # Same bake, film only these two
CAST_REVIEW=0 tool/cast/build.sh motions    # Bake and verify without movies
python3 tool/cast/studio/roster.py          # All 72 city comparisons
python3 tool/cast/studio/stagger.py         # Eight simultaneous reads, 60 ms offsets
python3 tool/cast/studio/models.py coldGauge
python3 tool/cast/studio/cold.py            # CastLevel live fill and small-size test
python3 tool/cast/studio/inventory.py       # Refresh the marked table in docs/cast.md
```

The normal destination is `assets/cast/`. For byte comparisons set `CAST_OUTPUT` to another directory with `CAST_REVIEW=0`. Input rigs still come from the checked-in packages. To rerun just the offline Metal audit and film after a build, run `.cache/cast/studio/audit` and `python3 tool/cast/studio/review.py enter`. The tools use the same local media root as the other cast builds, with a `studio/<cue>/` subdirectory.

## Cue v1

The plain [catalog](../../../assets/cast/motion-catalog.json) maps a cue name to its rig, timing and optional pair. Only request a matching rig, or `city` on a city model. File names are `motion-<cue>.cue`. Each is an LZFSE stream of UTF-8 JSON. Decompress and validate once on the asset worker. See [Take.swift](Take.swift) for the reader used by the Mac studio. CST1 stays unchanged.

- `version` is 1. The sheet includes `rig`, `name`, `loop`, `duration`, `still`, `impacts`, `seconds`, `hit` and `curves`.
- `duration`, `still` and each strictly ascending entry in `impacts` are integer ticks at **600 ticks per second**. `seconds` is duration in seconds. `hit` is first impact in seconds, or 0 if `impacts` is empty. An empty array is silent. Use the display clock and fractional ticks. A one-shot holds its last sample. A loop wraps without repeating the endpoint. A screen can follow a returning gesture with an idle. Hold the bench pose until `backIn`.
- Keys are flattened integer tuples, starting at tick zero. The tick is followed by three values for `joint.t` (shift) or `joint.s` (scale), four for `joint.q` (quaternion in xyzw order). Divide values by 10,000. Interpolate each component linearly, then normalize rotations. Signs are continuous. Hold the final value. Missing channels retain the input pose. Start the mascot at identity. Keep city details from the existing idle, with the authored base transform taking priority.
- Four-component channels `$.f`, `$.d`, `$.a` and `$.g` carry expression, material detail, accent and the tuple (shadow, shadow width, studio time, light). Use normal CastPose defaults for missing values. The zero scale vector hides an accessory. Reduce Motion samples `still` with zero light, no flash and no moving idle.
- A companion uses the same clock and world transform. Its cue names its own rig, duration and still tick match the actor, and its impact list stays empty. Deliver feedback only for primary impacts. The integration contract names the callback `castHit` with `slot`, `cue`, `index`, `tick`, `hit`, `seconds`, `reduced`. Queue it at the first rendered frame that crosses a tick. Reduce Motion reports the first contact with `reduced` true.

## Paired takes

The catalog lists `prop` and `propCue` on the primary. The draft omits the optional powder pair because the interface owns the dust ring. The same cast space goes to both skins. Use the camera settings in `pieces` only for a standalone icon. Its pitch is in degrees. The offline viewer takes `TAKE` and `PROP_TAKE` as paths to the two cues. A companion’s film shows the isolated action beside the synchronized pair. Its sheet shows the pair. For `puffBurst` the transparent icon samples the burst at 0.286 s because the actual quiet pose is invisible.

The stamp has side pads at ±0.902 units. Its reach solver uses supporting vertices from the shipped finger mesh. The crown rests on its lining at 0.01 units. The audit checks both sockets and conservative collision volumes at each tick after curve reduction and compression. The neutral camera for the standalone stamp is in `studio/stampModel`. The performance uses `studio/stamp`.

## Portraits

Keep the eight avatar stems and the original idle and fallback. The three-quarter poses use real elbow weights. Mouth shapes and hands park inside the bust at bind, so the original player still draws a single neutral figure. The cue names combine an action and the title-case character, e.g. `pickedBear` on `bearAvatar`. The selection stretches to 115% at tick 108 and lands facing front at tick 192. The seat entrance rises from below the rim and waves at tick 120. Mask the lower part at the UI rim. Hold one of the five expressions on a lobby card until the game state changes. The short taunt and cheer return to neutral.

## Review

The bake reduces vector tracks independently and protects exact contact and still samples. It decodes the result and compares poses across the complete 600 Hz grid. The audit loads the shipping mesh, both ASTC chains and every cue, checks rig names, clocks, reduced poses, finiteness, root volume and key contacts, and samples the actual skin matrices at 120 Hz.

The review films show the previous action on the left and the new asset on the right. They use the same fixed camera and Metal pass. After the real-time front view, the second shot samples at 120 Hz for half-speed playback at 60 fps. Both use silent H.264. The eight-pose sheet uses exact stops, including the impact. The untrimmed key and hit PNGs preserve camera registration. Every new action frame must have depth coverage and clear all four image edges. Two Reduce Motion frames 7.3 seconds apart must match pixel for pixel. The first is saved as `reduced.png`. Avatar and cold gauge comparisons use the original packages from `3dbbcb5`. Trimmed transparent PNGs use point sizes at 1× and 3×. `review.json` gives the anchor, fit, sample times, geometry, added bytes and movie metadata. Offline results cannot establish phone performance.
