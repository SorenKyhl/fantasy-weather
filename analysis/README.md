# Historical data and scoring findings

First pass at the "First experiment" in the main README: real station history, a
frozen-baseline backtest of scoring methods, and a survey of other positions.

| File | What it is |
| --- | --- |
| [`data/stations.csv`](../data/stations.csv) | 62 cities, one NWS climate station each (mostly the main airport; Jackson, WY uses the in-town cooperative station because the airport has no snowfall record) |
| `data/processed/daily.csv.gz` | One row per station-day since 1995, US units, quality-flagged values removed |
| `data/processed/weekly.csv.gz` | One row per station-week (Mon-Sun) with totals, extremes and valid-day counts |
| `data/processed/baselines.csv` | Frozen per-station, per-ISO-week baselines for snow, precip, temperature and gust. This is the table the app needs to score a week. |
| [`distributions.md`](distributions.md) | Is it Gaussian? Per-city snowfall stats |
| [`scoring.md`](scoring.md) | Backtest of seven scoring methods on held-out seasons |
| [`category-survey.md`](category-survey.md) | How often each candidate position is live, summer vs winter |
| [`data-quality.md`](data-quality.md) | Completeness by station and element |

Rebuild everything:

```sh
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
.venv/bin/python scripts/fetch_ghcn.py        # ~650 MB raw, gitignored
.venv/bin/python scripts/build_dataset.py
cd scripts && ../.venv/bin/python analyze_distributions.py && ../.venv/bin/python score_methods.py && ../.venv/bin/python survey_categories.py
```

## 1. Who is the official source for snowfall?

**The National Weather Service.** Each city's official climate record comes from one
designated NWS climate station, usually the main airport. NOAA's National Centers for
Environmental Information (NCEI) archives those records. This project uses the
NCEI archive (**GHCN-Daily**). It's free, needs no API key, has one file per station and
goes back decades.

| Product | Use it for | Notes |
| --- | --- | --- |
| **GHCN-Daily** (NCEI) | Historical baselines and backfill | Quality-controlled; what we use now. Usually lags a day or two. |
| **NWS Daily Climate Report (CLI) / monthly CF6** | Weekly settlement in the live game | Issued by each local NWS office the same night and the next morning. It's preliminary and can be corrected. |
| **xmACIS / ACIS** (Regional Climate Centers) | Checking a city's "threaded" official record | Stitches station moves into one city record. It has an API if we need it. |
| **CoCoRaHS / COOP volunteers** | Backup station or "neighborhood" positions | Dense network of trained volunteers. Snow is reported once a day. |

