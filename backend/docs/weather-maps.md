# Weather maps: the contract between the server and the apps

The server fetches each NOAA map once, stores the picture in Cloud Storage, and writes one Firestore document per layer. The app listens to those documents and downloads a picture only when a document names a new one. No phone asks NOAA for these five layers any more. Night-light and satellite tiles stay as they are (fetched by the app).

Status: version 1, accepted by lane globe (December 31). All five layers are built.

## The manifest: `weather_maps/{layer}`

Document ids: `radar`, `goes`, `clouds`, `lightning`, `wind`. Read: anyone, no sign-in (like `app_config`). Write: the server only. Listen to the whole collection with one listener.

A document changes only when a new picture is stored, or when the feed starts or stops failing. A check that finds nothing new writes nothing.

| Field | Type | |
|---|---|---|
| `version` | number | The version of this contract for the layer's `encoding`. Now 1. An app that does not know the version keeps what it has. |
| `layer` | string | The document id. |
| `encoding` | string | What the bytes are: see the table below. A change of encoding is a new value here, never the same name with other bytes. |
| `url` | string | HTTPS, public, no token. The name never repeats and the content never changes (`Cache-Control: public, max-age=31536000, immutable`). See "Object names" below. |
| `sha256` | string | Hex, of the downloaded bytes. |
| `bytes` | number | Size of the download. |
| `content_type` | string | `image/png`, `image/jpeg` or `application/octet-stream`. |
| `width`, `height` | number | Of the picture or grid. |
| `bbox` | array of 4 numbers | West, south, east, north, degrees (CRS:84). North is at the top. |
| `observed_at` | timestamp | The time of the weather in the picture. Not the download time. For wind: the forecast's valid time, read from the GRIB file itself (reference time + lead), so it always agrees with the file. |
| `written_at` | timestamp | When the server stored it. |
| `refresh_s` | number | How often the server looks for a newer one. |
| `max_age_s` | number | Past `observed_at` + this, the app shows the picture as saved, not current (the same limits as before). |
| `last_error` | string or null | Set while the feed fails. All fields above still describe the last good picture. |
| `failing_since` | timestamp or null | When the failing started. |
| `path`, `previous_path` | string | For the server (which stored objects to delete). Ignore. |

The app's rules stay: download only when `observed_at` is newer than what it has (or it has only a bundled sample); check `sha256` and `bytes`; on any failure keep the picture on screen; the cached file is keyed by `encoding`, so an old cached NOAA original is never read as a ready picture. The server keeps the current object and the one before it, so a download that starts just before a change still ends.

## Object names

Dev: `https://storage.googleapis.com/fantasy-snowfall-dev-weather-maps/<layer>/<observed>-<hash8>.<ext>`, for example `.../radar/20261231t150558z-3fa9c1d2.png`.

- `<layer>` is the document id. `<observed>` is `observed_at` in UTC as `YYYYMMDD` `t` `HHMMSS` `z`, with no punctuation and nothing escaped. `<hash8>` is the first 8 hex digits of `sha256`. `<ext>` is `png`, `jpg` or `grib2`.
- Every name matches `^[a-z0-9-]+\.(png|jpg|grib2)$`: lower case letters, digits, hyphen and one dot. No `%`, no upper case, no further folder.
- The emulator uses the same path after its prefix: `http://127.0.0.1:8090/weather-maps/files/<layer>/<observed>-<hash8>.<ext>`. Only the part before `<layer>/` differs.
- Take the name from `url`; do not build it. The pattern is for the app's allow-list.

## The layers

| Layer | `encoding` | Bytes (examples) | Size, bounds | Server looks every | `max_age_s` |
|---|---|---|---|---|---|
| `radar` | `r8_png`: 8-bit grayscale PNG, one channel, no palette, alpha, gamma or ICC. Each byte is the intensity the renderer uses. | 38–46 KB (NOAA's file: 290–360 KB) | 2048 × 1024, -130,20,-60,55 | 5 min | 1500 |
| `goes` | `wms_jpeg`: NOAA's JPEG, unchanged | 500–540 KB | 4096 × 2048, -135,11,-57,50 | 10 min | 2700 |
| `clouds` | `wms_jpeg`: NOAA's JPEG, unchanged | 580–600 KB | 4096 × 2048, world | 60 min | 21600 |
| `lightning` | `wms_png`: NOAA's PNG, unchanged | 12–14 KB | 2048 × 1024, world | 15 min | 3600 |
| `wind` | `grib2`: NOAA's filtered GRIB2 (U and V at 10 m), unchanged | 157 KB | 360 × 181, world | 180 min | 21600 |

The unchanged layers are the exact bodies of the requests in `inbox-backend/globe-feeds.md`, so the app's decoders work as they are; only where the bytes come from changes.

### `r8_png` for radar

The server does the app's palette pass, bit for bit: decode NOAA's PNG to RGBA8 with premultiplied alpha; where alpha > 160, take the nearest of the 20 colours of `WeatherMaps.reflectivity` (least squared RGB distance, the first on a tie) and write `floor(clamp((5 × index − 27) / 47, 0, 1) × 255)`; elsewhere 0. Values by index: 0, 0, 0, 0, 0, 0, 16, 43, 70, 97, 124, 151, 179, 206, 233, 255, 255, 255, 255, 255. Rows north first.

The test that holds both sides to it: from `app/assets/weather/radar.png` the server's R8 bytes have 95,452 nonzero of 2,097,152 and SHA-256 `48cf39de6ceec1f4d1bb3b2b468820d4fecc421047e4246e95146473b0b8b760` (lane globe's numbers from the iOS code; `spec/unit/weather-maps.spec.ts` holds the server to them). The app decodes the PNG as literal bytes, skips its palette pass, and builds mips.

## The server run

Cloud Scheduler `fs-weather-maps-dev` calls `POST /internal/weather-maps` on fs-api every 5 minutes (OIDC, like ingest). A layer is due on its own interval, and at once when it has no picture or its last try failed. Per layer: read NOAA's newest observation time; if it is newer, fetch, check (format, size), convert, store, write the manifest. Every run leaves the event and log line `server.weather_maps.completed` (layers due, written, unchanged, failed, bytes); every layer a line `weather_maps.layer.read`; every failure `weather_maps.layer.failed` with a ref.

## Emulator

`make dev` serves the app's own bundled samples at their sample times through the same manifest; `url` then points at the local API (`http://127.0.0.1:8090/weather-maps/files/...`).

## Hosts and cost

The app needs one new host for downloads: `storage.googleapis.com`. Rough cost (estimate): cents a month in dev; about 10 USD a month per 1,000 daily players, nearly all of it download traffic.
