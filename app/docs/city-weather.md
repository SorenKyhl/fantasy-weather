# City weather

## Look study

**B is the recommended treatment.** The snow cap and the wet faces tie the weather to the scored city. A keeps the clearest view of a crowded draft but loses the contact between the bar and the weather. C has an unmistakable boundary. Its illuminated dome can cover a neighboring city at mid zoom.

| Treatment | At the cloud and ground | At the bar |
| --- | --- | --- |
| A | Wind-sheared curtain, flakes or rain, diffuse storm light | Unchanged |
| B | A plus rain impacts, expanding rings and a forked lightning channel | Wet reflections, a growing snow cap or a brief reflected flash |
| C | Curtain, flakes or rain seen through a lit hemisphere | Unchanged |

Three **separate historical observations** from the [NOAA Aviation Weather Center](https://aviationweather.gov/data/api/) drive the comparison. They were retrieved on 29 December 2026. The times below are observation times, which can precede an hourly report's nominal time.

| Airport and city | Observed UTC | Present weather | Wind from |
| --- | --- | --- | --- |
| KBGR · Bangor | 29 Dec 2026, 11:02 | Heavy rain and mist, `+RA BR` | 030° at 13 kt |
| KBUF · Buffalo | 25 Dec 2026, 20:54 | Heavy snow with blowing snow, `+SN BLSN` | 270° at 12 kt |
| KMSY · New Orleans | 23 Dec 2026, 05:33 | Overhead thunderstorm, heavy rain and mist, `+TSRA BR` | 120° at 5 kt |

The station supplies weather type, precipitation intensity and wind. The cloud shape, individual particles, roof depth, splashes, exact strike and its timing are illustrations. Radar and wide-area lightning are disabled during the comparison to isolate the local effects. The global cloud images and scores stay on the bundled sample. The bar height still represents the scoring period. It does not measure the current intensity.

All three versions have the same composition, light and seeds. The day and night skies use 24 May 2026 at 21:02 UTC and 05:18 UTC respectively. The sun in the films is fixed at 00:46 UTC. These are lighting tests. The three reports did not occur together. The still cameras are at 1.02×, 4.65× and 16×. At 16× the lens has reached 61.64° of the 62° tilt while keeping the full column in view. The camera can travel to 100×.

### Repeat the study

From `app/`, with an iOS simulator build already installed, use a directory outside the checkout for the pictures. The still exporter checks the Metal validation log, particle count, flash and settlement before accepting a frame. The three films follow the same tour. They run on the actual display clock so individual presentations can differ by a frame.

```sh
python3 tool/capture-city-weather.py "$SIM" "$OUT"
for style in A B C
do
  python3 tool/record-city-weather.py "$SIM" "$style" "$OUT"
done
```

This produces 54 JPEGs named `{A,B,C}-{rain,snow,lightning}-{orbit,mid,tilt}-{day,night}.jpg` and three silent films `A.mp4`, `B.mp4` and `C.mp4`, each under 12 seconds. The project media folder contains the original photographs and film excerpts with credits under `weather-refs/` and the comparison exports under `weather-study/`. Neither directory ships with the app.

## Rendering

[CityWeather.swift](../ios/Runner/CityWeather.swift) keeps a small envelope for each draft index. The selected city takes priority. With no selection, the active city nearest the viewport center can take focus on approach. The entry and exit thresholds differ to prevent oscillation. The camera and bars must settle before the local detail rises. Changing focus retracts the old snow and fades the old particles from their current weights.

[CityWeather.metal](../assets/shaders/CityWeather.metal) uses the same local east, north and up axes as the bar. The display unit shrinks with the bar through close zoom. The existing HDR pass draws the opaque columns and roof geometry into the planet depth buffer, followed by the transparent references, weather volume and instanced particles. A projected bounding rectangle limits the volume. The shaft ray stops at the opaque column or the sphere. Signed clearance to the glass and ground softens the last part of a particle's path.

One 128 × 96 × 48 R8 texture holds the cloud density. The asset worker builds it once. Cloud transport blends between coarser and finer samples on a common lattice. The shader evaluates each drop from its index, station seed, time and wind. Landing time drives the little crown of spray and the spreading wave. Snow drifts in a divergence-free flow with two scales of eddies. The storm uses a connected trunk and six forks. The first impact is followed by rapid exponential decay. A single feedback request is due 245 ms after impact and is canceled on interruption.

There is no particle state on the CPU, no animation timer in Flutter and no weather channel message per display frame. The [renderer](../ios/Runner/GlobeRenderer.swift) sends one 64-byte weather record per visible bar. A focused cell uses at most 900 rain streaks or 520 flakes. A warm device first fades down the number of seeds, then drops the close layer. Reduce Motion keeps stationary cloud and shaft geometry with no moving particles, lightning or thunder.

## Measurement

The [measurement tool](../tool/measure-city-weather.py) uses the same installed build for all three routes. Use an explicit target. Each measured run writes JSON and a compressed per-frame CSV. `--read` recomputes the summary from those traces without accessing a simulator or device.

```sh
python3 tool/measure-city-weather.py --simulator "$SIM" "$OUT/simulator"
python3 tool/measure-city-weather.py --device "$DEVICE_ID" "$OUT/phone"
python3 tool/measure-city-weather.py --read "$OUT/phone"
```

- `comparison` runs for 18 seconds under an opaque cover. Each of the 18 weather, light and pose combinations gets one second. It holds time fixed, including peak lightning. The three reports are active, with close detail only at the target. Eight-frame groups have off controls at both ends and a mirrored order of A, B and C. The inner order rotates. The two observations of each treatment are averaged, then the average of the controls is subtracted. A group crossing a view, thermal, quality or refresh transition is discarded.
- `off` and `B` are separate 16-second visible routes. They use the same flights, bar changes, camera and light. The traces include submitted and presented times, GPU duration, requested refresh rate, thermal state, number of cells and particles, flash strength and haptic requests. At 120 Hz the complete frame budget is 8.33 ms.

### Isolated Mac measurement

An Apple M3 Ultra drew the bar and weather pass at 1179 × 2556 with the real shaders and sample score data, on a cleared HDR and depth target. It excluded Earth shading, post-processing, presentation and Flutter. Each command buffer repeated the pass eight times. There were 18 mirrored groups per view in each direction, 648 groups total after warm-up. Values are median additional GPU milliseconds over bars alone with one active observation.

| Views | A | B | C |
| --- | ---: | ---: | ---: |
| Orbit | 0.059 | 0.059 | 0.038 |
| Mid | 0.219 | 0.219 | 0.171 |
| Full tilt | 0.250 | 0.250 | 0.209 |
| All | 0.218 | 0.218 | 0.171 |
| All, three active observations | 0.227 | 0.229 | 0.179 |

The single-target A and B timings agree within measurement variation. C rejects rays outside the dome early. These results are only a comparison on the Mac. Mobile bandwidth, compositing and thermal behavior must be measured separately.

### iOS Simulator

The iPhone 18 Pro simulator on iOS 27.2 ran at 1206 × 2622, 60 Hz, nominal thermal state. No presentation timestamps are available. These are measured draw intervals and the simulator's command-buffer GPU timestamps.

| Study route | Submitted | Draw p50 / p99 ms | GPU p50 / p95 ms | Late submissions |
| --- | ---: | ---: | ---: | ---: |
| Off | 960 / 960 | 16.670 / 17.617 | 0.237 / 0.334 | 0 |
| B | 960 / 960 | 16.667 / 17.621 | 0.245 / 0.346 | 0 |

The visible B tour reached 900 streaks. Its only impact was at 10.945 s, followed by one thunder request 249.48 ms later. The simulator cannot verify how the haptic feels.

The masked run submitted 1,080 frames, 270 per treatment. Across 126 complete matched groups the median GPU deltas in ms were −0.00175 (A), +0.002 (B) and −0.001 (C). The central halves of the three distributions spanned −0.017…+0.019, −0.014…+0.020 and −0.023…+0.016 ms. The variation swamps the differences. Negative values do not establish a speedup. The archived traces and summary are under `media/globe/weather/study/simulator/`.

### iPhone

**Pending a physical-device run.** No 120 Hz claim for this change yet.

| Route | Thermal state and requested Hz | Presented frames and fps | Presentation p50 / p99 ms | GPU p50 / p95 ms |
| --- | --- | --- | --- | --- |
| Off | Pending | — | — | — |
| B | Pending | — | — | — |

| Paired incremental GPU ms | A | B | C |
| --- | ---: | ---: | ---: |
| All views | — | — | — |
| Full tilt | — | — | — |
