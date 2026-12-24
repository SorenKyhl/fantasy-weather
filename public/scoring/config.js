// Scoring settings. Every rule the analysis left open is a toggle here.
// See public/scoring/README.md and analysis/README.md for what each one does.

export const DEFAULT_CONFIG = {
  // Seasons used to build each city's "normal" (winter seasons, so 2007 = 2006-07).
  // Keep them out of the seasons you play, or scores will know the answer.
  baseline: {fromSeason: 2007, toSeason: 2018, windowWeeks: 2, minWeeks: 20},

  // Method per position. Options per position are listed in positions.js.
  methods: {
    snow: 'rarity',
    snowBelt: 'rarity',
    sunBelt: 'rarity',
    snowpack: 'percentile',
    rain: 'rarity',
    wetDays: 'percentile',
    downpour: 'rarity',
    temperature: 'absZ',
    heat: 'percentile',
    freeze: 'rarity',
    swing: 'percentile',
    wind: 'percentile',
    thunder: 'rarity',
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
