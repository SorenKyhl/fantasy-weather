# Scoring module

Turns real weekly weather into fantasy points. It's separate from league rules
(`league.js`) and the UI so scoring can change without touching either. It has no
dependencies and runs in the browser and Node.

| File | Edit it to |
| --- | --- |
| `config.js` | Change defaults and toggles: method per position, dry weeks, snow slots, eligibility, caps, baseline seasons |
| `positions.js` | Add or change a position: which observation counts, its season, which methods it allows |
| `methods.js` | Add or change a formula |
| `index.js` | Change how baselines are built and the `createScorer` API |
| `backtest.js` | Compare methods on held-out seasons from the command line |

Data comes from `public/data/weather-weekly.json`. That file holds weekly observations
for 72 cities since July 2006, from NOAA GHCN-Daily, and `scripts/export_app_data.py`
builds it. `null` means no complete report, and **is never scored as zero**.

## Use

```js
import {createScorer, loadHistory} from './scoring/index.js'

const scorer = createScorer(await loadHistory(), {
  methods: {snow: 'percentile'},   // any toggle in config.js
  dryWeeks: 'penalty',
})

scorer.positions                 // active positions with label, unit, months, method
scorer.eligible('Atlanta', 'snow')  // {ok, reason}
scorer.score('San Antonio', 'snow', '2021-02-15')
// {city, stationId, position, weekStart, method, unit, observed: 5, value: 5,
//  points: 5.95, oneIn: 62, normal: 0, baselineWeeks: 60}
scorer.scoreLineup([{city: 'Buffalo', position: 'snow'}, {city: 'Seattle', position: 'rain'}], '2024-01-01')
```

Pass `flex` as the position to score rain, snow and temperature and take the highest eligible result once. The returned `winner` identifies the category. Split mode checks both belts for snow eligibility. Ties prefer rain, then snow, then temperature.

Any date snaps to the Monday that starts its week. An unscored slot returns
`points: null` and a `reason`: not eligible, no report, or too little history.

## Default: fixed points per tenth

Each core position pays a flat rate, the same for every city. The rates are set so
that a typical starter earns about 10 points a week in each slot. "Typical" means a
top-quarter city for that position, 2006-07 to 2025-26.

| Position | Typical starter week | Rate | Per inch or degree |
| --- | --- | --- | --- |
| Snowfall | about 2.2 in (Nov-Mar) | 0.5 pts per 0.1 in | 5 |
| Rainfall | about 0.9 in | 1 pt per 0.1 in | 10 |
| Temperature | about 4.6°F from normal | 0.2 pts per 0.1°F | 2 |

Points count whole tenths as reported. Nothing is capped, so a record storm counts in
full: Buffalo's 36.7 in week in November 2022 is 183.5 points. The other methods
remain available as toggles.

Display helpers in `index.js` put units on everything the app shows:

- `formatAmount(key, value)`, e.g. "5.7 in snow" or "0.41 in rain"
- `formatObservation(result)`, e.g. "45.6°F avg · +16.1°F vs normal"
- `rateLabel(config, key)`, e.g. "1 pt per 0.1 in"

## Toggles (`config.js`)

| Setting | Options | Default |
| --- | --- | --- |
| `methods.<position>` | See below. Each position lists the methods it allows. | `fixed` for snow, rain and temperature; `rarity` for downpour, freeze and thunder; `percentile` for the rest |
| `fixed.<position>` | `{points, per}`: points for every `per` units, the same for every city | Snow 0.5 per 0.1 in, rain 1 per 0.1 in, temperature 0.2 per 0.1°F from normal |
| `dryWeeks` | `zero`; or `penalty`, which loses up to `dryPenalty` points, more when activity is usually likely | `zero` |
| `snowSlots` | `single` (warm cities are forecast lottery tickets); or `split` (Snow-belt and Sun-belt slots, split at `snowBeltInches`) | `single` |
| `snowEligibility` | `calibrated` (needs `minSnowyWeeks` snowy baseline weeks); or `all` | `calibrated` |
| `baseline` | Seasons that set each city's normal, plus the ± week window | 2006-07 to 2017-18, ±2 weeks |
| `caps`, `target` | Limits for z-score, rarity and per-unit rates | 5, 8, 50; target 10 |

## Methods (`methods.js`)

| Key | Points |
| --- | --- |
| `fixed` | A flat rate per tenth, the same for every city. Default for snow, rain and temperature. |
| `rarity` | log2 of the return period for a week this big, for this city and time of year. One point means twice as rare. |
| `rarityFit` | Same, but from a log-normal fit, so record weeks still rank against each other |
| `percentile` | 0-10 by rank among the city's past weeks |
| `raw` | One point per unit |
| `cityRate` | A per-city rate so an average week earns `target` points |
| `tierRate` | One published rate per climate tier |
| `zscore` | Standard deviations from normal. Negative when below. Not recommended for snow. |
| `logZ` | z-score of log(1+x), floored at 0 |
| `absZ` | Temperature only: standard deviations from normal, warm or cold |

On zero-inflated positions (snow, rain, thunder, freeze...), hurdle methods score a week
with nothing happening by the `dryWeeks` rule. `zscore` and `absZ` don't.

## Positions (`positions.js`)

Snowfall (or Snow belt and Sun belt), Snowpack, Rainfall, Wet days, Downpour,
Temperature, Heat, Freeze, Temperature swing, Wind and Thunder. Each has suggested
`months`; whether a league offers a position in a given week is a league setting.

## Check a change

```sh
node --test                                         # rules and toggles
node public/scoring/backtest.js snow --all-methods  # fairness on 2018-19 to 2025-26
node public/scoring/backtest.js --set dryWeeks=penalty --set snowSlots=split
```

The backtest prints each method's average points per city and the range of win rates.
The win rate is the share of other cities a city outscores in the same week; balanced is
50% for everyone. The rationale for the defaults is in `analysis/README.md`.

## Live scoring for the current week

NOAA's archive (`weather-weekly.json`) runs about 8 days behind. To score this week
now, `scripts/update-live.mjs` pulls each city's NWS Daily Climate Report. That's the
official same-day number, parsed by the Iowa Environmental Mesonet. It writes
`public/data/weather-live.json`, and `loadHistory()` merges that file in using
[`live.js`](live.js):

| `status` | Meaning |
| --- | --- |
| `final` | Week is in the NOAA archive |
| `preliminary` | A complete week of NWS daily reports, waiting on NOAA |
| `live` | The current week so far (`daysReported` and `through` for the scored field) |
| `pending` | No report yet. Never scored as zero. |
| `upcoming` | Week hasn't started |

`scorer.currentWeek` is the Monday of the newest report. Thunder isn't in the daily
report, so it settles when NOAA publishes the week. Fairbanks and Juneau have
no NWS daily report id in `data/stations.csv`, so their recent weeks stay `pending` until NOAA catches up.

GitHub Actions keeps the deployed site current:

- `.github/workflows/live-weather.yml` refreshes live reports every 3 hours.
- `.github/workflows/weather-archive.yml` refreshes the NOAA archive every Tuesday.

To refresh by hand, run `node scripts/update-live.mjs && node build-demo.js`.

Fisher Hall's seven weeks start Monday 2026-11-30 (`SEASON_START` in `replay.js`), and
the current week follows the real date. Add `?week=YYYY-MM-DD` to the URL to replay
another week; tests pin it with `REPLAY_WEEK`. A date inside the season keeps the season's
week numbers. A date outside it is shown as week 4 of its own seven weeks.
