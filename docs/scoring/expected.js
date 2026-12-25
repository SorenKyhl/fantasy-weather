// Expected final points for a week still being played, under the league's own scoring.
//
// The original projection averages a city's scores for the same week in prior years.
// This finishes the current week once per prior year instead: weather reported so far,
// plus that year's weather for the days not reported yet at an even daily pace. Each
// finished week goes through the normal scorer and the results are averaged.
// No reports gives the original projection exactly; seven days gives the actual score.
// It is a historical estimate, not a weather forecast.
//
// Handles the lineup positions: weekly totals (rain, snow), temperature and flex.

const WEEK = 7
const mean = a => a.length ? a.reduce((s, v) => s + v, 0) / a.length : null

// priorDates: the same prior weeks the original projection averages.
// Returns {points, value, days}: days counts reports for the scored category.
export function expectedFinal(scorer, city, key, date, priorDates) {
  const keys = key === 'flex' ? scorer.flexKeys() : [key]
  const now = keys.map(k => {
    const r = scorer.score(city, k, date)
    const days = r.points == null ? 0 : r.status === 'live' ? r.daysReported : WEEK
    return {key: k, r, days}
  })

  function finish({key, r, days}, prior) {
    if (days >= WEEK) return r
    const past = scorer.score(city, key, prior)
    if (!Number.isFinite(past.points) || !days) return past
    const left = (WEEK - days) / WEEK
    // Temperature is a weekly mean, so days are averaged as departures from each week's
    // normal: a cold start and a mild finish offset. Totals add up.
    const observed = key === 'temperature'
      ? r.normal + (1 - left) * (r.observed - r.normal) + left * (past.observed - past.normal)
      : r.observed + left * past.observed
    return scorer.score(city, key, date, {observed})
  }

  const best = list => list.filter(r => Number.isFinite(r.points)).sort((a, b) => b.points - a.points)[0]
  const finished = priorDates.map(prior => best(now.map(n => finish(n, prior)))).filter(Boolean)
  const leader = best(now.map(n => ({...n, points: n.r.points})))
  const points = mean(finished.map(r => r.points))
  return {
    points: points == null ? null : Math.round(points * 100) / 100,
    value: key === 'flex' ? null : mean(finished.map(r => r.value)),
    days: leader?.days ?? 0,
  }
}
