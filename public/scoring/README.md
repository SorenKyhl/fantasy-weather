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

## Toggles (`config.js`)

| Setting | Options | Default |
| --- | --- | --- |
| `methods.<position>` | See below. Each position lists the methods it allows. | `rarity` for snow, rain, downpour, freeze and thunder; `absZ` for temperature; `percentile` for the rest |
| `dryWeeks` | `zero`; or `penalty`, which loses up to `dryPenalty` points, more when activity is usually likely | `zero` |
| `snowSlots` | `single` (warm cities are forecast lottery tickets); or `split` (Snow-belt and Sun-belt slots, split at `snowBeltInches`) | `single` |
| `snowEligibility` | `calibrated` (needs `minSnowyWeeks` snowy baseline weeks); or `all` | `calibrated` |
| `baseline` | Seasons that set each city's normal, plus the ± week window | 2006-07 to 2017-18, ±2 weeks |
| `caps`, `target` | Limits for z-score, rarity and per-unit rates | 5, 8, 50; target 10 |

## Methods (`methods.js`)

| Key | Points |
| --- | --- |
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
| `live` | The current week so far (`daysReported`, `through`) |
| `pending` | No report yet. Never scored as zero. |
| `upcoming` | Week hasn't started |

`scorer.currentWeek` is the Monday of the newest report. Thunder isn't in the daily
report, so it settles when NOAA publishes the week. Fairbanks, Juneau and Jackson have
no NWS daily report, so their recent weeks stay `pending` until NOAA catches up.

GitHub Actions keeps the deployed site current:

- `.github/workflows/live-weather.yml` refreshes live reports every 3 hours.
- `.github/workflows/weather-archive.yml` refreshes the NOAA archive every Tuesday.

To refresh by hand, run `node scripts/update-live.mjs && node build-demo.js`.

The demo league's week 4 is the current real week. Add `?week=YYYY-MM-DD` to the URL to
replay any other week; tests pin it with `REPLAY_WEEK`.
