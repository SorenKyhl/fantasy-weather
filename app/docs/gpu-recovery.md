# A frozen Earth on iPhone

## Incident evidence, 30 December 2026

On build bf3ee52 the game controls still responded. The iPhone's uncovered
Metal view showed part of a lit Earth at the bottom, large black rectangular
regions and stray green pixels. In the exposed central strip, no pixel
changed when the camera and the day/night control moved. Changing tabs did
not replace the platform view. Two Runner GPU reports at 20:23:59 and
20:24:00 Eastern record firmware-detected lockups (type 284, signature 578,
restart reason 4). They identify two command buffers but give no encoder,
shader, backtrace or useful registers. Runner hosts both Flutter and Earth.

The confirmed failure is a GPU lockup followed by a stranded drawable.
The specific first GPU instruction, framework and triggering UI action
remain unknown. One report records active compute work and the other
records active 3D work. A radar freshness check was written in the same
minute. Its timestamp precedes the network request and cannot prove a
texture upload. No conclusion about a particular driver bug follows.

The following observations narrow the cause.

* A captured restart of the **same binary** on the same device brought back
  the full lit night side, with the original score and markers. No cache
  eviction, data edit, reinstall, day override or account change was needed.
* A launch with the foreground mascot playing landing, followed by a fresh
  launch without it, worked. Metal API and shader validation did not report
  illegal accesses in the same scene. This did not repeat a real draft.
* The actual channel sequence with no rows followed by 16 pinned, all-null
  readings and liveWeather false also works in the native simulator test.
  It renders zero columns, keeps 16 roster entries and remains responsive
  through suspension and return. The native clock continues in UTC.
* A different league or the built-in sample uses the same GPU path. Neither
  is immune. Only the original device session exhibited the hardware fault.
  There was no separate real-league test on a second user's account.

Raw account screenshots stay outside git. The project review folder
media/globe/black contains the original captures 01–03, the same-binary
restart 04, landing and reopen 05–06, filtered device.log, redacted
gpuEvent reports and simulator checks 07–11. A signal 9 at the end of a
captured console session reflects the next deliberate restart.

## What changed

Previously a failed command returned after printing its error. No path
replaced the failed queue, interrupted display clock or output pool.
A silent loss of drawable callbacks bypassed even that print. The old
renderer also submitted full 4096 × 2048 cloud computations on an
independent queue while starting the game. Two observations can arrive
in the same launch interval as a roster change.

1. Weather and frames now use one ordered queue. Each optical map dispatch
   covers at most 256 rows, one eighth of the former job. Only workers wait
   for uploads. A single completed mip chain replaces the old map atomically.
   This bounds a specific startup workload. The evidence does not establish
   that the previous dispatch caused the firmware lockup.
2. RenderHealth checks completion status and requests per-encoder fault
   information. A separate timer checks for two seconds without a successful
   frame while the scene is active and visible. Intentional cooling and
   suspension do not count. A silent upload has its own five-second timeout.
3. The display loop retires the old clock. A worker reacquires the device
   and creates fresh queue, programs, textures, depth, tile state and draw
   resources. UIKit resets the drawable pool. The replacement clock draws
   a full first frame. Camera, selection, week, duel and animation clocks
   belong to the scene and survive. Compressed observations replay after
   the first successful frame. Late callbacks cannot write old textures
   into the replacement. Up to two rebuilds may start in 30 seconds.
