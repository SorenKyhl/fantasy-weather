# Android Vulkan globe

The Android target is `com.mcmackmedia.fantasysnowfall`. It runs the same Flutter game, controller, sample league and weather sources as iOS. The native view uses Android API 28 or later and Vulkan 1.1. See the [route decision](android-route.md), [channel](globe-channel.md), [cast placement](cast.md) and [city catalog](city-objects.md).

## Build the sample

Start at the repository root. [Tools and devices](../../labs/android/tools.md) lists the local installation paths. The environment below selects a private copy of the pinned Flutter SDK. The Android Gradle plugin runs on JDK 21 and targets Java and Kotlin 17. The NDK builds C++20 and compiles the shared shaders with Python 3, glslc and spirv-val. The local CMake dependency cache is optional. A new build without the cache fetches four public archives pinned by hash in [CMakeLists.txt](../android/app/src/main/cpp/CMakeLists.txt).

```sh
source labs/android/env.sh
(
  cd app
  flutter pub get --offline --enforce-lockfile
  flutter build apk --debug --no-pub
  flutter build apk --release --no-pub
  (cd android && ./gradlew --offline :app:lintDebug)
  make check FLUTTER="$GLOBE_TOOLS/flutter/bin/flutter"
)
python3 labs/android/sample.py --variant debug
python3 labs/android/sample.py --variant release
python3 labs/android/backends.py
```

The APKs are in `app/build/app/outputs/flutter-apk/`. The local release build uses the debug signing identity for testing. The package check reads the final manifest, native ELF alignment and APK alignment, plugin list, notices and asset bytes. The sample requires no account, project or Google Services file.

### Backend selection

