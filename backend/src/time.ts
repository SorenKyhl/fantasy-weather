// The league calendar. A scoring week is Monday to Sunday (station local dates). The
// league turns to the next week on Monday at 12:00 America/Chicago, after Sunday's
// reports are in. That same instant locks the lineup of the week that starts.

export const DAY_MS = 86400000

export function addDays(date: string, days: number): string {
  return new Date(Date.parse(date + 'T00:00:00Z') + days * DAY_MS).toISOString().slice(0, 10)
}

export function isMonday(date: string): boolean {
  return /^\d{4}-\d{2}-\d{2}$/.test(date) && new Date(date + 'T00:00:00Z').getUTCDay() === 1
}

const chicago = new Intl.DateTimeFormat('en-CA', {
  timeZone: 'America/Chicago', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', hourCycle: 'h23',
})

function chicagoParts(at: Date): {date: string; hour: number} {
  const p = Object.fromEntries(chicago.formatToParts(at).map(x => [x.type, x.value]))
  return {date: `${p.year}-${p.month}-${p.day}`, hour: Number(p.hour)}
}

export function chicagoDate(at: Date): string {
  return chicagoParts(at).date
}

// 12:00 in Chicago on the given date. Noon is 17:00 UTC in summer and 18:00 UTC in winter.
export function noonCentral(date: string): Date {
  for (const utcHour of [17, 18]) {
    const at = new Date(`${date}T${utcHour}:00:00Z`)
    if (chicagoParts(at).hour === 12) return at
  }
  throw Error(`No 12:00 America/Chicago on ${date}`)
}

// The first Monday whose 12:00 Central lock is still ahead of `now`.
export function nextSeasonStart(now: Date): string {
  let date = chicagoDate(now)
  while (!isMonday(date) || noonCentral(date) <= now) date = addDays(date, 1)
  return date
}

export function weekStartDate(seasonStartDate: string, week: number): string {
  return addDays(seasonStartDate, 7 * (week - 1))
}

export function weekEndDate(seasonStartDate: string, week: number): string {
  return addDays(weekStartDate(seasonStartDate, week), 6)
}

// The instant a week begins and its lineups lock: Monday 12:00 Central.
export function weekLocksAt(seasonStartDate: string, week: number): Date {
  return noonCentral(weekStartDate(seasonStartDate, week))
}

// How many weeks have begun, capped at the season length.
export function weeksStarted(seasonStartDate: string, weeksCount: number, now: Date): number {
  let n = 0
  while (n < weeksCount && weekLocksAt(seasonStartDate, n + 1) <= now) n++
  return n
}

export function seasonEnd(seasonStartDate: string, weeksCount: number): Date {
  return weekLocksAt(seasonStartDate, weeksCount + 1)
}

// ISO week number of a Monday, as weekInfo() in the prototype's public/scoring/index.js.
export function isoWeek(weekStart: string): number {
  const thursday = Date.parse(weekStart + 'T00:00:00Z') + 3 * DAY_MS
  const jan4 = Date.UTC(new Date(thursday).getUTCFullYear(), 0, 4)
  const week1Monday = jan4 - ((new Date(jan4).getUTCDay() + 6) % 7) * DAY_MS
  return 1 + Math.floor((thursday - 3 * DAY_MS - week1Monday) / (7 * DAY_MS))
}