4. The tracker gets [a fault and outcome](globe-channel.md#gpu-faults).
   Rehearsals carry simulated=true. No arbitrary driver strings reach it.

## Repeatable checks

Run the RunnerTests suite on an iOS simulator. RenderHealthTests checks
missing callbacks, sleep, repeated layout, stale completions, retry limits
and the signed cross-platform code. It compares both 8 MP optical maps,
including all 13 mip levels, against one full dispatch. It sends the
roster sequence three times, loads the landing mesh and radar, suspends
and resumes, then simulates a failed frame and independently loses the
clock. Both replacements must render. No invalid GPU command is issued.

For a visual rehearsal set `GLOBE_RECOVERY_STUDY` to `frame` or `clock` in the
launch environment. The app logs aggregate roster sizes and injects the
condition once, at least four seconds after the first attached draw. Add
`GLOBE_CAST_DEMO=on`, `GLOBE_CAST_CLIP=landing` and `GLOBE_CAST_AT=0.5,0.47,152`
for foreground coverage. Omit the study variables on the final normal run.

For simulator weather pairs, also set `GLOBE_RECOVERY_MAPS=5` (the parity
fixture uses `env.RECOVERY_MAPS=5`). The first draw that meets **both** the
time and map minimums triggers the rehearsal. Each successful upload counts
once per distinct layer (clouds, goes, radar, lightning and wind). Failed
and pending uploads do not count. If a layer never arrives the test harness
times out without injecting an early fault. Check for `observations 5` before
the reset and all five `Updated` names after `Earth recovered`.

Leave the minimum unset for game or duel fixtures without those maps. The
default is zero, including for malformed or negative input. This simulator
setting cannot arm a study by itself and has no effect on a physical device.

On the iPhone 18 Pro simulator, iOS 27.2, the 142-test run recovered in
931 ms after injection and 788 ms after a missing clock was detected.
The standalone game restored the four saved observations on both routes.
It took 747 ms with the foreground mascot and 744 ms after clock detection.
These times start at detection. A two-second watchdog plus up to one
500 ms timer interval precedes that second measurement. A UIKit swipe
then rotated the world and a bar tap opened Sioux Falls. These are
simulator recovery timings, not iPhone frame times.

## iPhone 15 Pro recovery checks

The first clock rehearsal on `d5a1ab3` exposed a second issue. The test
invalidated the live Metal clock and the recovery path invalidated the
same object a second time. The symbolicated crash at 20:59:23 Eastern
was in QuartzCore during the second invalidate. This happened in the
rehearsal, long after the two original firmware reports. It was not a
third GPU lockup.

In [DisplayLoop.swift](../ios/Runner/DisplayLoop.swift) the clock slot now
clears ownership before invalidating. Queued callbacks must match the
installed clock. The rehearsal pauses the source while the independent
timer keeps running. A new test retires the old clock twice, checks exactly
one invalidation, then installs and retires a fresh clock. The 143 native
tests and 324 Flutter tests passed.

Both checks below ran on the development-signed release `02720a8` with
the real week open. In each, Flutter first sent zero rows and then 16
pinned metrics, all readings absent, with live weather at the bars off.
The app rendered markers and zero columns. The phone reported nominal
thermal state, 100% battery and Low Power Mode off.

| Injected condition | Foreground | From detection to first successful GPU completion | Restored maps |
| --- | --- | ---: | ---: |
| Failed frame, code 2 | Landing, 220 pt | 284 ms | 4 of 4 |
| Display clock stopped | This week | 270 ms | 4 of 4 |

The second measurement excludes the 2–2.5 s detection window. Neither
test submitted a malformed GPU command. Neither produced a
new crash or GPU report. The visible result, roster and scores survived.
The private capture pairs and filtered logs are in
`media/globe/black/startup/04–09` and `media/globe/black/fix-*-device.log`.

### Trigger investigation on the corrected release

Two sets of six pairs alternated **12 launches with landing** and **12
ordinary reopens**. These were process starts on the real signed-in week.
The actor was placed with the same native landing animation and foreground
pass used in the celebration. There was no new draft, pick or account
change. The diagnostic value `GLOBE_RECOVERY_STUDY=observe` only logged
scene state. It injected no failures.

All 24 runs showed the expected sequence from empty to 16 all-null rows.
Every scene reported zero visible columns and four observations. Five
started at nominal temperature and 19 at fair. The main display region
had visible lit terrain on every reopen. As a cross-check for this
specific night view, the original corrupted screenshot had zero warm
samples in the map crop. The same-binary restart had 507. The 24 later
captures had at least 458 each. The check uses a 150 × 105 reduction of
the region from 20.7% to 52.1% of screen height, counting pixels with
red above 134, green above 70 and red exceeding blue by more than 30.
This is an offline check for these pictures alone. No such readback runs
in the game.

The real My cities, League and This week tabs were opened through Xcode
Device Hub. This week still showed a detailed Earth at 21:21 Eastern,
after radar, regional cloud and global cloud updates during the same
session. The app's own pointer route separately exercised the rows sheet.
It ran three times, once on an ordinary open, once with the actor in
front and again after a restart. Each run sent five sheet movements.
In order, the native probes recorded 836, 1,919 and 833 presentations.
The ordinary runs permit 30 Hz while the projection rests. The actor
keeps the display active.

The 24 starts and three sheet runs produced **no new GPU report, crash
or renderer reset**. The first triggering pass is still unknown. The
original reports do not distinguish a Flutter command from an Earth
command. If another failure occurs, compare the device report to
`client.globe.gpu_reset` and its recovery outcome. The installed build
delivered the event to Flutter. The game tracker subscription arrived in
a later commit and was not tested on this phone build.

See `media/globe/black/stress/contact.jpg`, `summary.txt`, `direct-tabs.png`,
`post-tabs.png`, `rows*.png` and `pull1.json` through `pull3.json`. The
associated startup observations and console logs are in `startup-a/` and
`startup-b/` alongside that directory.
