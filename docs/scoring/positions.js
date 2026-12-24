// Positions: which weekly observation counts, and which methods make sense.
// Every value is "higher is better" so methods can stay generic.
//
// field:        key in public/data/weather-weekly.json series
// value:        optional transform of the raw weekly observation
// zeroInflated: most weeks can be exactly zero (hurdle methods score those via `dryWeeks`)
// months:       suggested season (calendar months); scoring still works any week
// tiers:        Nov-Mar or yearly normal totals that split climate tiers for 'tierRate'

const WINTER = [11, 12, 1, 2, 3]
const SUMMER = [5, 6, 7, 8, 9]
const ALL = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]
const HURDLE = ['rarity', 'rarityFit', 'percentile', 'raw', 'cityRate', 'tierRate', 'zscore', 'logZ']
const SMOOTH = ['percentile', 'rarity', 'zscore', 'raw']

const snow = {
  label: 'Snowfall', field: 'snow', unit: 'in', zeroInflated: true, months: WINTER,
  tiers: [4, 20, 50], tierNames: ['rare', 'light', 'moderate', 'heavy'],
  methods: ['fixed', ...HURDLE], describe: 'Total new snow for the week',
}

export const POSITIONS = {
  snow,
  snowBelt: {...snow, label: 'Snowfall (Snow belt)', base: 'snow'},
  sunBelt: {...snow, label: 'Snowfall (Sun belt)', base: 'snow'},
  snowpack: {
    label: 'Snowpack', field: 'snowDepth', unit: 'in', zeroInflated: true, months: WINTER,
    methods: HURDLE, describe: 'Deepest snow on the ground during the week',
  },
  rain: {
    label: 'Rainfall', field: 'precip', unit: 'in', zeroInflated: true, months: ALL,
    tiers: [10, 25, 45], tierNames: ['arid', 'dry', 'moderate', 'wet'],
    methods: ['fixed', ...HURDLE], describe: 'Total precipitation, including melted snow and ice',
  },
  wetDays: {
    label: 'Wet days', field: 'wetDays', unit: 'days', zeroInflated: true, months: ALL,
    methods: HURDLE, describe: 'Days with at least 0.01 in of precipitation',
  },
  downpour: {
    label: 'Downpour', field: 'precipMaxDay', unit: 'in', zeroInflated: true, months: ALL,
    methods: HURDLE, describe: 'Wettest single day of the week',
  },
  temperature: {
    label: 'Temperature', field: 'tavg', unit: '°F', zeroInflated: false, months: ALL, anomaly: true,
    methods: ['fixed', 'absZ', 'percentile', 'rarity', 'raw'],
    describe: 'How far the week\'s mean temperature is from normal, warm or cold',
  },
  heat: {
    label: 'Heat', field: 'tmaxMax', unit: '°F', zeroInflated: false, months: SUMMER,
    methods: SMOOTH, describe: 'Hottest high of the week',
  },
  freeze: {
    label: 'Freeze', field: 'tminMin', unit: '°F below 32', zeroInflated: true, months: WINTER,
    value: v => Math.max(0, 32 - v),
    methods: HURDLE, describe: 'Degrees below freezing at the week\'s coldest low',
  },
  swing: {
    label: 'Temperature swing', field: 'tempRange', unit: '°F', zeroInflated: false, months: ALL,
    methods: SMOOTH, describe: 'Average gap between daily high and low',
  },
  wind: {
    label: 'Wind', field: 'gust', unit: 'mph', zeroInflated: false, months: ALL,
    methods: SMOOTH, describe: 'Strongest 5-second gust of the week',
  },
  thunder: {
    label: 'Thunder', field: 'thunderDays', unit: 'days', zeroInflated: true, months: SUMMER,
    methods: HURDLE, describe: 'Days with thunder reported. Reporting changed around 2015, so use 2016+ baselines.',
  },
}

// Positions offered under a config. 'split' replaces Snowfall with two belt slots.
export function activePositions(config) {
  const keys = Object.keys(POSITIONS).filter(k => !['snow', 'snowBelt', 'sunBelt'].includes(k))
  const snowKeys = config.snowSlots === 'split' ? ['snowBelt', 'sunBelt'] : ['snow']
  return [...snowKeys, ...keys]
}
