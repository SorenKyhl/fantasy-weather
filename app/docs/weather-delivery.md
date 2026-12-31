# Weather maps on iOS

The [server contract](../../backend/docs/weather-maps.md) defines five public documents in `weather_maps`. A Firebase-enabled iOS build starts one [collection listener](../lib/weather/manifest.dart) for the foreground globe. The server checks NOAA once for everyone. The app needs neither a league nor a selected city to load the maps. Wind waits until the player turns it on. Airport reports, night lights and zoom imagery keep their [existing sources](data-sources.md).

## What triggers a download

- The [repository](../lib/weather/repository.dart) loads the most recent usable cache entry or starts with the dated sample. A missing document in Firestore's initial cache snapshot gets up to ten seconds for a server answer.
- An observation newer than the displayed one, or the first usable observation over a bundled sample, can start a transfer. Duplicate snapshots, failure annotations, older observations and the one-minute freshness check do not fetch an already accepted picture. During a transfer the app queues just the latest change to that layer. It discards superseded downloads before decoding.
- The app verifies contract version, encoding, grid, bounds, cadence, age, MIME type and object name. An unknown version leaves the last map in place. [URLSession](../ios/Runner/WeatherTransport.swift) accepts only the named dev bucket for these pictures. A simulator build against the emulators accepts the specified loopback API. No redirects or tokens. The transfer is capped at the advertised size, at most 4 MiB. The app checks the exact byte count and SHA-256 before handing data to the decoder.
- The [native map channel](globe-channel.md#flutter-to-native) replaces the texture after successful decoding. It preserves the radar encoding across GPU recovery. The server applies the MRMS palette once. iOS copies the prepared grayscale values directly into R8 and builds the same mip chain. The other four decoders are unchanged.
- Each accepted picture is atomically cached with a digest prefix and the observation time as its modification date. The filename includes the layer and encoding, separate from direct NOAA originals. The simulator keeps emulator fixtures in a separate directory. An expired map is marked saved. A corrupt file falls back to another usable entry or the bundle.
- The listener stops when the app leaves the foreground. On resume it subscribes again. A terminal error can retry on the next foreground minute. The app reports an outage once per affected layer until the server answers again.

## Rollout switch

`NOAA_FALLBACK` defaults to `true`. Missing, stale or unusable server data can use the original direct NOAA client on its [per-layer cadence](data-sources.md#weather-the-app-actually-requests). A working subscription has no direct NOAA polls for these five layers. A build without Firebase still has the direct route. The emulator never falls back to real NOAA maps.

Add `--dart-define=NOAA_FALLBACK=false` to a dev simulator build to exercise only shared maps, disk and the bundle. Use the normal `test/game/tool/dev-defines.sh` with the local plist as its only argument. For a fixture run use `--dart-define=BACKEND_EMULATOR=127.0.0.1` instead of the dev settings. The switch covers the five maps only. In particular it does not disable METARs or terrain tiles.

## Verification on 31 December 2026

The iPhone 18 Pro simulator ran the Flutter controller, Firestore listener, native iOS transport and Metal view. A debug harness counted the outgoing `get` calls and the replies to `map`. It enabled wind after the initial load and paused and resumed the listener. All transfers used the platform transport. Direct map fallback was off. No sign-in, league writes or physical phone were involved.

| Layer | Dev observation in UTC at 15:57 | Dev bytes | Emulator fixture bytes |
| --- | --- | ---: | ---: |
| Global IR | 15:00:00 | 549,013 | 598,310 |
| Regional GOES | 15:43:00 | 526,361 | 496,720 |
| MRMS | 15:51:50 | 39,620 | 45,564 |
| Lightning density | 15:30:00 | 12,157 | 13,942 |
| GFS wind | 15:00:00 | 157,446 | 157,585 |

The first four maps each transferred once. Wind made its first request on enable. The native renderer accepted all five dev maps. A pause and resume caused zero extra transfers.

At 16:00 UTC the open app received three updates. Radar advanced to 15:58:02 (39,793 bytes), GOES to 15:53 (528,851 bytes) and lightning to 15:45 (12,384 bytes). Global IR and wind retained their original digests and made no requests. After a relaunch the app restored all five maps with **zero picture downloads**, including after another pause and resume.

The shared emulator initially labeled the 27 December wind fixture with the server clock. The grid decoder refused it and left the bundled field in place. Once backend revision `938ebbc` published the file’s actual valid time (27 December, 18:00 UTC), the running listener recovered wind alone. A clean run against Firestore on 8188 and the file service on 8090 then transferred all five once, 1,312,121 bytes total. All five appeared as saved, with zero new transfers on relaunch.

A separate dev run kept the default fallback enabled. The 16:05 UTC job changed only MRMS. The app fetched the new 39,725-byte radar image and made no direct NOAA map request. Replacing the native view under a running controller also restored all five textures with zero extra downloads. If an upload completes during a pause, Flutter reports its timestamp once on resume.

The bundled NOAA radar original was 363,402 bytes. The server sample was 45,564 bytes, with zero differences across 2,097,152 intensity values and 95,452 nonzero pixels. Both the server test and iOS test pin the plane's [SHA-256](../../backend/docs/weather-maps.md#r8_png-for-radar).

The [local evidence folder](captures/README.md#media-folder) under `media/globe/weather-maps/` holds the simulator trace, cache sizes and digest prefixes before and after the live change, and a still. A wind enable first installs the bundled grid, then the verified forecast. These two native accepts represent a single network request on cold start and none on relaunch.

Run `flutter test test/weather_test.dart test/wind_test.dart` for subscription, race, corruption, fallback and cache checks. The native `WeatherTransportTests` exercise the allowed addresses, transfer limits and intensity plane on the simulator.
