# Waves example

An iOS and web example for the local [distortion_waves](../README.md) package. No account, network data or game checkout is needed at runtime. The scorecard and names are sample artwork.

From this directory, with `SIMULATOR_ID` set to an existing simulator’s UDID, run the following.

```sh
FLUTTER="$HOME/fvm/versions/3.50.4/bin/flutter"
"$FLUTTER" pub get
"$FLUTTER" run -d "$SIMULATOR_ID"
```

- Tap Show result near either end of the button to try the tilt. The sharp button can turn the effect around before it finishes. For Ring and Snow use the badge. For Side and Rain use the left control.
- Tap a preset for a paused preview. Play starts a fresh run. Drag the track to seek, Play to continue, or use the return arrow. The circular arrow resets the selected preset and returns to the first view.
- Tune switches the lower panel on phones. Use the group name to jump or the chevrons to step through Stage, Colour, Timing, Touch, Lens, Edges, Sparks and Rendering. Wide layouts show presets and controls together. Changing direction loads its reference settings.
- Edit six hex digits per colour. Select a named palette, a single hue, or change individual stops and fringes. Additional controls appear when enabling a custom source, fixed aim, pressure override, manual scale or manual resolution.
- Rendering includes Reduce Motion, capture, refresh policy, prewarm and resolution. The pressure estimate is opt-in. To demonstrate it on a simulator use the fixed override. Scrubbing and replay work without pressure.

| Preset | Behaviour |
| --- | --- |
| Original | Default vertical spectrum, 3.62 s |
| Ring | Green centre launch, 4.18 s |
| Side | Horizontal sweep, 3.62 s |
| Snow | Teal and pale blue, quieter ring |
| Rain | Blue ordered pixels from the left |
| Temp | Gold and coral with three contours |

## Checks

```sh
"$FLUTTER" analyze
"$FLUTTER" test
"$FLUTTER" run --debug -d "$SIMULATOR_ID" -t lib/comparison.dart
"$FLUTTER" run --debug -d "$SIMULATOR_ID" -t lib/benchmark.dart --dart-define=WAVES_BENCH_REPEATS=2
```

Stop each run before starting another. The comparison target exposes Input A, Input B, nine timeline stops and Play for the fixed-size artwork. The benchmark runs unassisted. Look for `WAVES_BENCH` JSON lines followed by `WAVES_BENCH_DONE`. Append `--dart-define=WAVES_BENCH_STUDY_ONLY=true` to isolate the short Monday overlay. Add `--dart-define=WAVES_BENCH_PREPARE_FIRST=true` to prepare even the very first launch. See [methods and results](../docs/measurements.md).

The six goldens use geometry instead of fonts and hold the shader at fixed wall-clock times. Regenerate deliberately with `flutter test --update-goldens test/presets_test.dart` and inspect every changed PNG.

## iOS bundle checks

On a Mac with the selected simulator already booted, run these commands from this directory. They check the compiled shader in the app bundle and the iPhone high-refresh setting. They do not measure the display.

```sh
"$FLUTTER" build ios --simulator --debug -t lib/main.dart
xcodebuild test -workspace ios/Runner.xcworkspace -scheme Runner \
  -configuration Debug -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -parallel-testing-enabled NO -only-testing:RunnerTests \
  -derivedDataPath "$PWD/build/native-checks" CODE_SIGNING_ALLOWED=NO
```
