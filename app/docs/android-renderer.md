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

For an arm64-only rehearsal, add `--target-platform=android-arm64`. The target filters JNI and Vulkan libraries to the same architectures as Flutter. A normal universal release contains armeabi-v7a, arm64-v8a and x86_64. Flutter handles split APKs.

For the game feel lab add `--dart-define=LOOKDEV=true` to the release command. On the dedicated API 36 emulator, open League → Settings → Look development controls → Game feel lab and tap Welcome with lab sound on. Run `python3 labs/android/sample.py --variant release --android emulator-5564 --feel`. The check ties a decoded player to the app PID and checks the APK's sound and art bytes, plugin list and manifest. Check audible volume, the silent switch, mixing with other apps, touch synchronization and frame rate separately on a phone.

### Audio routing and dependency patch

**Build-time dependency change.** [Android Gradle](../android/build.gradle.kts) patches the compiled output of `audioplayers_android 5.3.0` for this app in every build variant. The Flutter dependency is `audioplayers 6.8.1`. The pub cache, Flutter SDK, Dart API and iOS build are unchanged.

Registration stores a Kotlin default context and registers channels. The unpatched plugin writes `AudioManager.setMode(0)` and `setSpeakerphoneOn(false)` when the lab first calls `setAudioContext`. The global handler writes the **previous** defaults before reading the incoming values. Setting normal and false cannot suppress the calls. Skipping the context entirely leaves the plugin's default `AUDIOFOCUS_GAIN` on play. Keep the lab context at `USAGE_GAME`, `CONTENT_TYPE_SONIFICATION` and `AUDIOFOCUS_NONE`.

The Android Gradle plugin gives `patchGameAudio<Variant>` the library's own classes. It requires exactly one `AudioManager.setMode(I)V` and one `AudioManager.setSpeakerphoneOn(Z)V` in each of `AudioplayersPlugin.globalMethodHandler` and `WrappedPlayer.updateAudioContext`. Each call returns void. Replacing its invocation with JVM `POP2` discards the receiver and single-slot argument without touching the rest of the stack. Calls that set individual player attributes, load or play effects, and handle focus policy remain intact.

**Upgrades require review.** Gradle reads the resolved plugin's own `pubspec.yaml` because its Gradle version is a placeholder. A version mismatch, missing target class, renamed or overloaded method, or missing or duplicate setter stops the build. For an upgrade, inspect both paths again. Remove the patch if upstream no longer makes either system write. Verify the final APKs again, including the optimized release.

Build debug and release as above. Use an idle, dedicated API 36 AOSP emulator. The optional LOOKDEV APK below uses the release settings and exposes the lab. The commands save it separately and restore the ordinary release build.

```sh
source labs/android/env.sh
apk=app/build/app/outputs/flutter-apk
(cd app && flutter build apk --release --no-pub --dart-define=LOOKDEV=true)
cp "$apk/app-release.apk" "$GLOBE_TOOLS/lookdev.apk"
(cd app && flutter build apk --release --no-pub)
python3 labs/android/audio_guard.py --apk "$apk/app-debug.apk" \
  --apk "$apk/app-release.apk" --apk "$GLOBE_TOOLS/lookdev.apk"
bash labs/android/audio/build.sh
avd=emulator-5564
for test in debug open play; do
  python3 labs/android/audio_launch.py --android "$avd" --case "$test" \
    --apk "$apk/app-debug.apk" || break
done
python3 labs/android/audio_launch.py --android "$avd" --case release --apk "$apk/app-release.apk"
python3 labs/android/audio_launch.py --android "$avd" --case lookdev --apk "$GLOBE_TOOLS/lookdev.apk"
```

[The guard](../../labs/android/audio_guard.py) checks every packaged DEX for references to either setter on `AudioManager`, including calls from renamed classes. It then verifies that deliberately broken copies of the dependency fail Gradle and the restored copy builds. [The launch test](../../labs/android/audio_launch.py) runs a permission-free media player in a separate process. It checks focus history, focus callbacks, normal mode, advancing sample positions and underruns. Debug ART traces must span plugin registration and the first Flutter frame. The open control must create players. The play control must complete the authored sounds using game attributes. See `$GLOBE_MEDIA/validation/audio-guard.json` and `validation/audio-launch/<case>/{screen.png,summary.json}`. Only the debug app is traced. The emulator checks pictures and logic. Physical routing, listening and frame rate require a phone.

### Backend selection