Snowfall is the awkward one. **Automated airport stations (ASOS) can't measure
snowfall.** A person has to measure it on a snowboard, normally clearing it every 6 hours
([NWS snow measurement guidelines](https://www.weather.gov/media/coop/Snow_Measurement_Guidelines-2014.pdf)).
At airports, NWS or FAA contract observers do this. Several consequences show up in our
data ([data-quality.md](data-quality.md)):

- Many airports have long gaps in snowfall reports from the late-1990s ASOS transition.
  Denver International has no snowfall before late 2005, so **calibration starts with
  2006-07**.
- Most California stations, plus Honolulu, Phoenix, Miami and New Orleans, don't report
  snowfall at all in recent years. A blank is **not** a zero. The scripts never fill it
  in.
- Measurement practice matters. Summing hourly measurements instead of 6-hourly ones
  inflated Newark's 2016 blizzard total
  ([NWS evaluation](https://www.weather.gov/media/publications/assessments/2016_blizzard_snowfall_evaluation.pdf)).
  Settle on the official CLI number and accept that it can be revised.

**Recommendation:** settle each week from the NWS CLI report for each city's climate
station. Run a re-settlement pass against GHCN-Daily about 7 days later, and use
GHCN-Daily for all baselines.

## 2. Is snowfall Gaussian, so we can use z-scores?

**No.** Weekly snowfall is zero-inflated and heavily right-skewed:

- Across 52 snow-reporting cities, the median city has no snow in 55% of Nov-Mar
  weeks.
- A normal distribution puts 0.13% of weeks beyond +3 SD. Weekly snowfall puts a median
  of 2.1% there.
- Each city's biggest week lands about 8 SD above its mean.
- No city passes a normality test.

The backtest shows the damage. Under a z-score, every zero week is *negative* for a
snowy city, while San Antonio's zero weeks score about 0. **That made San Antonio the
best Snowfall pick and Erie the worst,** the opposite of what we want.

What does work:

| Quantity | Gaussian? | Use |
| --- | --- | --- |
| Weekly snowfall | No, zero-inflated and skewed | **Hurdle score:** zero snow scores 0; a nonzero week scores by how rare it is |
| Season snowfall total | Roughly, for snowy cities | z-score is fine for a season-long prop or tiebreak |
| Weekly precipitation | No, skewed | Hurdle or percentile |
| Weekly temperature anomaly | **Yes** (43 of 62 cities pass Shapiro-Wilk; Q-Q plot is straight) | z-score is fine |
| Weekly peak gust | Moderately skewed | Percentile, or z with a cap |

![Q-Q plots](figures/qq_compare.png)

## 3. Scoring methods: what the backtest says

The backtest freezes baselines from 2006-07 to 2017-18 and scores 2018-19 to 2025-26.
Each city's baseline is its own weeks within ±2 weeks of the same time of year. Full
tables are in [scoring.md](scoring.md).

**Snowfall, 47 cities with at least 5 snowy calibration weeks:**

| Method | Points in a snowy week: Buffalo / Denver / Atlanta / San Antonio | Verdict |
| --- | --- | --- |
| Raw inches | 5.4 / 3.4 / 0.7 / 1.6 | Snow belt always wins |
| City points per inch (capped at 50) | 13.7 / 19.5 / 33 / 81 | Equal *average* points, but one inch in a warm city swamps everything, as the README feared |
| Z-score | 0.2 / 0.5 / 0.8 / 2.8 | Inverted: zero weeks punish snowy cities |
| Percentile x10, zero = 0 | 6.1 / 7.5 / 9.2 / 9.9 | Bounded and simple, but any snow in a warm city maxes out, so there's no reward for a *big* rare storm |
| **Rarity, zero = 0** (log2 of return period, capped at 8) | **1.7 / 2.3 / 3.4 / 5.5** | **Recommended.** Rare cities earn more per event, but not 50x more. One point means "twice as rare." |

The structural finding is that **no per-inch formula makes San Antonio a good *every-week*
Snowfall starter.** It snows there in about 2% of weeks, so it loses most matchups by
scoring zero (29% win rate under every hurdle method). That's fine if the game is about
forecasting: you start San Antonio only in the week the forecast shows snow. Rarity
scoring makes that a big payoff without turning it into a jackpot. If we want warm
cities to be regular starters, use the README's **positions by climate** idea with
separate Snow-belt and Sun-belt slots. Don't push the multiplier any higher.

**Other positions:**

- **Temperature:** percentile, rarity and z-score all balance well (city win rates
  45-57%). Raw °F favors volatile interior cities. Billings wins and Honolulu loses.
- **Precipitation:** percentile or rarity with zero = 0 (32-56%). Raw inches is lopsided
  (Juneau 73%, Las Vegas 19%). Desert cities still lag because of dry weeks; a
  Wet-days count helps there.
- **Peak gust:** percentile (40-67%). Raw mph rewards Albuquerque every week.

![Snow win rates](figures/snow_win_rates.png)

## 4. More positions

From [category-survey.md](category-survey.md) ("live" means the position is worth
starting that week):

| Position | Measure | Live in winter / summer | Data | Notes |
| --- | --- | --- | --- | --- |
| Snowfall | weekly new snow | 47% / 0% | GHCN `SNOW` | Winter only. Patchy in warm cities. |
| Snowpack | max snow depth | 40% / 0% | GHCN `SNWD` | Rewards *cold* after snow. Pairs with Snowfall. |
| Rainfall | weekly liquid total | 83% / 76% | GHCN `PRCP` | Year-round workhorse |
| Downpour | biggest single-day total | 11% / 16% | GHCN `PRCP` | Boom-or-bust flex slot |
| Wet days | days ≥ 0.01 in | 83% / 76% | GHCN `PRCP` | Steady. Helps dry cities. |
| Temperature (anomaly) | abs. departure from normal | 45% / 14% | GHCN `TMAX`/`TMIN` | Best-behaved stats. Quieter in summer. |
| Heat | week's hottest high | 0% / 66% | GHCN `TMAX` | **Summer replacement for Snowfall** |
| Freeze | week's coldest low | 70% / 0% | GHCN `TMIN` | Winter |
| Temperature swing | mean daily high-low range | 10% / 16% | GHCN `TMAX`/`TMIN` | Desert and mountain specialty |
| Wind | peak 5-second gust | 36% / 29% | GHCN `WSF5` (1995+) | Year-round, good spread |
| Thunder | thunder days | 13% / 66% | GHCN `WT03` | **Summer replacement for Snowfall.** Reporting jumps around 2015 (Tampa: about 50/yr before, about 100/yr after), so calibrate on 2016+ only. |
| Ice | glaze or freezing-rain days | 13% / 0% | GHCN `WT06` | Too rare (4 cities). Use as a bonus, not a slot. |

These are not in GHCN-Daily and need hourly airport data (NCEI Local Climatological
Data or Iowa Environmental Mesonet ASOS archives):

- **Muggy:** hours with dew point ≥ 65°F
- **Pressure drop:** biggest 24-hour pressure fall, a proxy for storm strength
- **Visibility/Fog:** hours under 1 mile
- **Sunshine/Cloud cover:** most automated sunshine sensors were retired, so this needs
  satellite data

### Suggested lineups to test

- **Winter (Nov-Mar):** Snowfall, Rainfall, Temperature, Wind, plus one Flex (Snowpack,
  Freeze or Downpour)
- **Summer (Jun-Sep):** Heat, Rainfall, Temperature, Thunder, plus one Flex (Downpour,
  Wind or Wet days)
- **Shoulder months:** Rainfall, Temperature, Wind, and two Flex slots

## 5. Scoring module

Every option below is implemented as a toggle in [`public/scoring/`](../public/scoring/README.md), the JS module the app uses. `node public/scoring/backtest.js` reproduces these comparisons for any toggle combination.

## 6. Decisions to make next

1. **Snow scoring:** rarity hurdle (recommended), or percentile if we want simpler
   math on a 0-10 scale?
2. **Warm-city snow:** forecast lottery tickets with one Snowfall slot, or climate-tier
   slots (Snow belt / Sun belt)?
3. **Dry weeks:** with hurdle scoring a dry week scores 0, not negative. Keep that
   (recommended, because negative scores from a z-score were the main source of
   unfairness)?
4. **Pool:** 15 cities have too little snow, or no snow record, to calibrate (Charleston,
   Honolulu, Houston, Jacksonville, Las Vegas, Los Angeles, Miami, Mobile, New Orleans,
   Phoenix, Sacramento, San Diego, San Francisco, Tampa, Tucson). Make them ineligible for
   Snowfall but keep them for the other positions?
5. **Next data step:** pull the hourly airport archive for Muggy and Pressure drop, and
   add a backup station per city for missing reports.
