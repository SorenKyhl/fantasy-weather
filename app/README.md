# Fantasy Snowfall

A Flutter iOS study of a weather globe with two teams of eight cities. Tap Buffalo, follow the storm toward the Gulf, then turn across the Atlantic to the night side.

[Recordings and full-size images](docs/captures/README.md#media-folder) · [Try City bars](docs/city-bars.md) · [Compare two scores](docs/duel.md) · [Try weather at a city](docs/city-weather.md) · [See the six lighting changes](docs/captures/look/) · [Compare NASA and the simulator](docs/captures/README.md#photographic-comparisons)

The [adaptive quality study](docs/automatic-quality.md) keeps close terrain and weather overlays sharp when the phone gets warm. The [previous five-minute comparison](docs/sustained.md) measured full and reduced drawables on iPhone 15 Pro. The [camera report](docs/camera-motion.md) covers pinch velocity and both zoom limits. Human touch latency remains unmeasured.

| Clouds and radar | This week’s rain | New Orleans |
| --- | --- | --- |
| [![The Americas with atmospheric and weather layers](docs/captures/hero-live.jpg)](docs/captures/hero-live.jpg) | [![Rain against each city's normal](docs/captures/bars-orbit.jpg)](docs/captures/bars-orbit.jpg) | [![Selected rain column at the Gulf Coast](docs/captures/bars-skyline.jpg)](docs/captures/bars-skyline.jpg) |

The [game timing report](docs/weather-cost.md) compares a moving card, three flights, and an entry into a duel. The [earlier short iPhone traces](docs/performance.md#short-measurements-while-charging) include local weather at three distances, 100× camera pans and both zoom limits. The phone was charging. At serious thermal state, the moving weather test fell below 60 fps.

## Run on iOS

Use Flutter 3.50.4 and an iOS simulator or development device with Metal. The simulator captures used Xcode 27.3 and iOS 27.2. Commands below start in `app/`. Choose the specific target from the device list.

```sh
FLUTTER="$HOME/fvm/versions/3.50.4/bin/flutter"
"$FLUTTER" --suppress-analytics pub get
"$FLUTTER" --suppress-analytics devices
"$FLUTTER" --suppress-analytics run -d "$SIM"
```

For hardware use `"$FLUTTER" --suppress-analytics run --release -d "$DEVICE"` with an unlocked, trusted development iPhone. The single [identity configuration](ios/Flutter/Identity.xcconfig) supplies the display name, app ID, team and automatic signing settings across the build configurations. Xcode manages [development profiles](https://developer.apple.com/help/account/provisioning-profiles/create-a-development-provisioning-profile/) with automatic signing. The display name on screen comes from the installed bundle. No service account or API key is required.

The [1024 px marketing icon](ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png) is the opaque, square original. iOS applies the corner mask. After replacing the master, run `tool/render-icon.sh` with Node and FFmpeg to regenerate the phone and tablet sizes, then `node --test tool/app-icon.test.mjs` to check sizes and opacity.

See [internal release checks](docs/internal-release.md) for privacy, the local archive and distribution signature verification.

## Explore

Open **League → Settings → Look development controls** in the game. To watch the cloud on the globe, tap the Layers icon, **Camera → Play mascot reel**. Choose **Preview a gauge** for sample weather, **Preview an avatar** for a character bust or **Preview a city** for an animated [city object](docs/city-objects.md). **Back to the game** ends the preview. The [globe channel](docs/globe-channel.md) supports a tilted North American home view, city label positions, a return flight and a signal for moving sheets. All 16 stations fit above the metric switch. The globe button in the look controls returns to a separate whole-Earth view.

- **Drag or pinch** to rotate and zoom about the midpoint. Let go to coast, or touch again to catch the motion. Close views lean toward the horizon. Stretch past either zoom limit and release for one light tap and a damped return. [See the camera recording and iPhone measurements](docs/camera-motion.md).
- **Double-tap** the ground to fly toward it. Six double-taps from orbit reach 100×. The next double-tap pulls back. Use the bottom-right globe to return home.
- **Zoom into a metro area.** The centre row spans about 100 km at 100×. Layers → Earth → Stream satellite detail loads [historical NASA and EOX imagery](docs/data-sources.md#zoomed-satellite-imagery) for the visible map area and keeps up to 80 MiB on disk. Turn it off to use the bundle alone. [Compare San Francisco and New York](docs/sharpness.md).
- **Tap a team marker** to select it, then the city name to fly in. Teal marks your roster and white marks your opponent’s. The pin button lists all 16 cities, including those on the far side. The roster uses the city names and states in the web reference. Its weekly observation file provides the station coordinates missing from the names list. These are hard-coded samples. No web code runs in the app.
- **Select a city in rain, snow or a thunderstorm** to see the local weather around its bar. The [observed intensity](docs/data-sources.md#weather-at-the-bar) comes from airport reports. Drops, flakes and bolts are simulated. On a flight or sheet drag the close effects fade to the windblown curtain. They return when the view settles. In the globe controls, **Layers → Weather → City weather → Storm replay** loads dated reports for Bangor, Buffalo and New Orleans. Return to the game for current conditions.
- **Open Layers** at the top right, or tap the observation time. Weather has clouds, radar, Recent lightning, regional satellite detail and optional surface wind. Switch [Fine cloud structure](docs/photographic-detail.md#cloud-detail-by-density) off and on at 22× to see clusters of bright tops along broken edges and softer relief inside thick clouds. Earth has the surface, sky, illumination and city controls. [Twilight color and Sunset limb](docs/photographic-detail.md#twilight-and-sunset) let you compare the light on cloud tops with the light along the horizon. Camera has rendering quality, post-processing, motion, feedback and frame tests. Scroll each section for the remaining switches. The settings reset on launch.
- **Layers → Camera → Rendering quality** offers Automatic, Full and Efficient. In the game, Automatic uses a 2× globe at distance and eases detail down during a flight. A deep zoom restores the native drawable after the camera settles. The standalone studies start at full resolution and adapt to heat. Full keeps native detail. Efficient keeps clouds and distant ground at up to 2×. Zooming in restores full terrain detail. Home requests 30 Hz once the camera and bars settle, then returns to the interactive rate on touch. [Compare the views](docs/automatic-quality.md).
- **Check Layers → Earth → City bars** and close the sheet. Compare Rain, Snow or Temp across Week and Season. A white line marks each station's normal. Tap a column for the values or the buildings for a tilted skyline. The [22-second tour in the media folder](docs/captures/README.md#media-folder) shows how Buffalo goes from above normal to below normal when you switch periods. The game switches the layer on. The recording shows the original single team.
- **Day, Dusk and Night** move the camera around the real UTC sun. Tap the crossed eye for an unobstructed view, then tap to restore controls. The globe also responds to drags with the sheet open.
- **Reduce Motion** suppresses idle rotation, inertia, animated flights, drifting clouds, flashing and moving wind. Local precipitation becomes a still shaft or haze. The roster remains available as a list.

The live footer favors US radar near its footprint and switches to cloud or wind time as you turn away. Check the weather sheet for each layer's UTC timestamp. Global infrared can lag several hours. High-resolution GOES improves coverage around the contiguous US. Radar shows reflectivity. **Recent lightning** shows active areas from NOAA’s 15-minute density map. The time refers to the map. Flash times are simulated. Wind is a GFS forecast, off by default. Samples, saved data and recent observations are distinguished per layer. These visuals are for play and do not determine scores or warnings.

## Development notes

- [Welcome weather](docs/globe-channel.md#welcome-weather) pairs the mascot’s cues with staged snow, rain, heat and cold. See the simulator recording at `/#welcome` in the full local gallery. Use `cast.mood(null)` on exit to return to the unaltered weather layers.
- [Avatar rivalries](docs/globe-channel.md#avatar-rivalry) use one slot for any two of the eight avatars. Try `placeRivalry` and `playRivalry` for the face-off, either winner and a handshake. The local gallery at `/#rivalry` shows the simulator frames.
- The [native event catalog](docs/globe-channel.md#native-telemetry) covers gesture outcomes, animation, first visible weather, failed loads, quality and GPU recovery. Set `GLOBE_TRACE_TELEMETRY=1` on a simulator to inspect bounded packets. The [offline timing replay](docs/automatic-quality.md#offline-replay) checks rate decisions against saved device traces.
- [The 3D cast](docs/cast.md) uses a [shared Metal pass](docs/cast-route.md) and a [local Blender pipeline](docs/cast-pipeline.md). Flutter requests a model and its pose. The normal game has no actor until a screen places one. Try **League → Settings → Look development controls → Layers → Camera → Snow gauge moves** for the [shared prop](docs/cast.md#playing-with-the-snow-gauge). The gallery at `/#polish` has a 60 fps comparison and the ten interactions. The earlier `/#cast` section shows the simulator sequence, original art alongside each pose, the turntable and both victory dances. Open `/#gauges` for five meters, `/#avatars` for eight character busts or `/#cities` for all [72 city objects](docs/city-objects.md) at 96, 44 and 28 pt. The [local build guide](docs/cast-pipeline.md#measured-size) describes packing and loading.
- [Rendering decision and spike](docs/rendering-route.md) · [Data rights, cadence and outage behavior](docs/data-sources.md) · [Game screen timings](docs/game-pacing.md) · [Earlier measurements and device procedure](docs/performance.md)
- [Flutter](lib/globe/) owns the draft, settings and weather status. On iOS, [the weather repository](lib/weather/) subscribes to [five public weather maps](docs/weather-delivery.md). Use `--dart-define=NOAA_FALLBACK=false` to verify server delivery without requesting those maps from NOAA. Swift and [Metal](assets/shaders/Earth.metal) own the display clock, haptics, projection, direct touch, streamed texture pages and shading. The channel carries discrete commands and new weather buffers. No scene data crosses it every frame.
- The [game shell](lib/main.dart) selects a league repository at launch. A build with backend configuration uses the [backend source](lib/game/backend/firebase_source.dart). The default build opens the bundled sample league. The globe matches both sources by [stable city ID](lib/globe/city.dart). The [City bars sample](docs/city-bars.md#which-observations) is built locally from reports through December 27, 2026. Run `npm run build:bars` to refresh it after the source reports change.
- The app ships [ASTC color and relief maps](docs/photographic-detail.md#texture-compression), a six-slot detail cache fed by local tiles, fonts and five weather samples. No asset build is needed to run it. To regenerate the surface on macOS, run `tool/build-textures.sh`. It fetches any missing originals and uses the Apple texture encoder in the Mac SDK. Large originals stay under the ignored `.cache/sources/`. [Credit and sample dates](docs/data-sources.md) are recorded separately.
- [Simulator media](docs/captures/) and [visual references](docs/reference/) are development material. Only the assets declared in [pubspec.yaml](pubspec.yaml) enter the Flutter bundle.

## Check the build

```sh
"$FLUTTER" --suppress-analytics analyze --no-pub
"$FLUTTER" --suppress-analytics test --no-pub
xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIM" -parallel-testing-enabled NO \
  -derivedDataPath "$PWD/build/ios/tests" CODE_SIGNING_ALLOWED=NO test
tool/measure-simulator.sh "$SIM" benchmark
tool/measure-simulator.sh "$SIM" bars
npm test
```

The [simulator scripts](tool/) expect an installed build. `tool/capture-simulator.sh "$SIM" 6 '24,-81,1' '2026-12-27T22:36:00Z' 3.19` captures a repeatable still. Stages 1–6 add the surface, lights, air, clouds, weather and post in order. The helper uses the bundled observations. Set `SIMCTL_CHILD_GLOBE_DISABLE=radar,lightning` or `SIMCTL_CHILD_GLOBE_ENABLE=wind` for individual effects. A normal launch resumes the current clock and live feeds. To include streamed imagery in a fixed capture, use `SIMCTL_CHILD_GLOBE_ENABLE=network`. Preserve the EOX credit on any image or recording that includes the streamed basemap. To repeat the metro run, use `tool/measure-device.sh "$DEVICE" metro` and `python3 tool/check-metro.py path/to/frames.csv`.

To recreate the globe tour, run `IDB_SOCKET=/path/to/companion.sock tool/record-simulator.py "$SIM"` using a Python environment with fb-idb and an existing local companion for the same portrait simulator. Append `bars` to record the City bars walkthrough. This writes the original QuickTime file and recorder PID to an ignored folder. It uses real UI gestures on the 402 × 874 point screen. The [camera study](docs/camera-motion.md) has its own reproducible route.

For a phone review, run `HOST=0.0.0.0 PORT=4317 npm start` from this folder on a trusted network. Open the Mac's LAN address and that port over the same Wi-Fi. The Node viewer reads full-size stills and seekable recordings from `~/orchestrate/fantasy-weather/media/` on the host Mac. To use a different copy, set `GLOBE_MEDIA` to the directory containing `bars.mp4`. Without the archive the viewer shows selected visuals from the checkout. Only the listed review images and films are served. It has no dependencies. `npm test` here checks the viewer, including its file allowlist and byte-range handling. The interactive globe runs in the iOS app.