The [Gradle configuration](../android/app/build.gradle.kts) decodes the two backend switches that Dart reads. It emits only a boolean. The manifest removes [FirebaseInitProvider](https://firebase.google.com/docs/reference/android/com/google/firebase/provider/FirebaseInitProvider) so initialization remains with the shared Dart backend. In sample mode the activity registers the image picker, Android lifecycle support, audioplayers and the JNI pair used by path_provider explicitly. Registering the generated plugin list would also touch Firestore.

| Dart build settings | Android behavior |
| --- | --- |
| Neither backend, empty values or an unknown backend | Bundled sample. Skip Firebase plugins and Google Services resources even if a developer has a registration locally. |
| Nonempty `BACKEND_EMULATOR` | Register plugins. The emulator backend wins over dev. Dart supplies its configuration. |
| `BACKEND=dev` | Register plugins. Supply the Android app's private `app/android/app/google-services.json`, or the matching Android `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_SENDER_ID` and `FIREBASE_PROJECT_ID` build settings. |

For the Android emulator, run the local demo services and build with `--dart-define=BACKEND_EMULATOR=10.0.2.2`. That address reaches the Mac's loopback. Firebase Auth uses HTTP there. Gradle includes [the exception for that address](../android/app/src/emulator/res/xml/emulator_network.xml) only in emulator backend builds. Sample and dev builds use Android's default policy.

The [offline tests](../../labs/android/backends.py) use fabricated values in a separate directory and never launch a backend. Each of eight builds checks the plugin switch, Google Services selection, invite filters and network policy in the merged manifest. All eight must keep the card provider and omit the Firebase startup provider. The lint exception for a missing class applies only to the manifest rule that removes that provider. The APK checks repeat the test on the packaged debug and release manifests.

For live authentication Michael will need the Android registration for this exact package and the SHA-1 fingerprint of each signing certificate in the existing project. For Google sign-in, configure the provider and the matching web client ID. Keep registration files, keys and user data out of git. See [Android Google sign-in setup](https://firebase.google.com/docs/auth/android/google-signin), the [Google Services plugin](https://developers.google.com/android/guides/google-services-plugin) and [Flutter Android integration](https://pub.dev/packages/google_sign_in_android).

### Invite links

The launch activity handles HTTPS paths starting with `/j/` on `fantasysnow.com`, `www.fantasysnow.com` and `fantasy-snowfall-dev.web.app`. Each host needs a valid HTTPS certificate and its own `/.well-known/assetlinks.json` for the installed signing key. [Android 11 and earlier require every declared host to verify](https://developer.android.com/training/app-links/add-applinks). A separate filter handles the website's `fantasysnowfall://j/CODE` button.

Flutter reads a fresh launch from `defaultRouteName`. After process death, Android can restore a task with its original URL before sending the new invite to `onNewIntent`. MainActivity skips the stale URL. It holds incoming links until the first Flutter frame, when the Dart observer is ready. Flutter still validates and delivers each intent. A restored task receives the new link through the warm callback even when the process is new.

Check `adb shell pm get-app-links com.mcmackmedia.fantasysnowfall`. Open a synthetic invite using `adb shell am start -W -a android.intent.action.VIEW -d "$TEST_INVITE_URL"` without a package override. On a fresh emulator the demo sign-in and name pages should lead to six filled boxes. Open a different invite while the app runs, then again after sending the app home and ending its saved process while keeping the task in Recents. Each time, check the new code and one `client.invite.link_opened` event with no code or URL. Stop before joining a league.

### Tracker device context

The engine-wide `MethodChannel('fantasy_weather/device')` is available before a globe is created. Call `info` with null arguments. Android returns exactly five strings.

| Key | Source |
| --- | --- |
| `platform` | `android` |
| `os_version` | Android release string from `Build.VERSION.RELEASE` |
| `device_model` | Public product model from `Build.MODEL` |
| `app_version` | Installed version name and numeric build joined by `+` |
| `app_build` | Version code as a decimal string |

The channel reads no identifier and needs no permission. It makes no network call. Non-null arguments to `info` return `device_arguments` with the message `Expected null`. An unknown method returns Flutter's unimplemented response.

Run the paired study below with `--only device-info`. The driver compares the raw channel to `DeviceInfo.read()` before opening the globe, with it attached and after disposal. On Android the host waits for the Vulkan thread to exit before allowing that last read. All three phases exercise malformed arguments and unknown methods too. Inspect the device maps in `diagnostics/device-info/{ios,android}.json` beside `android-pair.png`. The Android release rehearsal independently compares the map to system properties and the installed APK manifest. Extra keys fail both tests.

After each route the isolated app exercises the shared Flutter reader, tracker and problem reporter against an in-memory HTTP client. The tracker must identify Android before the channel replies. Each queued event is stamped with separate top-level version, build, OS and model fields when sent. Problem reports retain the combined version and include OS, model and build in the detail. The rehearsal checks the session, platform and build headers on both routes and verifies two consecutive taps have distinct event IDs and successive sequence numbers. Only the seven pass flags in `contextChecks` and the five public device strings leave this check through local adb. No requests reach a server.

### System Back

Android's Flutter activity routes committed Back actions to the framework. Onboarding owns navigation and records `client.ui.tapped` with `control=system.back` in its existing `PopScope` callback. Recording a second event on the Activity or Earth view would count the same action twice. Cancellation must leave the task, page and event count unchanged.

Exercise the real onboarding pages in an isolated debug APK with a synthetic session, a local tracker sink and HTTP disabled. Use a dedicated stock AOSP emulator in three-button mode. The optional `--gestures` pass switches that emulator to edge navigation, injects a cancellation before each committed swipe and restores the original navigation mode on exit.

```sh
source labs/android/env.sh
bash labs/android/build-study.sh back
adb -s emulator-5564 install -r "$GLOBE_TOOLS/back.apk"
python3 labs/android/back.py --android emulator-5564 --gestures
```

Rules should return to welcome. Welcome, lobby and draft should each record one Back before leaving the foreground, with no duplicate on reopening. The study checks the source digest, the resumed activity, the event order and the actual focused Android window. See `$GLOBE_MEDIA/back/emulator-5564/` for the contact sheet, per-page images and filtered tracker logs. Only app-owned windows are captured. The emulator verifies navigation and event delivery. Frame rate and physical feedback require a real phone.

## How a frame reaches the screen

1. Flutter builds the platform view `earth` with the original draft. [EarthView](../android/app/src/main/kotlin/com/mcmackmedia/fantasysnowfall/EarthView.kt) registers `earth/<viewId>`. Every controller request uses the same name and payload on both platforms. The view's render looper orders calls, touch samples, Choreographer ticks and GPU submissions. Image decoding runs on workers. [Scene](../android/app/src/main/cpp/scene.cpp) owns the public state, replies and events.
2. Convert touch positions and spans to logical points. Use the same 0.87× and 100× nominal lens limits, 85° pole limit, asymptotes, spring equations, interruption rules and fly-to paths. Temporary sheet offsets affect projection. A two-finger duel exit returns to the saved view. A moving sheet defers local weather work. Weekly fixtures, selection, rings, roof anchors and pair completion all run through the real controller contract.
3. [The shader adapter](../android/shaders/compile.py) reads the production Earth, CityBars, CityWeather and Cast Metal libraries. It lowers stage I/O, packed vertex reads, texture/sampler bindings and matrix conventions. Build-time specializations remove unused attachments and resources. The generated HLSL, SPIR-V and C++ module table stay in the native build directory. The cloud kernel packs adjacent density samples into a transfer buffer and uploads the same 128 × 96 × 48 R8 volume as Metal.
4. [Renderer](../android/app/src/main/cpp/renderer.cpp) loads the original Flutter bundle. It validates LZFSE/KTX payloads and mip chains, uses native ASTC when available and decodes the same blocks to RGBA otherwise. Wind uses a two-component half-float grid if the GPU lacks signed-normalized filtering. Six local detail tiles and the tagged page atlas extend the same projection. The cache-only study uses a fixed San Francisco set. Controller map and station updates exercise the ordinary decoding, expiry and local precipitation paths.
5. Draw Earth, flow, shadows, city columns, weather and skinned actors in linear HDR. A foreground placement restarts depth after city geometry. Its silhouette masks just the covered annotation pixels, including the four source texels when resolving a smaller viewport. A placement with `allowCityOverlap: true` shares the scene depth. Bloom and tone mapping precede sharp markers and duel text. Present the sRGB image through an Android surface swapchain. Two fenced CPU slots retain in-flight resources, with a presentation semaphore per swap image.
6. Pause stops scheduling, cancels outstanding measurements and releases the activity refresh hint. Surface replacement rebuilds the presentation objects. Memory pressure evicts resident cast assets and allows the bundled WebP recovery path. The rate governor reads the host display, low-power mode and thermal status. The [window hint](https://developer.android.com/reference/android/view/WindowManager.LayoutParams#preferredRefreshRate) and [surface hint](https://developer.android.com/media/optimize/performance/frame-rate) are requests. Only a physical device can establish the displayed frame rate.

Disposal closes the worker queue to new uploads and releases Vulkan resources on the render thread. If a display tick is already in flight, the thread consumes it without drawing before quitting. A sleeping display has a 500 ms timeout. Each Android capture waits for the render thread to leave the process and checks the final log for late callbacks.

The Android chooser uses `fantasy_weather/share` and `shareResult`. PNGs are served with temporary read access from an in-memory provider and expire after five minutes. A one-use, app-scoped callback identifies a copy or other selection when the OS supports it. The reply contains `completed` and an optional bounded `activity`. A choice cannot establish delivery. No package, contact, text or shortcut leaves the chooser in the reply. The tests dismiss the chooser without sending anything. Haptic intent maps to Android's view feedback API, which respects system settings. The week chooser uses the existing Flutter child on Android. The shared game tracker records opened, selected or closed with the app and system menu sources distinguished.

## Native events

The renderer invokes `telemetry` on the existing `earth/<viewId>` channel. [The contract](globe-channel.md#native-telemetry) and [the tracker catalog](../../backend/docs/events.md) define its flat fields. Android uses all 14 native globe events. It has no separate transport. The engine-wide device context above is independent of view creation and loss.

- One gesture spans first contact through final lift or cancellation. The renderer saves the camera before momentum, recognizes a touch pair modulo 180° and keeps all simultaneous movement flags. A single tap can still become a double tap for 340 ms. Selection and haptic feedback happen immediately. A later spring pulse does not change the saved finger-up fields.
- Flight, duel and sheet events follow state changes. A submitted draw can expose new rain, snow or lightning. Cast actions distinguish rejection, interruption and completion. A slot name stays private to the controller. Only a verified take can contribute its cue to telemetry. A dropped frame cannot finish it.
- A moving actor can send `place` every frame. For an existing slot, Android compares the model, full cue request including partner, mascot clip, fill target, plane and `allowCityOverlap`. When these match, it applies the geometry and replies successfully without emitting another `client.globe.cast` start or finish. A changed target, plane or overlap flag gets a separate zero-duration acknowledgement while the original action keeps its clock. Explicit `play`, cancellations, rejections and committed `castHit` contacts keep their normal behavior.
- The original 180-byte `assets/tiles/coverage.json` lists the 63 day/night pairs. Exclude open ocean before choosing the nearest six tiles. A damaged list reports `tile_local/invalid` once and keeps individual lookups available. A broken declared pair reports `tile_local/decode`. Load failures coalesce by bounded source and reason with a ten-second trailing count. A rejected map that has already emitted a failure sets error details to `reported` so Dart can avoid double counting.
- Android thermal statuses 0, 1–2, 3 and 4–6 map to nominal, fair, serious and critical respectively. An unavailable reading is −1. Quality changes report the submitted surface and destination tier. Frame windows accumulate ten seconds of active callback intervals. The GPU measurement and requested rate travel with each submission. A missing timestamp is excluded from the mean. A completed window at an old rate cannot trigger a new rate decision. These values describe renderer load. Only a physical display test can establish frame rate.
- Android listens for thermal and energy saver changes, including brief intervals while another frame is rendering. Devices without the thermal API retain the unknown code. A failed listener registration falls back to polling. `client.globe.rate_changed` carries exactly `from_hz`, `to_hz`, `reason`, `thermal`, `low_power` and `active`. A wake caused by a camera command precedes its flight event. Repeat notifications and replacement surfaces inherit the current request without duplicating the event.

Run the [paired driver](../../labs/android/cues.py) with `--only rival-layout --only layout-settings` to check this rule. The first case sends 69 successful placements through the Flutter controller and requires exactly one start, one contact at tick 330 and one finish. The second changes the target, plane and overlap flag in turn, repeats each request, and requires exactly three extra acknowledgements.

### Interactive refresh

The [shared policy](automatic-quality.md#interactive-refresh) caps active requests at 60 Hz from the first fair reading or battery saver notification and at 30 Hz for critical heat. Normal rest is 30 Hz, saver rest is 20 Hz and serious or critical rest is 15 Hz. The optional iOS diagnostic preflight has no Android channel command.

Returning to 120 Hz after a thermal or saver limit requires 30 continuous seconds at nominal power and 12 consecutive eight-frame windows at 60 Hz averaging at most 7.5 ms each. These intervals can overlap. A missed submission, slow window, gap over 300 ms, restart after rest or lighting tier change clears the recent evidence. A shorter thermal episode cannot shorten a GPU retry delay. Persistent overload at nominal power triggers retries after 4, 12, 36 and then 60 seconds. The sky and ground have their own 45-second cooldown.

## Cast Studio playback

The [NDK reader](../android/app/src/main/cpp/cast/cue.cpp) follows [Take.swift](../tool/cast/studio/Take.swift) and the [channel contract](globe-channel.md#cast-playback-and-feedback). The Flutter asset bundle is the only source of the catalog, CST1s, textures, WebPs and compressed motion files. No conversion or network fetch runs at playback. A serial asset worker validates the v1 catalog and decodes at most 1 MB of LZFSE to at most 4 MB of JSON per take. It checks rig and joint names, monotone ticks, numeric bounds, quaternion length and direction, and the contact schedule. A cache of 24 takes can be dropped on memory pressure. A late read cannot replace a newer command in the same slot.

CMake reads the catalog’s `pieces` object at configure time, validates each name, asset pair and numeric camera fit, and generates the native standalone table. An additional piece can therefore accompany its primary even before the public Dart enum grows. City names come from `CastModel`. Asset paths supplied over the channel are never used as filenames.

The primary and its optional companion use one anchor, clock and depth policy. The companion uses the primary model transform directly, with no extra ground shadow. The shared `city` rig preserves procedural motion in unauthored parts. A take named for one city starts from its own authored pose. Buffalo’s `scoredBuffalo` calls for the silent `snowPuff` companion `bisonFlurry` on the same clock. `drop` still takes an optional puff. Interruptions blend from the outgoing pose for 80 ms without shifting contacts. A repeated placement of the same actor and request preserves its clock. Play starts a new take. An invalid key or incomplete pair returns a cast argument error. An unavailable track or incompatible model falls back to the old clip or idle motion.

The first visible pose starts the clock. Only a successful Vulkan submission consumes the impacts crossed since the last submitted pose. A skipped draw, hidden anchor or fallback plate cannot send a hit. The cursor survives graphics replacement, a long frame can report several contacts and a looping take reports each contact once. Reduce Motion selects the authored still, zeroes its animated light and sends at most the first contact with `reduced: true`. Private previews never send game feedback. The local slot exists in `castHit` only.

The [LZFSE reader](../android/app/src/main/cpp/assets.cpp) gives the decoder an output buffer with one extra byte to detect truncation. Only the decoded prefix becomes a retained byte vector. This keeps a small toy from paying the cost of initializing and shrinking a 32 MiB vector before its first pose. The short pick can otherwise end before its first contact on a cold debug launch.

### Weather rewards

Request the primary cue on the mascot or a city. The catalog supplies the companion. Each row produces one contact from the primary and none from the companion.

| Effect | City cue | Mascot cue | Piece | Contact at 600 ticks/s |
| --- | --- | --- | --- | ---: |
| Snow | `bigSnowCity` | `bigSnowHero` | `snowDump` | 285 |
| Rain | `bigRainCity` | `bigRainHero` | `rainBurst` | 294 |
| Heat | `bigHeatCity` | `bigHeatHero` | `heatShimmer` | 276 |
| Cold | `bigColdCity` | `bigColdHero` | `coldSnap` | 285 |

For each primary, compare the `cue-` pair at impact, the `quiet-` pair with Reduce Motion and the `hit-` pair from the public Flutter controller. The city’s own idle motion continues after a generic take ends. The four `after-` pairs freeze both renderers exactly 480 ticks past the authored duration. The live city cases require two skinned meshes, one seven-field contact, a committed finish and then a cleared stage. The final screenshot checks removal. The live mascot cases keep the last pose. The rig test also samples each generic track on all 72 city packages. The standalone anchors use a horizontal center of 0.5, foot of 0.934, scale of 0.423 and pitch of 5°.

### Title beat

Use `snowGauge` with `fill: 0`, `cue: 'titleBeat'`, `prop: 'titleGauge'` and `propCue: 'titleSet'`. The gauge owns the slot. For the lettering alone use `CastModel.titleGauge` with no cue. The standalone anchor belongs to the lettering. In the paired take both meshes use the gauge’s transform and clock.

Run `--only cue-title` for synchronized pairs at ticks 227, 228, 384, 535 and 900, plus Reduce Motion and real-time playback through the Flutter controller. The anchor is centered at 71.5% of the view height with height `floor(0.53 × width)`. Only the gauge reports the contact at tick 228. The cap and lettering are silent. Both tracks hold their final transforms for Reduce Motion. The rig study samples both skins at every authored tick including the last.

### Standalone previews

In Layers → Camera → Preview a reward or prop, choose Fantasy Snowfall title or a weather prop. The catalog supplies the model fit. Each piece uses the same foreground card as a city toy and moves toward the upper left as the camera focuses a city. A wide viewport uses the fixed card position. The mascot, gauges and avatars keep their globe anchors. The preview policy leaves explicit game placements and paired takes unchanged.

Run `--only preview --only model-titleGauge` to compare the picker’s home and focused positions for the lettering and each weather prop, plus the explicit title placement. The native test also checks every model through the zoom range at six viewport sizes.

### Rivalry

Place the left avatar at the center of the card, with a height of `floor(0.27 × width)` (108 points on the 402-point comparison). The four left cues `duelStare`, `duelFlex`, `duelSlump` and `duelShake` send one contact at ticks 246, 330, 330 and 288 respectively. The right `rival` track stays silent and shares the same clock.

Omit both partner fields for the catalog pairing. On either `place` or `play`, supply both fields to choose an opponent. For example, use `model: bearAvatar`, `cue: duelFlexBear`, `prop: yetiAvatar` and `propCue: rivalFlexYeti` on placement. Play keeps the model already in the slot. Either role can be Bear, Bolt, Cactus, Drop, Penguin, Snowman, Sun or Yeti, including the same avatar in both roles. The role, beat and rig must all agree. Flex and Slump have identical clocks, so matching their durations alone would let a win show two winners. All other pairings must match the catalog exactly.

Flutter’s [placeRivalry and playRivalry helpers](globe-channel.md#avatar-rivalry) send these same commands. The Vulkan stage holds both poses while the next take loads, and cancels the previous contact immediately. A mirror reuses one mesh with separate skin matrices, expressions and materials for each draw. A layout-only placement keeps its playhead. Clearing or replacing the take drops uncommitted hits.

Run `--only cue-rivals` for default opponents, reduced stills and four-beat sequences through the Flutter controller. Each sequence uses one placement and three plays in the same slot. Run `--only rivals-stare --only rivals-flex --only rivals-slump --only rivals-shake` for every ordered pair at contact through `placeRivalry`, and `--only cue-controls` for invalid bindings. The audit checks the two mesh counts against the standalone captures and compares each explicit default with the omitted default on both platforms.

The [rig check](../../labs/android/rig.py) exercises the asset reader with the shipped rigs and compressed cues. For each left take it tries every right model with every right track. It also checks missing fields, swapped roles and overrides on ordinary props. Each accepted request must deliver just the left contact during animation and once again in a separate Reduce Motion run. See `rig/cues/rivals.json` and `rig/cues/android-rivals.json` for the requests and accepted tracks, contacts and rejections. The glove check compares all 64 pairings on every tick from 288 through 619 against the Studio limits of 0.0025 separation and 0.0015 overreach in model units. See `rig/cues/*-grips.json` for each pair’s worst tick.

## Device, surface and clock recovery

[Vulkan results](../android/app/src/main/cpp/gpu.cpp) distinguish a dead device from a lost Android window. The [render thread](../android/app/src/main/kotlin/com/mcmackmedia/fantasysnowfall/EarthView.kt) owns one retry budget and serializes this work with commands, frame submission and lifecycle callbacks.

- On `VK_ERROR_DEVICE_LOST` (−4), stop using the previous device. Save the CPU actors and their animation clocks. Release presentation resources and device children, then build a fresh instance, device, queue, render targets and pipelines. Reload the bundled assets, replay the latest accepted bytes for each weather layer and restore the two most recent label atlases. Resident cast meshes and detail tiles reload on demand. The original scene retains camera, selection, weekly data, weather observations and duel progress. No Flutter command, haptic or settled pair event is replayed.
- On `VK_ERROR_SURFACE_LOST_KHR` (−1000000000), keep the device and rebuild presentation resources on a valid window. If no window exists, wait for `surfaceChanged`. Normal surface recreation and an out-of-date swapchain need no fault telemetry. A paused app releases its refresh hint. After retry exhaustion it also releases the swapchain before Flutter can retire the window.
- A timer independent of Choreographer checks the last completed frame every 500 ms. Two seconds without a completion on a visible, active, attached surface starts replacement. Background time does not count. Frame and upload fences have two- and five-second waits respectively. A driver that never returns from a system call can still block its own render thread. A simulated result cannot establish how an individual GPU or driver reacts to a hardware lockup.
- Each 4096 × 2048 infrared map uses eight 256-row Vulkan submissions. The scissor and render area bound the pixels written. Fragment coordinates are absolute on Vulkan. Metal supplies the matching origin to its compute shader. The final band generates the 13 mip levels before any frame samples the map. The NDK test reads all 13 levels for both weather assets and checks exact bytes against an independent full-image pass.

The native view invokes [`telemetry`](globe-channel.md#native-telemetry) on `earth/<viewId>`. It sends `client.globe.gpu_reset` when it detects a fault and `client.globe.renderer_recovered` only after both successful presentation and a signaled GPU submission fence. A third reset within 30 seconds sends `client.globe.renderer_failed` and stops drawing. A fresh foreground session grants a new attempt. Its duration includes the wait in the background. The tracker receives signed `gpu_code`, fixed categories and bounded scene counts. No error text, account data, device identifier or image enters these events.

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
python3 labs/android/duel_motion.py --sim "$sim" --android "$avd"
python3 labs/android/pacing.py --sim "$sim" --android "$avd"
python3 labs/android/rig.py --sim "$sim" --android "$avd"
python3 -m unittest discover -s labs/android -p 'test_*.py'
python3 labs/android/audit.py --inventory
python3 labs/android/recovery.py --android "$avd"
python3 labs/android/parity.py --sim "$sim" --android "$avd" --resume
python3 labs/android/launches.py --sim "$sim" --android "$avd"
python3 labs/android/parity.py --read
python3 labs/android/audit.py
```

The atlas command seeds existing local bytes on both devices. On a first run only, add `--fetch` to retrieve missing public EOX and NASA tiles for the fixed test pose. The paired study makes no per-frame tile downloads. Use `--only earth --only clouds` or a fixture ID for a focused run. Rebuild and reinstall the study apps after native, asset or driver changes. The proof separates changes confined to the Flutter game from the standalone globe fixtures.

Each case saves its commands, raw PNGs, responses and validation logs in `$GLOBE_MEDIA/<group>/<case>/`. The script converts embedded profiles to sRGB before measuring full-frame, lit-pixel and selected subject errors. `android-pair.png` shows Metal on the left and Vulkan on the right. `android-error.png` magnifies absolute RGB error four times. Each complete group has an `android-sheet.png`. The audit writes `contract.md`, `pairs.csv` and `summary.json` after checking the source digests, raw evidence, command acknowledgements, errors, events and inventory.

Run `parity.py` with both devices and `--only recovery --only matched-recovery --only week-recovery` for six renderer cases and two game sessions. Both sessions send the events through `GlobeController.onTelemetry` and the shared `Telemetry` entry point. The ordinary sample also checks for exactly one ready event at startup. Each session taps Seattle after the replacement frame. Inspect the score, chart and globe in `matched/matched-recovery/android-pair.png` and the original platform insets in `target/week-recovery/android-pair.png`. The debug study substitutes a signed result at the normal acquire or present check, or deliberately stops requesting display ticks. Metal uses its own frame and clock rehearsals. [The validator](../../labs/android/telemetry.py) checks the whole native stream against the catalog before selecting the three GPU events for recovery order, scene context, platform codes and completed replacements.

The weather cases set the roster before loading the five maps and run one device at a time. A passing pair requires all five observations on both renderers before the fault, then all five layers restored by the replacement. Only those simulator cases set `GLOBE_RECOVERY_MAPS=5`. In `late-radar` the harness repeats lightning, rejects a damaged radar and pauses 5.5 s before delivering the valid radar. A surface-only retry keeps the Vulkan textures in place. A fresh frame can arrive before restoration finishes, so the study waits for every Metal upload before capturing it.

The [trace exporter](../../labs/android/event_traces.py) runs in the audit. For an earlier focused check, run these commands after installing the study apps and seeding the atlas.

```sh
python3 labs/android/parity.py --sim "$sim" --android "$avd" --resume \
  --only touch --only redirect --only after-drag --only rain --only storm \
  --only grip --only invalid --only hit-controller --only hit-cancel --only hit-preview \
  --only tracking --only device-info --only reset-day --only late-radar --only hit-recovery --only menu --only share
python3 labs/android/event_traces.py
```

Read `telemetry/index.md` and `telemetry/index.json` under the media directory. Each range points to an ordered JSON array and its pair. `touch01.json` through `touch04.json` are Android packets. The `-ios.json` files are the Metal and system menu references. Share replies are separate. Capture logs include callbacks through the screenshot handshake. Live finite cue comparisons wait for the committed finish on each platform. A cut from stamp to crown must cancel the outgoing take and finish the incoming take. The recovery study also saves `telemetry.json` beside the Android-only exhaustion and foreground cases.

After the device, trace and recovery runs, replay the captured events with the shared controller and tracker. The in-memory client checks the ordered events and all flat fields through batch serialization. The second pass refuses each multi-event batch. Every retry must arrive separately with the original ID, fields and context. The Android journal includes the terminal retry case from the recovery study. Set `GLOBE_RETRY` to its emulator directory if it ran on a separate AVD.

```sh
export GLOBE_RETRY="$GLOBE_MEDIA/retry/$avd"
(cd app && flutter test --no-pub ../labs/android/tracker_test.dart)
```

Run `(cd app/android && ./gradlew :app:testDebugUnitTest :app:lintDebug)` for Android boundary checks. The tests feed category codes directly to the chooser reply mapping, including selection with a cancelled activity result. No test opens a receiving app. Only an actual device run with an approved recipient can verify the receiving side.

The `tracking/rate-cycle` case compares a resting view, the first display request on a `pose` command, both flight events and the return to rest. The trace checker verifies the six fields, power limits, activity, frequency continuity and reason on every request in a view. Different displays can request different active frequencies.

The thermal cases refuse physical devices, prior overrides and non-nominal emulators. At rest, the dedicated AVD visits light, moderate, severe, critical and nominal. A moving Miami toy tests a short critical interval after light heat. The active request drops to 30 Hz and returns to 60 Hz when the thermal callback reaches nominal. The driver resets the service and verifies automatic control even on test failure. The iOS simulator holds the same scene without a heat override. Natural heat, display response and sustained frame rate need a real phone.

The emulator-only [retry study](../../labs/android/recovery.py) additionally checks normal pause, two retries, exhaustion, a same-process foreground return and swapchain invalidation. Inspect `retry/<emulator>/checks.json` and each `before-after.png` for the healthy Android control and recovered view. The stopped state is excluded from image claims. No test requests an actual GPU hang. The emulator establishes pictures and logic only. Frame rate needs a physical phone.

Use [the limits](../../labs/android/checks.py) when evaluating a pair. Native choosers, OS insets and independent motion sampling have descriptive image errors. Those cases check behavior separately. The additional matched game views use a 402 × 874 point canvas, 3× density, 62 and 34 point insets and identical tab clearance. The normal launch and menu tests retain OS insets. The cold-start test requires 16 visible roofs and a 320 point sheet on every launch.

The renderer's network toggle controls the tile stream. Flutter refreshes weather independently. For paired game captures the lab gives each process an empty temporary weather cache with recent check times. Both devices start from the packaged observations, and every snapshot records the five observation times. A saved map, new station report or clock mismatch fails the run. The ordinary APK still updates live. The map and station cases exercise uploads, replacement and expiry directly.

The clip and interaction sheets freeze each moving subject at an explicit point in the animation. The two simultaneous grids use Reduce Motion and send all 13 play and 10 interact commands through the channel. This keeps the grids comparable when the two operating systems deliver a batch at different times. The separate play, grip and fill examples use live animation clocks. For each city overlap pair the audit also compares which pixels change under the placement option. It requires more than 100 changed pixels inside the subject rectangle on each platform and at least 95% intersection over union.

Use `--only cues --only cue-city --only cue-avatars --only cue-rivals --only rivals-stare --only rivals-flex --only rivals-slump --only rivals-shake --only cue-title --only cue-rewards --only cue-controls` for the [authored motion tests](../../labs/android/cues.py). The inventory includes every primary and companion name. Compare `before-stamp` with `cue-stamp` at ticks 251 and 252, and `puff-airborne` with `no-puff-airborne` at the same city pose. In `hit-controller`, the actual Dart controller places, moves and plays the actor and records its public callbacks. The recovery case requires one hit before the simulated loss and none on replay. The channel validator checks all seven contact fields, types and counts.

The camera script supplies both implementations the same 23 seconds of input at 60 and 120 simulated ticks per second. Inspect `camera/{60,120}/swift.csv`, `android.csv`, `android-errors.json` and `android-curves.png`. The rig check compares every sampled joint, material control and prop against Swift, with a maximum absolute error of 0.00015. The motion comparison writes `rig/cues/cases.json`, raw Swift and Android float streams, and `rig/cues/android-errors.json`. It tests every city on every generic city track, half a tick around each contact, a second cycle, held end poses and two samples of each reduced still. These tests and the emulator verify images and logic. Frame rate requires a real Android phone.

The system gesture cases cover a short 650 ms pinch and a 3.6 s pinch held through the animated return from a real game row. The latter requires one exit and one clear before the release event and compares the restored camera at rest. This avoids comparing arbitrary display ticks in a moving flight at finger-up.

The [duel replay](../../labs/android/duel_motion.py) uses the same city pairs as the captures. The 16-second script interrupts a flight, retargets a settled pair, drags through both pitch limits, reverses finger order during a twist, changes view size, pinches out and returns to the saved pose. It also covers the Reduce Motion fade and a cut. The check compares pose, camera axes, bars, arc, labels and segment at every tick. A single missed event, extra pinch exit or shifted settling tick fails the test. Inspect `duel-motion/{60,120}/input.json`, `swift.csv`, `android.csv`, `android-errors.json` and `android-curves.png`. Both camera plots use scripted time. Frame rate requires a physical Android phone.

The [pacing replay](../../labs/android/pacing.py) compiles the unmodified iOS `FramePacing.swift` and the production NDK policy. It feeds both programs the same synthetic cost samples, including completions at a previous refresh request, idle gaps, battery saver, heat changes, camera zoom, duels and reversals during a fade. The policy discards load history once per sky or ground destination change. Passive channel traffic leaves the input timer alone. Under `pacing/`, compare `swift.csv` and `android.csv` using the column names in the script. The `android.json` report requires exact discrete decisions and an absolute tolerance of 0.000001 for blends. A synthetic request cannot measure physical presentation.

For an additional address and undefined behavior sanitizer check, run these after the motion comparison. The host reader uses the original on-device Swift sample times and checks the held poses and every impact boundary again. Read `rig/cues/sanitized-errors.json` beside `android-errors.json`.

```sh
bash labs/android/tests.sh sanitize
python3 labs/android/rig.py --android "$avd" --read --sanitize
```

## Physical phone checklist

Use an unlocked, already authorized arm64 Android phone supplied by Michael. Leave prompts for him. Record the model, Android version, GPU, resolution, refresh mode, battery saver state, battery temperature and thermal status. Use the local sample with no account. Test at the owner's normal display settings first. If the phone supports a separate high-refresh mode, have Michael select it for the second pass. Keep screen brightness and charging conditions stable and record them. Allow the phone to cool to its initial thermal state before the second pass.

The separate non-debuggable release app has the suffix `.measurement` and uses the same native library. It calls the actual game shell's scripted routes. It cannot replace the regular app. The following commands assume `SERIAL` identifies the supplied device.

```sh
source labs/android/env.sh
for route in idle drag fly duel rows tabs lists win moment celebrate
do
  bash labs/android/build-phone.sh "$route" || break
  python3 labs/android/phone.py --phone "$SERIAL" --route "$route" --repetitions 3 || break
done
```

Each run waits six seconds for the sample, verifies the controller, allows two seconds to identify the Flutter surface, then requests the shared 1.5 second warmup and 16 second native measurement. Collect Flutter timings, Vulkan submission and available GPU intervals, and the actual presentation timestamps for this app's composed Flutter layer. The [SurfaceFlinger frame tracker](https://android.googlesource.com/platform/frameworks/native/+/refs/heads/main/services/surfaceflinger/FrameTracker.cpp) records desired, actual and ready times. Ignore unused and pending values, deduplicate overlapping history and reject incomplete coverage. The native probe's submit count cannot establish presentation rate. An absent display timestamp is unavailable data.

The collector checks the actual screen state in `frames.json` under `observed`. The same file keeps `nativeEvents` from the game’s telemetry sink for the offline sample. After the measurement the app serializes those events through the production tracker into an in-memory HTTP client. The test checks the order, distinct event IDs, device fields and every flat property. The host validates the complete catalog and rejects unexpected GPU recoveries. It checks paired sheet transitions, city focus starts and finishes, and the same duel through all four phases. See `nativeEventCounts` in `summary.json` and the render device, surface sizes, texture support and display settings in `device.json`.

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
| moment | Cold small pick, then great pick. Each drops a city, receives the mascot answer and finishes with exactly two contacts |
| celebrate | One mascot cheer and eight distinct city arrivals on the draft celebration page |

For both cast routes, use the default motion setting. The collector checks the native placements and the events received by the game in `observed.moments`. Inspect them in `frames.json`. A place acknowledgement alone cannot prove that a take reached its contact. The separate paired tests exercise Reduce Motion.

- With Michael's local music already playing at his chosen volume, run three cold launches of the sample and three of the LOOKDEV release on each available route (speaker, wired and Bluetooth). In LOOKDEV, open the lab, play First launch, close during a sound and reopen. Check that effects stop on close and resume on demand, music stays audible without pause or ducking, and output stays on the selected device. Leave volume and connections to Michael. Record the route type and result only. Keep music and device identifiers out of captures.
- Keep `device.json`, `frames.json`, `surface.csv` and `summary.json` for each repetition under `$GLOBE_MEDIA/phone/<route>/`. Report presented frames per second, p50, p95, p99 and worst presentation gaps by route and repeat. Keep the Flutter build/raster distributions and native GPU times separate. Inspect the route with the largest gap before attributing it to the renderer. Report idle separately, since the globe intentionally slows at rest.
- For a sustained run use `--route duel --repetitions 10` with the duel build, then repeat drag and fly while warm. Compare early and late runs against thermal status and power saving. Confirm that high-refresh motion requests reach the physical screen, including when the platform view has a virtual display. Verify the window hint clears after the gesture, on background and on disposal.
- On a 120 Hz device, correlate `rate_changed` with `thermal_changed`, actual presentation times and GPU submission times during a warm run and a return to nominal. Ask Michael to toggle Battery Saver once if he is willing. Verify the cap through gestures, tier changes and resume. Check at least 30 seconds of cool activity and 96 consecutive qualifying submissions before expecting the first restored 120 Hz request. Record sustained 60 Hz if there is insufficient headroom. Do not heat or override a physical phone.
- Check actual touch and haptic feel on the ordinary app. Pan and pinch through both elastic limits, reverse a fly-to, pick an edge roof, tilt a duel and pinch back, drag the sheet over local weather, and move between tabs. Check three-button and gesture navigation clearance, interrupted surface recreation, low-memory recovery, Reduce Motion and cancellation of both share sheets. Confirm both enabled and disabled haptic behavior with the owner. Do not send a share or change permissions.
- For the title study, start from a cold process ten times, preload the pair through the normal reader and record the first submitted and presented frames. Check for a missing or cropped gauge or word, one tick-228 contact, both models held at 1.5 s and the same final pose in Reduce Motion. Repeat the transition into `enter` if the launch screen adopts the title. Record startup latency separately from sustained frame rate.
- With the sample open, background and resume for five seconds ten times, alternating a week, a duel and a foreground mascot. Include one screen-off and unlock cycle with Michael. Check visible terrain, five observations, saved camera, selection, a fresh tap and uninterrupted sheet input each time. Inspect app-only logs for late callbacks and fault events. Keep the owner in control of unlocking. Record any spontaneous driver loss separately from debug simulations. Never provoke an actual hang.

For a collector rehearsal, use `--emulator emulator-5562` in place of `--phone "$SERIAL"`. Output goes under `rehearsal/`. The script checks the device class and omits presentation-rate results on emulators. No real-device claim follows from that run.