The [Gradle configuration](../android/app/build.gradle.kts) decodes the two backend switches that Dart reads. It emits only a boolean. The manifest removes [FirebaseInitProvider](https://firebase.google.com/docs/reference/android/com/google/firebase/provider/FirebaseInitProvider) so initialization remains with the shared Dart backend. In sample mode the activity registers the image picker and Android lifecycle support explicitly. Registering the generated plugin list would also touch Firestore.

| Dart build settings | Android behavior |
| --- | --- |
| Neither backend, empty values or an unknown backend | Bundled sample. Skip Firebase plugins and Google Services resources even if a developer has a registration locally. |
| Nonempty `BACKEND_EMULATOR` | Register plugins. The emulator backend wins over dev. Dart supplies its configuration. |
| `BACKEND=dev` | Register plugins. Supply the Android app's private `app/android/app/google-services.json`, or the matching Android `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_SENDER_ID` and `FIREBASE_PROJECT_ID` build settings. |

The offline tests use fabricated values in a separate directory and never launch a backend. Each of eight builds checks the plugin switch, Google Services selection and merged manifest. All eight must keep the card provider and omit the Firebase startup provider. The lint exception for a missing class applies only to the manifest rule that removes that provider. The APK checks repeat the test on the packaged debug and release manifests.

For live authentication Michael will need the Android registration for this exact package and the SHA-1 fingerprint of each signing certificate in the existing project. For Google sign-in, configure the provider and the matching web client ID. Keep registration files, keys and user data out of git. See [Android Google sign-in setup](https://firebase.google.com/docs/auth/android/google-signin), the [Google Services plugin](https://developers.google.com/android/guides/google-services-plugin) and [Flutter Android integration](https://pub.dev/packages/google_sign_in_android).

### Tracker device context

The engine-wide `MethodChannel('fantasy_weather/device')` is available before a globe is created. Call `info` with null arguments. Android returns exactly five strings.

| Key | Source |
| --- | --- |
| `platform` | `android` |
| `os_version` | Android release string from `Build.VERSION.RELEASE` |
| `device_model` | Public product model from `Build.MODEL` |
| `app_version` | Installed version name and numeric build joined by `+` |
| `app_build` | Version code as a decimal string |

The channel reads no identifier and needs no permission. It makes no network call. The release rehearsal reads the map before app startup and again with the globe attached. It compares both reads to the system properties and the APK manifest. Extra keys fail the test.

After each route the isolated app exercises the shared Flutter reader, tracker and problem reporter. The first event must say Android even before the channel replies. An in-memory HTTP client checks the subsequent sign-in, page and problem events and the problem report. Each must retain the platform and the combined version with exactly one build suffix. The sign-in and report must also include the OS, model and build. The device check exports four pass flags in `contextChecks` and the five public strings through local adb. No requests reach a server.

## How a frame reaches the screen

1. Flutter builds the platform view `earth` with the original draft. [EarthView](../android/app/src/main/kotlin/com/mcmackmedia/fantasysnowfall/EarthView.kt) registers `earth/<viewId>`. Every controller request uses the same name and payload on both platforms. The view's render looper orders calls, touch samples, Choreographer ticks and GPU submissions. Image decoding runs on workers. [Scene](../android/app/src/main/cpp/scene.cpp) owns the public state, replies and events.
2. Convert touch positions and spans to logical points. Use the same 0.87× and 100× nominal lens limits, 85° pole limit, asymptotes, spring equations, interruption rules and fly-to paths. Temporary sheet offsets affect projection. A two-finger duel exit returns to the saved view. A moving sheet defers local weather work. Weekly fixtures, selection, rings, roof anchors and pair completion all run through the real controller contract.
3. [The shader adapter](../android/shaders/compile.py) reads the production Earth, CityBars, CityWeather and Cast Metal libraries. It lowers stage I/O, packed vertex reads, texture/sampler bindings and matrix conventions. Build-time specializations remove unused attachments and resources. The generated HLSL, SPIR-V and C++ module table stay in the native build directory. The cloud kernel packs adjacent density samples into a transfer buffer and uploads the same 128 × 96 × 48 R8 volume as Metal.
4. [Renderer](../android/app/src/main/cpp/renderer.cpp) loads the original Flutter bundle. It validates LZFSE/KTX payloads and mip chains, uses native ASTC when available and decodes the same blocks to RGBA otherwise. Wind uses a two-component half-float grid if the GPU lacks signed-normalized filtering. Six local detail tiles and the tagged page atlas extend the same projection. The cache-only study uses a fixed San Francisco set. Controller map and station updates exercise the ordinary decoding, expiry and local precipitation paths.
5. Draw Earth, flow, shadows, city columns, weather and skinned actors in linear HDR. A foreground placement restarts depth after city geometry. Its silhouette masks just the covered annotation pixels, including the four source texels when resolving a smaller viewport. A placement with `allowCityOverlap: true` shares the scene depth. Bloom and tone mapping precede sharp markers and duel text. Present the sRGB image through an Android surface swapchain. Two fenced CPU slots retain in-flight resources, with a presentation semaphore per swap image.
6. Pause stops scheduling, cancels outstanding measurements and releases the activity refresh hint. Surface replacement rebuilds the presentation objects. Memory pressure evicts resident cast assets and allows the bundled WebP recovery path. The rate governor reads the host display, low-power mode and thermal status. The [window hint](https://developer.android.com/reference/android/view/WindowManager.LayoutParams#preferredRefreshRate) and [surface hint](https://developer.android.com/media/optimize/performance/frame-rate) are requests. Only a physical device can establish the displayed frame rate.

Disposal closes the worker queue to new uploads and releases Vulkan resources on the render thread. If a display tick is already in flight, the thread consumes it without drawing before quitting. A sleeping display has a 500 ms timeout. Each Android capture waits for the render thread to leave the process and checks the final log for late callbacks.

The Android chooser uses `fantasy_weather/share` and `shareResult`. PNGs are served with temporary read access from an in-memory provider and expire after five minutes. The tests cancel the chooser without sending anything. Haptic intent maps to Android's view feedback API, which respects system settings. The week chooser uses the existing Flutter child on Android. Screens owns the menu.

## Reproduce the evidence

Use the dedicated Snowfall emulator and the lane's assigned iOS simulator only. See [tools](../../labs/android/tools.md) for startup and the local touch companion. Start with both study apps stopped. The isolated copies contain the same game and shaders plus a lab-only Dart entry point. The Android test copy also includes two-pointer instrumentation. Build and install from the root.

```sh
source labs/android/env.sh
sim=4676E042-A117-4B03-8ABF-8E9F44D53D1E
avd=emulator-5562
bash labs/android/build-study.sh ios
bash labs/android/build-study.sh android
xcrun simctl install "$sim" "$GLOBE_TOOLS/study-ios/build/ios/iphonesimulator/Runner.app"
adb -s "$avd" install -r "$GLOBE_TOOLS/study-android/build/app/outputs/flutter-apk/app-debug.apk"
bash labs/android/host.sh
python3 labs/android/atlas.py --sim "$sim" --android "$avd"
bash labs/android/tests.sh "$avd"
python3 labs/android/camera.py --sim "$sim" --android "$avd"
python3 labs/android/rig.py --sim "$sim" --android "$avd"
python3 -m unittest discover -s labs/android -p 'test_*.py'
python3 labs/android/audit.py --inventory
python3 labs/android/parity.py --sim "$sim" --android "$avd" --resume
python3 labs/android/launches.py --sim "$sim" --android "$avd"
python3 labs/android/parity.py --read
python3 labs/android/audit.py
```

The atlas command seeds existing local bytes on both devices. On a first run only, add `--fetch` to retrieve missing public EOX and NASA tiles for the fixed test pose. The paired study makes no per-frame tile downloads. Use `--only earth --only clouds` or a fixture ID for a focused run. Rebuild and reinstall the study apps after native, asset or driver changes. The proof separates changes confined to the Flutter game from the standalone globe fixtures.

Each case saves its commands, raw PNGs, responses and validation logs in `$GLOBE_MEDIA/<group>/<case>/`. The script converts embedded profiles to sRGB before measuring full-frame, lit-pixel and selected subject errors. `android-pair.png` shows Metal on the left and Vulkan on the right. `android-error.png` magnifies absolute RGB error four times. Each complete group has an `android-sheet.png`. The audit writes `contract.md`, `pairs.csv` and `summary.json` after checking the source digests, raw evidence, command acknowledgements, errors, events and inventory.

Use [the limits](../../labs/android/checks.py) when evaluating a pair. Native choosers, OS insets and independent motion sampling have descriptive image errors. Those cases check behavior separately. The additional matched game views use a 402 × 874 point canvas, 3× density, 62 and 34 point insets and identical tab clearance. The normal launch and menu tests retain OS insets. The cold-start test requires 16 visible roofs and a 320 point sheet on every launch.

The renderer's network toggle controls the tile stream. Flutter refreshes weather independently. For paired game captures the lab gives each process an empty temporary weather cache with recent check times. Both devices start from the packaged observations, and every snapshot records the five observation times. A saved map, new station report or clock mismatch fails the run. The ordinary APK still updates live. The map and station cases exercise uploads, replacement and expiry directly.

The clip and interaction sheets freeze each moving subject at an explicit point in the animation. The two simultaneous grids use Reduce Motion and send all 13 play and 10 interact commands through the channel. This keeps the grids comparable when the two operating systems deliver a batch at different times. The separate play, grip and fill examples use live animation clocks. For each city overlap pair the audit also compares which pixels change under the placement option. It requires more than 100 changed pixels inside the subject rectangle on each platform and at least 95% intersection over union.

The camera script supplies both implementations the same 23 seconds of input at 60 and 120 simulated ticks per second. Inspect `camera/{60,120}/swift.csv`, `android.csv`, `android-errors.json` and `android-curves.png`. The rig check compares every sampled joint, material control and prop against Swift, with a maximum absolute error of 0.00015. These tests and the emulator verify images and logic. Frame rate requires a real Android phone.

## Physical phone checklist

Use an unlocked, already authorized arm64 Android phone supplied by Michael. Leave prompts for him. Record the model, Android version, GPU, resolution, refresh mode, battery saver state, battery temperature and thermal status. Use the local sample with no account. Test at the owner's normal display settings first. If the phone supports a separate high-refresh mode, have Michael select it for the second pass. Keep screen brightness and charging conditions stable and record them. Allow the phone to cool to its initial thermal state before the second pass.

The separate non-debuggable release app has the suffix `.measurement` and uses the same native library. It calls the actual game shell's scripted routes. It cannot replace the regular app. The following commands assume `SERIAL` identifies the supplied device.

```sh
source labs/android/env.sh
for route in idle drag fly duel rows tabs lists win
do
  bash labs/android/build-phone.sh "$route" || break
  python3 labs/android/phone.py --phone "$SERIAL" --route "$route" --repetitions 3 || break
done
```

Each run waits six seconds for the sample, verifies the controller, allows two seconds to identify the Flutter surface, then requests the shared 1.5 second warmup and 16 second native measurement. Collect Flutter timings, Vulkan submission and available GPU intervals, and the actual presentation timestamps for this app's composed Flutter layer. The [SurfaceFlinger frame tracker](https://android.googlesource.com/platform/frameworks/native/+/refs/heads/main/services/surfaceflinger/FrameTracker.cpp) records desired, actual and ready times. Ignore unused and pending values, deduplicate overlapping history and reject incomplete coverage. The native probe's submit count cannot establish presentation rate. An absent display timestamp is unavailable data.

The collector validates what the app did during each route before accepting a measurement. Check the `observed` section of `frames.json` if an action missed. The events contain counts and states only. The collector also records the render device, surface sizes, texture support and display settings in `device.json`.

| Route | Required observations |
| --- | --- |
| idle | Week remains selected with no city, pair or city sheet movement |
| drag | One city and at least four city sheet movements including the opening |
| fly | Three distinct cities and at least six sheet movements |
| rows | Short, tall, short, tall, full |
| duel | Pair settled, then cleared |
| tabs | Week, cities, league, week |
| lists | The tab sequence above plus scroll activity in both lists |
| win | Two separate visits to the result |

- Keep `device.json`, `frames.json`, `surface.csv` and `summary.json` for each repetition under `$GLOBE_MEDIA/phone/<route>/`. Report presented frames per second, p50, p95, p99 and worst presentation gaps by route and repeat. Keep the Flutter build/raster distributions and native GPU times separate. Inspect the route with the largest gap before attributing it to the renderer. Report idle separately, since the globe intentionally slows at rest.
- For a sustained run use `--route duel --repetitions 10` with the duel build, then repeat drag and fly while warm. Compare early and late runs against thermal status and power saving. Confirm that high-refresh motion requests reach the physical screen, including when the platform view has a virtual display. Verify the window hint clears after the gesture, on background and on disposal.
- Check actual touch and haptic feel on the ordinary app. Pan and pinch through both elastic limits, reverse a fly-to, pick an edge roof, tilt a duel and pinch back, drag the sheet over local weather, and move between tabs. Check three-button and gesture navigation clearance, interrupted surface recreation, low-memory recovery, Reduce Motion and cancellation of both share sheets. Confirm both enabled and disabled haptic behavior with the owner. Do not send a share or change permissions.

For a collector rehearsal, use `--emulator emulator-5562` in place of `--phone "$SERIAL"`. Output goes under `rehearsal/`. The script checks the device class and omits presentation-rate results on emulators. No real-device claim follows from that run.
