// Scoring methods. Each turns one weekly value into points, given the city's
// baseline for that time of year. Add a method here and list it on a position
// in positions.js to make it selectable.
//
// b (baseline): {pool (sorted values), n, mean, sd, logMean, logSd, pZero,
//                seasonMean, tierRate, signedSd}
// ctx: {config, position}
//
// math() writes out the same arithmetic as score() for the matchup breakdown.

const clamp = (x, lo, hi) => Math.min(hi, Math.max(lo, x))
const n2 = v => String(Math.round(v * 100) / 100)

// count of pool values >= x, and < x, by binary search on the sorted pool
function countBelow(pool, x) {
  let lo = 0, hi = pool.length
  while (lo < hi) { const m = (lo + hi) >> 1; if (pool[m] < x) lo = m + 1; else hi = m }
  return lo
}
function countAtMost(pool, x) {
  let lo = 0, hi = pool.length
  while (lo < hi) { const m = (lo + hi) >> 1; if (pool[m] <= x) lo = m + 1; else hi = m }
  return lo
}

export const METHODS = {
  fixed: {
    label: 'Fixed points per tenth',
    hurdle: true,
    describe: 'The same rate for every city, set in config.fixed (for example 1 point per 0.1 in of rain).',
    score(x, b, {config, key}) {
      const r = config.fixed?.[key]
      return r ? Math.round(x / r.per) * r.points : 0 // count whole tenths, as reported
    },
    math(x, b, {config, key, position}) {
      const r = config.fixed?.[key]
      if (!r) return 'No fixed rate set'
      const n = Math.round(x / r.per)
      const step = r.per === 0.1 ? (n === 1 ? 'tenth' : 'tenths') : `steps of ${r.per}`
      const amount = `${n} ${step} × ${r.points} pt`
      return position.anomaly ? amount : `${n2(x)} ${position.unit} = ${amount}`
    },
  },
  rarity: {
    label: 'Rarity',
    hurdle: true,
    describe: 'log2 of how rare a week this big is for the city at this time of year. 1 point = twice as rare.',
    score(x, b, {config}) {
      const atLeast = b.n - countBelow(b.pool, x)
      return Math.min(Math.log2((b.n + 2) / (atLeast + 1)), config.caps.rarity)
    },
    math(x, b, {config}) {
      const atLeast = b.n - countBelow(b.pool, x)
      return `${atLeast} of ${b.n} past weeks were this big or bigger: log2(${b.n + 2} ÷ ${atLeast + 1}), capped at ${config.caps.rarity}`
    },
  },
  rarityFit: {
    label: 'Rarity (fitted tail)',
    hurdle: true,
    describe: 'Rarity from a log-normal fit to the city\'s active weeks, so record weeks still rank against each other. Falls back to Rarity with fewer than 5 active weeks.',
    score(x, b, ctx) {
      const p = fittedExceedance(b, x)
      if (p == null) return METHODS.rarity.score(x, b, ctx)
      return Math.min(Math.log2(1 / Math.max(p, 1e-12)), ctx.config.caps.rarity)
    },
    math(x, b, ctx) {
      const p = fittedExceedance(b, x)
      if (p == null) return METHODS.rarity.math(x, b, ctx)
      return `Fitted chance of a week this big is ${(p * 100).toPrecision(3)}%: log2(1 ÷ chance), capped at ${ctx.config.caps.rarity}`
    },
  },
  percentile: {
    label: 'Percentile',
    hurdle: true,
    describe: '0-10 by rank among the city\'s past weeks at this time of year. Ties share a rank.',
    score(x, b) {
      const below = countBelow(b.pool, x), ties = countAtMost(b.pool, x) - below
      return 10 * (below + ties / 2) / b.n
    },
    math(x, b) {
      const below = countBelow(b.pool, x), ties = countAtMost(b.pool, x) - below
      return `Beat ${below} and tied ${ties} of ${b.n} past weeks: 10 × (${below} + ${ties} ÷ 2) ÷ ${b.n}`
    },
  },
  raw: {
    label: 'Raw units',
    hurdle: true,
    describe: 'One point per unit (inch, day, °F, mph).',
    score: x => x,
    math: (x, b, {position}) => `${n2(x)} ${position.unit} × 1 pt`,
  },
  cityRate: {
    label: 'City points per unit',
    hurdle: true,
    describe: 'Each city gets its own rate so an average week earns `target` points. Rate is capped.',
    score(x, b, {config}) {
      return b.seasonMean > 0 ? x * Math.min(config.target / b.seasonMean, config.caps.pointsPerUnit) : 0
    },
    math(x, b, {config, position}) {
      if (!(b.seasonMean > 0)) return 'No activity in an average week, so no rate'
      const rate = Math.min(config.target / b.seasonMean, config.caps.pointsPerUnit)
      return `${n2(x)} ${position.unit} × ${n2(rate)} city rate (${config.target} pts ÷ ${n2(b.seasonMean)} average week, capped at ${config.caps.pointsPerUnit})`
    },
  },
  tierRate: {
    label: 'Climate-tier points per unit',
    hurdle: true,
    describe: 'Cities are grouped into climate tiers; each tier has one published rate.',
    score: (x, b) => x * b.tierRate,
    math: (x, b, {position}) => `${n2(x)} ${position.unit} × ${n2(b.tierRate)} climate-tier rate`,
  },
  zscore: {
    label: 'Z-score',
    hurdle: false,
    describe: 'Standard deviations above the city\'s normal. Below-normal weeks go negative. Capped.',
    score(x, b, {config}) {
      return b.sd > 0 ? clamp((x - b.mean) / b.sd, -config.caps.z, config.caps.z) : 0
    },
    math: (x, b, {config}) => `(${n2(x)} − ${n2(b.mean)} normal) ÷ ${n2(b.sd)} spread, limited to ±${config.caps.z}`,
  },
  logZ: {
    label: 'Z-score of log(1+x)',
    hurdle: true,
    describe: 'Z-score after a log transform that tames big storms. Floored at 0.',
    score(x, b, {config}) {
      return b.logSd > 0 ? clamp((Math.log1p(x) - b.logMean) / b.logSd, 0, config.caps.z) : 0
    },
    math: (x, b, {config}) => `(ln(1 + ${n2(x)}) − ${n2(b.logMean)}) ÷ ${n2(b.logSd)}, kept between 0 and ${config.caps.z}`,
  },
  absZ: {
    label: 'Absolute z-score',
    hurdle: false,
    describe: 'How many standard deviations the week is from normal, warm or cold (Temperature).',
    score(x, b, {config}) {
      return b.signedSd > 0 ? Math.min(x / b.signedSd, config.caps.z) : 0
    },
    math: (x, b, {config}) => `${n2(x)}°F ÷ ${n2(b.signedSd)}°F usual spread, capped at ${config.caps.z}`,
  },
}

