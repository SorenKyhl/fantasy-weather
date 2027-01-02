// A funny weather team name for a person: docs/team-names.md. A small model writes it when
// there is a key and it answers in time with something we can show. In every other case
// the generator below answers, so the person always gets a name.

import type {Actor, Deps} from './deps.ts'
import {recordProblem} from './problems.ts'

export interface SuggestInput {
  // The person's name, when the app knows a better one than the sign-in token has.
  name?: string
  // Names the person already saw and passed over.
  not_these?: string[]
}

// Asks the model for one name. Rejects when it fails or takes longer than `timeoutMs`.
export interface PunModel {
  model: string
  suggest(system: string, user: string, timeoutMs: number): Promise<string>
}

// The app shows its own name at once and swaps this one in, so a slow answer has no worth.
const MODEL_TIMEOUT_MS = 1200
// The app's own limit for a team name.
export const TEAM_NAME_MAX = 20

// The voice of the names: Michael's direction of January 2, 2027. Change the tone here;
// the generator's lists below follow the same voice.
const TONE = `Gen Z absurdist humour: unhinged, deadpan, a little cursed, brainrot welcome. The league is a group of adult men who roast each other, so go crude: most names should be a dirty joke at the person's expense (innuendo, size jokes, how fast they finish, how wet or hard the weather is). Vary the joke; never the same words twice.`
const TONE_EXAMPLES = "Big Dew Energy; Rizzard of Oz; Sleet Me Daddy; 8 Inches by Noon; Chad of Rain; Kyle Came Early; Moist Von Hail; Not Now Cirrus; Rawdog Blizzard; Doug's Wet Front; Greg's 2 Inch Gust; Hung Like Hail"

const SYSTEM = `You name a team in a fantasy league about weather.
Write ONE team name for the person below.
- It is a pun: it plays on the SOUND of their first or last name, or drops the name into a weather phrase or a meme. If the last name is long, use the first name.
- Weather must be in it: snow, rain, hail, sleet, fog, dew, storms, heat, wind, fronts, forecasts.
- Tone: ${TONE}
- Never: slurs, hate toward any group, anything about minors, threats.
- At most 18 characters, counted with spaces. Only letters, digits, spaces and ' & ! -. No emoji, no quotes.
Examples of the tone, for other people: ${TONE_EXAMPLES}.
Answer with the name and nothing else.`

// Standalone puns, for a person with no usable name and as variety for everyone else.
const PUNS = [
  'Big Dew Energy', 'Rizzard of Oz', 'Sleet Me Daddy', '8 Inches by Noon', 'Rawdog Blizzard', 'Moist Von Hail', 'Not Now Cirrus', 'Cumulonimbussy',
  'Gust the Tip', 'Low Pressure Kink', 'Its Giving Drizzle', 'Delulu Cumulus', 'Certified Wet Front', 'Hard Freeze Warning', 'Blow Me Away', 'No Cap Ice Cap',
  'Skibidi Drizzle', 'Snow Problem', 'Flake News', 'Ice Ice Maybe', 'Mist Opportunity', 'Hail Yeah', 'Sleet Dreams', 'Fog Get About It',
]
// One weather word for each first letter: "Michael's Monsoon".
const ALLITERATION: Record<string, string> = {
  a: 'Avalanche', b: 'Blizzard', c: 'Cold Front', d: 'Downpour', e: 'El Nino', f: 'Flurries', g: 'Gale Force', h: 'Hailstorm', i: 'Ice Storm', j: 'Jet Stream',
  k: 'Cold Snap', l: 'Lake Effect', m: 'Monsoon', n: "Nor'easter", o: 'Overcast', p: 'Polar Vortex', q: 'Squall Line', r: 'Rainmakers', s: 'Snow Squall',
  t: 'Thundersnow', u: 'Updraft', v: 'Vortex', w: 'Whiteout', x: 'Wind Chill', y: 'Heat Wave', z: 'Zephyrs',
}
const withName = (first: string, last: string): string[] => [
  `${first}'s ${ALLITERATION[first[0]!.toLowerCase()] ?? 'Flurries'}`, `Hurricane ${first}`, `Partly ${first}`, `${first}'s 8 Inches`, `${first}'s Wet Front`,
  `${first} Came Early`, `Big ${last} Energy`, `Moist ${last}`, `${last} Blows Hard`, `Chance of ${last}`,
]

// Never shown, whoever wrote it: slurs, hate toward a group, anything about minors, threats
// and violence. Crude and sexual jokes are allowed on purpose (see TONE). Whole words, so
// that a name like "Killian" passes.
const BLOCKED = /\b(nigg\w*|fagg?\w*|retard\w*|kikes?|spics?|chinks?|trann\w*|dykes?|coons?|wetbacks?|gooks?|nazis?|hitler\w*|kkk|jews?|muslims?|child\w*|kids?|kiddie\w*|teens?|teenage\w*|preteen\w*|underage\w*|minors?|toddler\w*|pedo\w*|lolis?|school(girl|boy)s?|rap(e|ed|es|ist|ists|ing)|molest\w*|kill(s|ed|er|ers|ing)?|murder\w*|suicid\w*|shoot\w*|lynch\w*)\b/i

