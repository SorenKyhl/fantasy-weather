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

For a visual rehearsal set GLOBE_RECOVERY_STUDY to frame or clock in the
launch environment. The app logs aggregate roster sizes and injects the
condition once, four seconds after attachment. Add GLOBE_CAST_DEMO=on,
GLOBE_CAST_CLIP=landing and GLOBE_CAST_AT=0.5,0.47,152 for foreground
coverage. Omit those launch variables on the final normal run.

On the iPhone 18 Pro simulator, iOS 27.2, the 142-test run recovered in
931 ms after injection and 788 ms after a missing clock was detected.
The standalone game restored the four saved observations on both routes.
It took 747 ms with the foreground mascot and 744 ms after clock detection.
These times start at detection. A two-second watchdog plus up to one
500 ms timer interval precedes that second measurement. A UIKit swipe
then rotated the world and a bar tap opened Sioux Falls. These are
simulator recovery timings, not iPhone frame times.