// Abramowitz-Stegun approximation of the standard normal upper tail.
function normalTail(z) {
  const t = 1 / (1 + 0.2316419 * Math.abs(z))
  const d = 0.3989422804 * Math.exp(-z * z / 2)
  const q = d * t * (0.3193815 + t * (-0.3565638 + t * (1.781478 + t * (-1.821256 + t * 1.330274))))
  return z >= 0 ? q : 1 - q
}

// P(week >= x): chance of any activity times a log-normal tail fitted to active weeks.
export function fittedExceedance(b, x) {
  const active = b.pool.filter(v => v > 0)
  if (active.length < 5 || x <= 0) return null
  const logs = active.map(Math.log)
  const mu = logs.reduce((s, v) => s + v, 0) / logs.length
  const sigma = Math.sqrt(logs.reduce((s, v) => s + (v - mu) ** 2, 0) / (logs.length - 1))
  if (!(sigma > 0)) return null
  return (1 - b.pZero) * normalTail((Math.log(x) - mu) / sigma)
}

// Points for a week with nothing happening on a zero-inflated position.
export function dryWeekPoints(b, config) {
  return config.dryWeeks === 'penalty' ? -config.dryPenalty * (1 - b.pZero) : 0
}

export function oneIn(b, x) {
  const atLeast = b.n - countBelow(b.pool, x)
  return (b.n + 2) / (atLeast + 1)
}