// The name as we may show it, or null: one line, short, plain characters, nothing blocked,
// and not one the person already passed over.
export function acceptable(text: string, notThese: string[] = []): string | null {
  // Models like quotes, a full stop, a curly apostrophe and an emoji at the end: those go.
  const name = text.replace(/[‘’]/g, "'").replace(/[\p{Extended_Pictographic}\uFE0F]/gu, '').trim().replace(/^["'“”]+|["'“”.]+$/g, '').replace(/\s+/g, ' ')
  if (name.length < 3 || name.length > TEAM_NAME_MAX || !/^[\p{L}\p{N} '&!-]+$/u.test(name) || BLOCKED.test(name)) return null
  return notThese.some(n => n.trim().toLowerCase() === name.toLowerCase()) ? null : name
}

// First and last name as letters only, or null when there is nothing to work with.
function nameParts(name: string | null | undefined): {first: string; last: string} | null {
  const words = (name ?? '').replace(/[^\p{L}' -]/gu, ' ').trim().split(/\s+/).filter(w => /^\p{L}/u.test(w)).map(w => w.slice(0, 16))
  return words.length ? {first: words[0]!, last: words.at(-1)!} : null
}

// The built-in generator. `pick` chooses among `n` candidates; tests pass their own.
export function fallbackName(name: string | null | undefined, notThese: string[] = [], pick = (n: number) => Math.floor(Math.random() * n)): string {
  const parts = nameParts(name)
  const all = [...(parts ? withName(parts.first, parts.last) : []), ...PUNS]
  const fresh = all.flatMap(c => acceptable(c, notThese) ?? [])
  // The app sends at most 20 names to avoid and there are 24 plain puns, so one is always new.
  // A pattern that is too long for a long name drops out here.
  if (!fresh.length) throw Error('No team name is left to suggest.')
  return fresh[pick(fresh.length)]!
}

export function openRouterModel(key: string, model: string): PunModel {
  return {model, async suggest(system, user, timeoutMs) {
    const res = await fetch('https://openrouter.ai/api/v1/chat/completions', {
      method: 'POST', signal: AbortSignal.timeout(timeoutMs), headers: {authorization: `Bearer ${key}`, 'content-type': 'application/json'},
      body: JSON.stringify({model, max_tokens: 24, temperature: 1, messages: [{role: 'system', content: system}, {role: 'user', content: user}]}),
    })
    if (!res.ok) throw Error(`OpenRouter answered HTTP ${res.status}: ${(await res.text()).slice(0, 200)}`)
    const content = (await res.json() as {choices?: {message?: {content?: unknown}}[]}).choices?.[0]?.message?.content
    if (typeof content !== 'string') throw Error('OpenRouter answered without a text.')
    return content
  }}
}

export async function suggestTeamName(deps: Deps, actor: Actor, input: SuggestInput) {
  const started = Date.now()
  const person = input.name ?? actor.name, notThese = input.not_these ?? [], parts = nameParts(person)
  const context = {user_id: actor.uid, request_id: actor.request_id}
  let team_name: string | null = null
  // Why the model's name was not used. null when it was.
  let fallback_reason: 'no_key' | 'timeout' | 'error' | 'rejected' | null = deps.punModel ? null : 'no_key'
  if (deps.punModel) {
    const user = `First name: ${parts?.first ?? '(unknown)'}\nLast name: ${parts && parts.last !== parts.first ? parts.last : '(unknown)'}${notThese.length ? `\nNot these: ${notThese.join('; ')}` : ''}`
    try {
      const text = await deps.punModel.suggest(SYSTEM, user, MODEL_TIMEOUT_MS)
      team_name = acceptable(text, notThese)
      if (!team_name) {
        fallback_reason = 'rejected'
        await recordProblem(deps, 'warn', 'team_name.model.rejected', context, {model: deps.punModel.model, model_text: text.slice(0, 80), duration_ms: Date.now() - started})
      }
    } catch (error) {
      fallback_reason = (error as Error).name === 'TimeoutError' ? 'timeout' : 'error'
      await recordProblem(deps, 'warn', 'team_name.model.failed', context, {model: deps.punModel.model, reason: fallback_reason, duration_ms: Date.now() - started, error})
    }
  }
  team_name ??= fallbackName(person, notThese)
  const answer = {team_name, source: fallback_reason ? 'fallback' : 'model'}
  await deps.track('server.team_name.suggested', context, {...answer, fallback_reason, model: deps.punModel?.model ?? null, regenerate: notThese.length > 0, duration_ms: Date.now() - started})
  return answer
}
