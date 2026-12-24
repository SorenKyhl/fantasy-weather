// Scoring settings. Every rule the analysis left open is a toggle here.
// See public/scoring/README.md and analysis/README.md for what each one does.

export const DEFAULT_CONFIG = {
  // Seasons used to build each city's "normal" (winter seasons, so 2007 = 2006-07).
  // Keep them out of the seasons you play, or scores will know the answer.
  baseline: {fromSeason: 2007, toSeason: 2018, windowWeeks: 2, minWeeks: 20},

  // Method per position. Options per position are listed in positions.js.
  // Default for the three core positions is a fixed rate per tenth (see `fixed`).
  methods: {
    snow: 'fixed',
    snowBelt: 'fixed',
    sunBelt: 'fixed',
    snowpack: 'percentile',
    rain: 'fixed',
    wetDays: 'percentile',
    downpour: 'rarity',
    temperature: 'fixed',
    heat: 'percentile',
    freeze: 'rarity',
    swing: 'percentile',
    wind: 'percentile',
    thunder: 'rarity',
  },

  // Fixed rates: `points` for every `per` units, the same for every city.
  // Set so a typical starter (a top-quarter city for that position, 2006-07 to
  // 2025-26) earns about 10 points a week in each slot:
  //   snow: about 2.2 in a winter week   -> 0.5 pts per 0.1 in  (5 per inch)
  //   rain: about 0.9 in a week          -> 1 pt per 0.1 in     (10 per inch)
  //   temperature: about 4.6 F from normal -> 0.2 pts per 0.1 F (2 per degree)
  // So an inch of rain earns as much as two inches of snow. Ten inches of snow
  // (about an inch of water) earns 50 points, so snow pays more per drop of water.
  fixed: {
    snow: {points: 0.5, per: 0.1},
    snowBelt: {points: 0.5, per: 0.1},
    sunBelt: {points: 0.5, per: 0.1},
    rain: {points: 1, per: 0.1},
    temperature: {points: 0.2, per: 0.1},
  },

  // What a week with nothing (no snow, no rain, no thunder) scores on
  // zero-inflated positions under hurdle methods:
  //   'zero'    -> 0 points
  //   'penalty' -> loses up to `dryPenalty` points, scaled by how often that
  //                city is usually active this time of year
  dryWeeks: 'zero',
  dryPenalty: 2,

  // Warm-city snow:
  //   'single' -> one Snowfall slot; rare-snow cities are forecast lottery tickets
  //   'split'  -> separate Snow-belt and Sun-belt Snowfall slots
  snowSlots: 'single',
  snowBeltInches: 20, // Nov-Mar normal total that splits the two belts

  // Who can start at Snowfall:
  //   'calibrated' -> needs `minSnowyWeeks` weeks with 0.1 in+ in the baseline
  //   'all'        -> any city with a snowfall record
  snowEligibility: 'calibrated',
  minSnowyWeeks: 5,

  // Rate methods aim for `target` points in an average week.
  target: 10,
  caps: {z: 5, rarity: 8, pointsPerUnit: 50},
}

export function mergeConfig(base, over = {}) {
  const out = {...base}
  for (const [k, v] of Object.entries(over)) {
    out[k] = v && typeof v === 'object' && !Array.isArray(v) && base[k] && typeof base[k] === 'object'
      ? mergeConfig(base[k], v)
      : v
  }
  return out
}
