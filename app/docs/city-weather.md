# City weather

## Try it

Select a city with a current report, or bring it near the middle of the screen and zoom in. A quiet city stays clear even if its score records a wet or snowy week. **Layers → Weather → City weather** toggles the effect independently of the radar and Recent lightning maps. The switch labels the measured intensity and the illustrated drops, flakes and bolts.

For a repeatable demonstration, long-press the league mark on **This week** and choose **Look development controls**. In **Layers → Weather** choose **Storm replay**, then close Layers. Tap Bangor, Buffalo or New Orleans on the globe, or open the city list. Use Snow in Buffalo to compare the accumulation on its roof with the weekly result. The replay banner stays visible while exploring. **Latest** or **Back to the game** returns to [current station data](data-sources.md#weather-at-the-bar).

## Look study

**B is the selected treatment.** Snow on the bar roof and wet reflections make the weather follow the city as the globe turns. Other active bars only draw A’s distant curtain. The lit dome in C could cover its neighbors and has been removed. At orbit the cloud above each bar has also gone. Low curtains pick up the coverage and drift of the globe’s infrared cloud deck. Only the selected or nearest active city grows a raised volume as the lens approaches.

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

From `app/`, with an iOS simulator build already installed, use a directory outside the checkout for the pictures. The still exporter checks the Metal validation log, particle count, flash and settlement before accepting a frame. The films follow the same tour. They run on the actual display clock so individual presentations can differ by a frame.

```sh
python3 tool/capture-city-weather.py "$SIM" "$OUT"
for style in A B
do
  python3 tool/record-city-weather.py "$SIM" "$style" "$OUT"
done
```

The original three-way comparison at `8b27571` also supported C. The [media folder](captures/README.md#media-folder) contains the 54 JPEGs and three silent films under `weather-study/` and the source photos and clips with credits under `weather-refs/`. Neither directory ships with the app. To export only the chosen finish, add `--variant B` to the still command. Add `--still` for the reduced-motion path.

## Rendering

[CityWeather.swift](../ios/Runner/CityWeather.swift) keeps a small envelope for each draft index. The selected city takes priority. With no selection, the active city nearest the viewport center can take focus on approach. The entry and exit thresholds differ to prevent oscillation. The camera and bars must settle before the local detail rises. Changing focus retracts the old snow and fades the old particles from their current weights.

[CityWeather.metal](../assets/shaders/CityWeather.metal) uses the same local east, north and up axes as the bar. The display unit shrinks with the bar through close zoom. The existing HDR pass draws the opaque columns and roof geometry into the planet depth buffer, followed by the transparent references, weather volume and instanced particles. A projected bounding rectangle limits the volume. The shaft ray stops at the opaque column or the sphere. Signed clearance to the glass and ground softens the last part of a particle's path.

One 128 × 96 × 48 R8 texture holds the cloud density. The asset worker builds it once. The sunlit volume uses 20 density and shadow samples along each ray. Up to four projected 256 × 192 regions share one preallocated RGBA16F texture. Usually just one is needed. The extra space lets outgoing and incoming clouds overlap without reusing each other’s light. At orbit or without a focused subject the pass does no work. The curtain, depth and individual drops still draw at the display resolution. The shader evaluates each drop from its index, station seed, time and wind. Landing time drives the little crown of spray and the spreading wave. Snow drifts in a divergence-free flow with two scales of eddies. The storm uses a connected trunk and six forks. The first impact is followed by rapid exponential decay. A single feedback request is due 245 ms after impact and is canceled on interruption.

There is no particle state on the CPU, no animation timer in Flutter and no weather channel message per display frame. The [renderer](../ios/Runner/GlobeRenderer.swift) sends one 64-byte weather record per visible bar. A focused cell uses at most 900 rain streaks or 520 flakes. A warm device first fades down the number of seeds, then drops the close layer. Reduce Motion keeps stationary cloud and shaft geometry with no moving particles, lightning or thunder.

## Measurement

The [measurement tool](../tool/measure-city-weather.py) uses the same installed build for all five routes. Use an explicit target. Each measured run writes JSON and a compressed per-frame CSV. `--read` recomputes the summary from those traces without accessing a simulator or device.

```sh
python3 tool/measure-city-weather.py --simulator "$SIM" "$OUT/simulator"
python3 tool/measure-city-weather.py --device "$DEVICE_ID" "$OUT/phone"
python3 tool/measure-city-weather.py --read "$OUT/phone"
```

- `views-off` and `views-B` give each of the 18 combinations one second of animation. The pose changes are cuts. Per-view intervals stay inside one pose. The full-route totals include every boundary. All three reports are loaded and only the current subject can use near detail.
- `comparison` runs for 18 seconds under an opaque cover. Each of the 18 weather, light and pose combinations gets one second. It holds time fixed, including peak lightning. The three reports are active, with close detail only at the target. Six-frame groups have off controls at both ends and a mirrored order of A and B. The inner order rotates. The two observations of each treatment are averaged, then the average of the controls is subtracted. A group crossing a view, thermal, quality or refresh transition is discarded.
- `off` and `B` are separate 16-second visible routes. They use the same flights, bar changes, camera and light. The traces include submitted and presented times, GPU duration, requested refresh rate, thermal state, number of cells and particles, flash strength and haptic requests. At 120 Hz the complete frame budget is 8.33 ms.

### Original three-way comparison on Mac

An Apple M3 Ultra drew the bar and weather pass at 1179 × 2556 with the real shaders and sample score data, on a cleared HDR and depth target. It excluded Earth shading, post-processing, presentation and Flutter. Each command buffer repeated the pass eight times. There were 18 mirrored groups per view in each direction, 648 groups total after warm-up. Values are median additional GPU milliseconds over bars alone with one active observation.

| Views | A | B | C |
| --- | ---: | ---: | ---: |
| Orbit | 0.059 | 0.059 | 0.038 |
| Mid | 0.219 | 0.219 | 0.171 |
| Full tilt | 0.250 | 0.250 | 0.209 |
| All | 0.218 | 0.218 | 0.171 |
| All, three active observations | 0.227 | 0.229 | 0.179 |

The single-target A and B timings agree within measurement variation. C rejects rays outside the dome early. The iPhone measurements below include the full scene and presentation.

### Original three-way comparison in iOS Simulator

The iPhone 18 Pro simulator on iOS 27.2 ran at 1206 × 2622, 60 Hz, nominal thermal state. No presentation timestamps are available. These are measured draw intervals and the simulator's command-buffer GPU timestamps.

| Study route | Submitted | Draw p50 / p99 ms | GPU p50 / p95 ms | Late submissions |
| --- | ---: | ---: | ---: | ---: |
| Off | 960 / 960 | 16.670 / 17.617 | 0.237 / 0.334 | 0 |
| B | 960 / 960 | 16.667 / 17.621 | 0.245 / 0.346 | 0 |

The visible B tour reached 900 streaks. Its only impact was at 10.945 s, followed by one thunder request 249.48 ms later. The simulator cannot verify how the haptic feels.

The masked run submitted 1,080 frames, 270 per treatment. Across 126 complete matched groups the median GPU deltas in ms were −0.00175 (A), +0.002 (B) and −0.001 (C). The central halves of the three distributions spanned −0.017…+0.019, −0.014…+0.020 and −0.023…+0.016 ms. The variation swamps the differences. Negative values do not establish a speedup. The archived traces and summary are under `media/globe/weather/study/simulator/`.


### Final simulator verification

The [local gallery](captures/README.md#city-weather) has the chosen recording and the stills. The 11.63 s film approaches Bangor, crosses from its curtain into individual drops, interrupts Buffalo's growing snow cap with a flight to New Orleans, catches the lightning and returns to orbit. All 18 stills use the final B cloud and bar shaders. The raised cloud fades away at orbit. The line of falling water stays on the globe.

On build `9a7aa96`, a UIKit pan over the game rotated the view. Tapping Bangor opened the card with the current light drizzle observation (KBGR at 20:41 UTC). Back restored the panned camera. The replay switch and the independent City weather switch were tested on the same renderer. Disabling the effect cleared Buffalo's roof, flakes and curtain without changing its bar or the score. Leaving the controls returned New Orleans to its current conditions. The camera in the controls uses its own offset so the hidden game sheet cannot push a storm behind the top buttons.

With **Settings → Accessibility → Motion → Reduce Motion** on in iOS Simulator, the same three close night views each recorded **zero particles and zero flash**, including the instant that normally strikes. The soft column and snow cap remained. The setting took effect on resuming the app and was restored to off. The simulator on `92c1392` submitted 1,080 / 1,080 draws in each 18-view run at nominal temperature. In the visible tours the off run had 955 submissions and a 95.209 ms maximum draw interval. B had 960 and a 17.734 ms maximum. Its thunder request landed 250.485 ms after impact. Simulator draw timings do not establish iPhone presentation speed.

## iPhone 15 Pro

**The hot phone missed the motion budget.** The latest short measurements used development-signed Release `92c1392`, iOS 27.2.1, 1179 × 2556, Automatic, Low Power Mode off, while charging from an empty battery. The later installed `9a7aa96` adds the updated game sheet and draft behavior. Metal, weather, the camera and the sample routes are identical. The measurements below isolate the globe in the app's test launch. They exclude an interactive game sheet.

| Route | Thermal state | Request | Presentations | fps | Display p50 / p95 / max, ms | GPU p50 / p95, ms | Late submissions |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 18 views off | fair | 120 Hz | 2,158 | 119.920 | 8.335 / 8.335 / 12.503 | 6.028 / 6.909 | 0 |
| 18 views B | fair | 120 Hz | 2,156 | 119.753 | 8.335 / 8.335 / 16.670 | 5.968 / 6.884 | 0 |
| Matched GPU comparison | fair → serious | 120 → 60 Hz | 1,752 | 97.303 | 8.335 / 16.670 / 16.670 | See paired costs below | 0 |
| Moving off | serious | 60 Hz | 952 | 59.487 | 16.670 / 20.838 / 29.173 | 7.614 / 12.824 | 6 |
| Moving B, curtains only | serious | 60 Hz | 736 | 45.964 | 20.838 / 29.173 / 33.340 | 14.701 / 16.029 | 159 |

The phone stayed at fair in both 18-view passes. B cut the seeds to 35%, then faded out the close layer after six seconds of pressure including warm-up. The last particles appeared at 4.905 s of the measured views. The lightning views therefore show only the far curtain. The comparison changed to serious and requested 60 Hz at 11.199 s. Median additional GPU times against matched off frames were A +0.189 ms and B +0.198 ms in 201 fair groups, A +0.023 ms and B +0.101 ms in 62 serious groups. These costs describe the adaptive mix of detail in those frames.

Both moving runs started serious. In that state the close detail starts fading after 0.35 s. Every measured B draw had two or three active curtains, with no particles, flash or thunder. There were 293 intervals over 25 ms on B versus eight off. The visible runs were consecutive and the phone was charging. The large difference in whole-frame time is not an isolated shader cost. **The latest build still needs a nominal-temperature measurement of full-detail weather on hardware.**

### Views while charging

Each row covers one second. The two counts are actual presentations. Display intervals use only adjacent presentations inside that view. GPU time covers the entire globe. Peak flash is a normalized intensity from 0 to 1. The three cities and camera magnifications are listed in the look study.

| Report · light | Camera | Thermal state · request | Presented off / on | Display p95 off / on, ms | GPU p50 off / on, ms | GPU p95 off / on, ms | Peak particles / flash |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| rain · day | orbit | fair · 120 Hz | 120 / 120 | 8.336 / 8.336 | 6.129 / 5.561 | 6.640 / 6.933 | 0 / 0 |
| rain · day | mid | fair · 120 Hz | 120 / 119 | 8.336 / 8.336 | 6.197 / 6.188 | 6.916 / 6.914 | 186 / 0 |
| rain · day | tilt | fair · 120 Hz | 120 / 120 | 8.336 / 8.336 | 5.893 / 5.918 | 6.880 / 6.737 | 315 / 0 |
| snow · day | orbit | fair · 120 Hz | 120 / 120 | 8.336 / 8.336 | 6.386 / 6.120 | 6.731 / 6.914 | 0 / 0 |
| snow · day | mid | fair · 120 Hz | 120 / 119 | 8.336 / 8.336 | 5.835 / 5.408 | 6.811 / 6.917 | 108 / 0 |
| snow · day | tilt | fair · 120 Hz | 120 / 120 | 8.336 / 8.336 | 6.027 / 5.973 | 6.789 / 6.731 | 0 / 0 |
| lightning · day | orbit | fair · 120 Hz | 120 / 120 | 8.336 / 8.336 | 6.253 / 6.065 | 6.780 / 6.848 | 0 / 0 |
| lightning · day | mid | fair · 120 Hz | 120 / 120 | 8.336 / 8.336 | 5.936 / 6.055 | 7.007 / 7.023 | 0 / 0 |
| lightning · day | tilt | fair · 120 Hz | 120 / 118 | 8.336 / 8.336 | 5.963 / 6.047 | 6.889 / 6.821 | 0 / 0 |
| rain · night | orbit | fair · 120 Hz | 120 / 120 | 8.336 / 8.336 | 5.607 / 5.825 | 6.880 / 6.898 | 0 / 0 |
| rain · night | mid | fair · 120 Hz | 119 / 120 | 8.336 / 8.336 | 6.139 / 5.893 | 7.010 / 6.963 | 0 / 0 |
| rain · night | tilt | fair · 120 Hz | 120 / 120 | 8.336 / 8.336 | 5.610 / 6.223 | 6.937 / 6.758 | 0 / 0 |
| snow · night | orbit | fair · 120 Hz | 120 / 120 | 8.336 / 8.336 | 5.995 / 6.184 | 6.873 / 6.848 | 0 / 0 |
| snow · night | mid | fair · 120 Hz | 120 / 120 | 8.336 / 8.336 | 5.478 / 5.643 | 6.929 / 7.081 | 0 / 0 |
| snow · night | tilt | fair · 120 Hz | 120 / 120 | 8.336 / 8.336 | 6.095 / 5.859 | 6.895 / 6.777 | 0 / 0 |
| lightning · night | orbit | fair · 120 Hz | 120 / 120 | 8.336 / 8.336 | 6.317 / 5.896 | 7.004 / 6.911 | 0 / 0 |
| lightning · night | mid | fair · 120 Hz | 119 / 120 | 8.336 / 8.336 | 5.803 / 5.979 | 6.964 / 6.689 | 0 / 0 |
| lightning · night | tilt | fair · 120 Hz | 120 / 120 | 8.336 / 8.336 | 6.048 / 6.029 | 6.928 / 6.830 | 0 / 0 |

### Earlier full-detail run

Before the projected light optimization, `c4b025b` ran at nominal temperature, with the same device, operating system and 120 Hz request. All six lightning views flashed. Frame cuts on that earlier revision could miss the exact peak of a strike. The latest view route samples it explicitly when close detail is available.

| Route | Thermal state | Request | Presentations | fps | Display p50 / p95 / max, ms | GPU p50 / p95, ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 18 views off | nominal | 120 Hz | 2,150 | 119.475 | 8.335 / 8.335 / 20.838 | 6.105 / 6.910 |
| 18 views B | nominal | 120 Hz | 2,135 | 118.586 | 8.335 / 8.335 / 16.670 | 6.277 / 7.644 |
| Moving off | nominal | 120 Hz | 1,905 | 119.099 | 8.335 / 8.335 / 16.670 | 6.304 / 8.895 |
| Moving B | nominal | 120 Hz | 1,843 | 115.221 | 8.335 / 12.503 / 29.173 | 6.637 / 14.676 |

The moving B tour hit a peak of 900 streaks and one impact at 10.934745 s. The single feedback request followed 250.049 ms later. This measures scheduling, not human perception. The masked comparison had 300 complete groups at nominal temperature. B cost an additional 0.164 ms at orbit, 1.060 ms at mid zoom and 2.069 ms at full tilt. A cost 0.185, 1.071 and 2.093 ms respectively. The cost at tilt led to projecting light into the smaller texture. Comparing matched simulator frames at 16× before and after that change, the 99th percentile difference was two code values out of 255 in each of the three daytime scenes.

| Report · light | Camera | Thermal state · request | Presented off / on | Display p95 off / on, ms | GPU p50 off / on, ms | GPU p95 off / on, ms | Peak particles / flash |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| rain · day | orbit | nominal · 120 Hz | 120 / 120 | 8.336 / 8.336 | 6.105 / 6.351 | 6.834 / 6.419 | 0 / 0 |
| rain · day | mid | nominal · 120 Hz | 119 / 100 | 8.336 / 12.503 | 5.976 / 11.589 | 6.791 / 19.843 | 532 / 0 |
| rain · day | tilt | nominal · 120 Hz | 120 / 120 | 8.336 / 8.336 | 6.251 / 7.042 | 6.776 / 7.826 | 900 / 0 |
| snow · day | orbit | nominal · 120 Hz | 119 / 120 | 8.336 / 8.336 | 5.735 / 5.071 | 6.898 / 6.667 | 0 / 0 |
| snow · day | mid | nominal · 120 Hz | 119 / 119 | 8.336 / 8.336 | 5.932 / 5.917 | 6.811 / 6.815 | 307 / 0 |
| snow · day | tilt | nominal · 120 Hz | 120 / 120 | 8.336 / 8.336 | 6.274 / 6.422 | 6.794 / 6.624 | 520 / 0 |
| lightning · day | orbit | nominal · 120 Hz | 120 / 120 | 8.336 / 8.335 | 6.224 / 5.955 | 6.854 / 6.824 | 0 / 0.696 |
| lightning · day | mid | nominal · 120 Hz | 120 / 119 | 8.336 / 8.336 | 5.774 / 6.004 | 6.920 / 6.675 | 532 / 0.695 |
| lightning · day | tilt | nominal · 120 Hz | 120 / 120 | 8.336 / 8.336 | 5.973 / 6.795 | 6.583 / 7.025 | 900 / 0.693 |
| rain · night | orbit | nominal · 120 Hz | 120 / 120 | 8.336 / 8.336 | 6.059 / 6.055 | 7.003 / 6.776 | 0 / 0 |
| rain · night | mid | nominal · 120 Hz | 115 / 119 | 9.794 / 8.336 | 4.625 / 5.944 | 13.492 / 6.772 | 532 / 0 |
| rain · night | tilt | nominal · 120 Hz | 120 / 120 | 8.336 / 8.336 | 6.004 / 6.256 | 6.894 / 6.404 | 900 / 0 |
| snow · night | orbit | nominal · 120 Hz | 120 / 120 | 8.336 / 8.336 | 6.304 / 6.067 | 6.857 / 6.765 | 0 / 0 |
| snow · night | mid | nominal · 120 Hz | 119 / 119 | 8.336 / 8.336 | 5.751 / 6.140 | 6.870 / 6.721 | 307 / 0 |
| snow · night | tilt | nominal · 120 Hz | 120 / 120 | 8.336 / 8.336 | 6.090 / 6.271 | 6.795 / 6.470 | 520 / 0 |
| lightning · night | orbit | nominal · 120 Hz | 120 / 120 | 8.336 / 8.336 | 6.096 / 6.176 | 6.892 / 6.762 | 0 / 0.683 |
| lightning · night | mid | nominal · 120 Hz | 120 / 119 | 8.336 / 8.336 | 5.954 / 5.901 | 6.942 / 6.798 | 532 / 0.682 |
| lightning · night | tilt | nominal · 120 Hz | 119 / 120 | 8.336 / 8.336 | 6.225 / 6.319 | 6.959 / 6.492 | 900 / 0.680 |

### Check the evidence

[Charging run](captures/iphone-city/92c1392/) · [Earlier nominal run](captures/iphone-city/c4b025b/). Each contains the compressed original JSON and per-frame CSV. Both were read back and checked. The 18-view screen intervals in the tables use microsecond timestamps. The overall frame statistics use the device report. Rounding can differ by 0.001 ms. For each set, reproduce the summaries offline from `app/`.

```sh
python3 tool/measure-city-weather.py --read --allow-curtains docs/captures/iphone-city/92c1392
python3 tool/measure-city-weather.py --read docs/captures/iphone-city/c4b025b
```

The default checker rejected the hot flight because it contained no particles. The explicit read option accepts only a physical trace that started and remained serious or critical, with active cells, zero particles and no flash or thunder. It marks the route as curtain-only. It never changes the app or its inputs.
