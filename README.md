# Fantasy Weather

[Play Fisher Hall](https://sorenkyhl.github.io/fantasy-weather/) · [Browse cities](https://sorenkyhl.github.io/fantasy-weather/#cities)

GitHub Pages serves the simulated league from `docs/index.html`. Run `node build-demo.js` after changing the app and commit the rebuilt docs directory. The shared draft requires the Node server below.

Draft cities, set a weekly lineup, and play head-to-head against other weather forecasters. Can you spot a rare snow week in San Antonio before your opponent does, or would you rather count on Buffalo?

## Play the draft prototype

Use Node.js 24 or later. Run `npm start` and open http://127.0.0.1:3000. There are no packages to install. Run `npm test` to check the league rules.

Each team drafts eight distinct cities. Start two for rain, two for snow, two for temperature and one flex. Flex automatically takes the highest eligible weekly score from those three categories, once. Its projection averages the winning score from each prior comparison week. Because those scores can come from different categories, upcoming flex starters show no weather amount. They name the category that most often scored highest for that city in those weeks, such as "Usually snow" ("Most often" without a majority, both names for a tie, "Mixed history" for a three-way tie). The bench shows flex value for comparison and contributes no points. Eight teams use 64 of 72 cities, leaving eight for pickups.

The home page opens Fisher Hall, an eight-team league with prefilled rosters. Browse seven weeks of matchups, select another pairing, or open the league page. The season is seven fixed weeks starting Monday, November 30, 2026, so each week keeps its number and pairings. The league moves to the next week on Monday at noon Central, after Sunday's reports are in. Weeks already begun are scored from NOAA and NWS observations. Later weeks show projections based on the mean available scores from 52, 104 and 156 weeks earlier. Before the season every week is upcoming. After week 7, results stay final and rosters are locked. These are illustrative estimates. The standings exclude unscored slots. City logs use the Monday start date.

During the current week, matchups, the league list, your team and city profiles mark starters with rain or snow **falling now**. This comes from unofficial airport station reports that the browser fetches in one Iowa Environmental Mesonet request every ten minutes. It never changes scores, which wait for the official daily report. On Matchups it is one line that expands on tap. Replayed weeks (`?week=`) don't show it. See `public/live-now.js`.

Choose **League** (or open `#league`) for the week's matchups with scores and win chances, followed by the standings with each team's streak, points for (PF) and points against (PA). Select a game or team to open its matchup.

In a week that has started, a matchup's **Projection changes** row shows how far each team has moved. Open it to see which starters moved their team at least one point away from its original projection, and the weather behind each move. During a live week, expected points combine the weather reported so far with the three prior years' weather for the days left, and the live odds use the same numbers. The estimate comes from past weeks and never uses a weather forecast. Starters without a report are left out or keep their original projection.

Choose **Team**, then **Edit team**, to change your team's name, avatar and color. The preview updates as you choose, and nothing changes until you save. The look appears throughout Fisher Hall and stays in this browser. Draft rooms keep the team name you joined with.

The bell beside the page title lists your results, live matchup and lineup reminders, with the number unread. Select one to open the matchup or lineup behind it. What you have read is saved in this browser for each replayed season.

Choose **Map** (or open `#map`) to see every city on a US map, marked by team. Overlay points, rain, snow, temperature deviation from normal or temperature, and switch between projected, actual and the difference. Highlight one or more teams, pinch and drag to look closer, or select a city for its full week. State outlines and city positions come from [scripts/build_map.mjs](scripts/build_map.mjs).

Cities ranks every city at one position. Sort by points, average or the next projection, or pick a week to see who beat their projection. Select a city there, in a matchup, on Team or on the map to open its profile: who holds it, how it ranks and projects at each lineup position, and every week's weather, points and projection with the scoring math. Closing it returns to the same spot. The panel is [public/drawer.js](public/drawer.js) and its contents are [public/profile.js](public/profile.js), which has empty `watch` and `forecast` slots for later features.

Choose **Forecast** (or open `#forecast`) for the next seven days in one team's cities, or all 72, using each city's local dates. Forecasts come from [Open-Meteo](https://open-meteo.com/) (CC BY 4.0, free for non-commercial use) and never affect scores or projections. Each card also predicts rain, snow and temperature points for this scoring week and the next under the current league rules, with stronger colors for bigger weeks. It also shows the points each day adds to its week, with the weather behind every score. Past days use official reports, and the forecast fills in the rest ([public/forecast-points.js](public/forecast-points.js)). [scripts/update-forecast.mjs](scripts/update-forecast.mjs) fetches every city in one request, and GitHub Actions runs it every three hours. Browsers load only the saved file. To refresh a local copy, run `node scripts/update-forecast.mjs`. To put a city's forecast on another page, use `forecastCard` and `forecastCredit` from [public/forecast-card.js](public/forecast-card.js).

Choose **Data** (or open `#data`) to browse the weekly archive behind the scores: distributions, week-of-year patterns, city comparisons and individual weeks since July 2006. View any metric in weather units or as points under any scoring method. Browsing never changes league settings.

Choose **Sources** (or open `#sources`) to see when the daily reports, historical archive and forecast were last pulled, and how each is gathered.

Choose **News** (or open `#news`) for short written stories computed from the same observations: unusual weeks on record, compared with each city's own baseline, and bench or unrostered cities that project above one of your starters. Stories are labeled observed or projected, and replayed weeks are labeled as replays. Projections average prior years. The page has no weather forecasts.

The **League** page ends with the latest roster moves. Choose **View all** there (or open `#activity`) for final matchup results, weekly highlights and roster moves. Filter by type or team, then open the matchup, lineup or city behind an event. Pending and unsuccessful waiver claims are marked as visible only to you. Results follow the current scoring settings, and moves reset on reload.

Select the gear in the top banner to open **Scoring** and change how the league scores. The three metrics that fill lineups (rain, snow and temperature) come first, followed by optional rules (dry weeks, snow slots, snow eligibility) and the other metrics, which lineups don't use. Fisher Hall settings stay in this browser. Split mode uses one Snow-belt and one Sun-belt city in the two snow slots. Other categories are available in the Cities position selector. The simulated waiver queue resets on reload. Fisher Hall runs in the browser independently of saved drafts.

To draft your own team, open the league menu at the top, choose **Create league**, then **Practice with bots**. Use **Create league** to name your league and team, choose 2, 4, 6, or 8 managers, and select **Invite friends**.

1. Open the app on an address everyone can reach **before** creating the league. A localhost link only works on your own machine.
2. Use **Copy invite link** and share privately. Anyone with the link can claim an open seat. Each friend enters a unique team name. Use the same device, browser profile, and site address to return. Clearing site data loses the seat. There is no account recovery yet.
3. The host selects **Start draft** once everyone joins. Picks follow join order and reverse each round. There is no pick timer. Use **Swap** to exchange drafted cities between positions.

### Connecting friends

- **Shared trusted Wi-Fi** — Run `HOST=0.0.0.0 PORT=3001 npm start` and open `http://<your-computer-LAN-IP>:3001` on the host and other devices. On a Mac, try `ipconfig getifaddr en0` for the address. Keep the server running. This exposes the app on all interfaces using plain HTTP.
- **Different networks** — Run a single Node web service with HTTPS, `HOST=0.0.0.0`, the service's `PORT`, and `DB_PATH=/data/league.sqlite` on a persistent volume mounted at `/data`. Start with `npm start` and create the league on the hosted URL. Keep access limited to trusted testers. Room creation is open and there are no usage limits or account recovery.

### Structure

- [public/](public/) contains the responsive browser interface. Each league has a random invitation URL and each manager has a separate browser token. Shared rooms refresh every two seconds.
- [server.js](server.js) serves the UI and league API. SQLite stores the room state and hashed seat tokens. Revision checks reject stale writes.
- [league.js](league.js) owns the sample city pool, snake draft, bot picks, and lineup rules. One server can run multiple independent leagues.
- [test/](test/) exercises permissions, pick order, roster changes, and bot drafts.

Weather ingestion, weekly lineup locks, scoring, and matchups are future work. Keep observed weather separate from league state so multiple scoring experiments can use the same historical data.

## Design ideas

The rules and point values below are proposals to test.

## How a week could work

1. **Draft** from a shared pool of cities. Each city belongs to one manager at a time.
2. **Set your lineup** before the first day of the scoring week. Assign each starter to one position and leave the rest on the bench.
3. **Score** using observed weather. Only the assigned quantity counts. If Buffalo starts at Snowfall, its rain earns nothing.
4. **Win the matchup** by outscoring your opponent across all positions. Swap starters or claim an undrafted city for next week.

## Two ways to build a roster

### A. Positions by weather

Any city can play any position. A first winter league could start three cities and bench two.

| Position | What counts for the week |
| --- | --- |
| Rainfall | Total rain, excluding snow and ice |
| Snowfall | Total new snow, excluding snow already on the ground |
| Temperature | Absolute difference between the week's mean temperature and the city's historical mean for that time of year |

This makes the forecast part of the strategy. A cold front could make a city a better temperature start than a snow start. If the data only reports total precipitation including melted snow, call the slot **Precipitation** and explain what it includes.

### B. Positions by climate

Start with one quantity, such as precipitation. Group cities by their historical totals for the season and require one starter from each group, such as dry, moderate, and wet. Give each group a published points-per-inch rate. Managers can compare cities within a group without having to learn a different scoring table for every city.

For a snow version, imagine **10 points per inch in San Antonio** and **1 point per inch in Buffalo**. One inch in San Antonio would tie ten inches in Buffalo. Those rates illustrate the idea only. If San Antonio goes an entire season without snow, even a huge multiplier won't make it a useful draft pick.

## What makes a fair score?

Compare each city with its own history for the same time of year. A January storm and an April storm might deserve different scores. Try these approaches on the same historical weeks.

| Method | How it works | What to watch for |
| --- | --- | --- |
| Points per inch | Divide a target weekly score by the group's historical average weekly inches. Multiply observed inches by that rate. | Near-zero averages produce huge rates. Require enough wet weeks and cap the rate. |
| Z-score | Subtract the city's historical weekly mean from the observed value, then divide by the historical standard deviation. For temperature, take the absolute value of the result to reward unusual warmth or cold. | A single rare storm can dominate. Skip baselines with zero spread and test a cap. |
| Percentile | Rank this week's observation among comparable historical weeks. Award points by rank, with tied observations sharing a rank. | Many weeks can tie at zero. Give zero rain or snow zero points and check how often each city scores. |

Equal average points are only part of fairness. A city that earns five points every week plays very differently from one that earns fifty once in ten weeks.

## Keeping the draft competitive

Use one representative observation station per metro area so managers can't draft a whole lineup of Buffalo suburbs. Scale the pool with league size. For example, eight managers with eight roster spots each draft 64 cities from a pool of 72, leaving eight available for pickups. For climate positions, check that each group has enough starters and a few replacements.

## First experiment

Start with a winter precipitation league and compare climate groups against city-specific scoring before building the full game.

1. Pick stations with reliable daily records. Define the scoring week, units, and a backup station for missing reports. Never treat a missing report as a dry day.
2. Use earlier seasons to estimate baselines and rates. Freeze them, then replay later seasons that were left out of calibration.
3. Compare average points, score variation, weeks with zero points, and the share of a season's points earned in the biggest week for each city.
4. Simulate drafts and head-to-head matchups. Check whether the same cities consistently win, whether draft order matters, and whether a manager using forecasts available at lineup lock can beat a fixed lineup.
5. Publish a sample scorecard with the raw observations and the math. Pick the simplest rules that keep multiple draft strategies competitive.

## Boundaries and open questions

Score weather measurements only. Leave out bonuses for named disasters, damage, injuries, or deaths. Test a weekly cap so a single extreme event can't decide an entire season.

- Should a dry week be worth zero, or should below-average precipitation cost points?
- Should snowfall be a winter-only position, and what would replace it in summer?
- Would managers prefer stable scoring rates all season or a calendar of monthly rates published before the draft?

## Historical data

Station history, scoring backtests and position ideas are in [`analysis/`](analysis/README.md).
