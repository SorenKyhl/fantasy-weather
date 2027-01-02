# Team name ideas

Contract version 1 (January 2, 2027). For lane screens: the team name field at sign-up fills itself with a funny weather name, and a button asks for another.

## The call

`POST /team-names/suggest`, with the person's ID token like every other call.

| | |
| --- | --- |
| Body | `{name?, not_these?}`. Send `{}` at least. |
| `name` | The person's name as the app shows it, 1–64 characters. Without it the server uses the name in the sign-in token (Google gives one; a debug account has none). |
| `not_these` | Names the person already saw, at most 20, each 1–64 characters. Send them on regenerate: the answer is never one of them (case does not matter). |
| Answer | 200 `{team_name, source}` |
| `team_name` | 3–20 characters (the app's limit): letters, digits, spaces and `' & ! -`. It can be crude (see "The tone"). It always fits `PUT /leagues/{id}/team`, `POST /leagues` and `POST /leagues/join`. |
| `source` | `model` or `fallback`. For telemetry only; show both the same way. |

Who may call: an account that may play (Google, or a debug account). An anonymous account gets 403 `auth/google_required`: each call can cost money and an anonymous account is free to make.

Limit: 20 calls in ten minutes for each account, then 429 `team_name/too_many`.

## What the app does

1. Show a name of its own at once (any local list). Do not wait for the call.
2. Call. On 200, swap the name in, unless the person has typed in the field.
3. On any error or after 2 seconds, keep the local name. Show no error: the person did not ask for anything.
4. Regenerate button: call again with every name shown so far in `not_these`. Past 20 names, send the newest 20.

## How the server answers

1. With a key, it asks a small model through OpenRouter (`PUN_MODEL`, now `google/gemini-3.1-flash-lite`) for one name, with the first name, the last name and `not_these`. It waits 1.2 seconds at most.
2. The model's text is used only if it passes the filter: one line, 3–20 characters, the characters above, no word from the blocked list (`BLOCKED` in `src/team_names.ts`), not in `not_these`. A curly apostrophe and an emoji are cleaned away first.
3. In every other case (no key, slow, error, filtered out) the built-in generator answers: ten patterns around the name ("Michael's Monsoon", "Hurricane Michael", "Michael's 8 Inches"; a pattern that passes 20 characters with a long name is left out) and 24 plain puns ("Big Dew Energy", "Sleet Me Daddy", "Snow Problem"). Its names pass the same filter, so a person whose name holds a blocked word gets a plain pun.

The feature works with no key.

## The tone

Michael's direction (January 2): Gen Z absurdist humour, for a group of adult friends; crude adult jokes (innuendo, size jokes) are wanted in the mix, tied to the name and the weather. The voice is one constant, `TONE` in `src/team_names.ts`, with `TONE_EXAMPLES` next to it; the generator's lists follow the same voice.

The filter allows crude and sexual jokes on purpose. It still blocks slurs, hate toward a group, anything about minors, and threats or violence. It matches whole words, so a name like "Killian" passes.

## The model

Picked on January 2 from eleven small models, each asked for 12 names through OpenRouter with the prompt above:

| Model | Median | Slowest | Within 1.2 s | Names |
| --- | --- | --- | --- | --- |
| `google/gemini-3.1-flash-lite` (chosen) | 0.52 s | 0.74 s | 12 of 12 | Real puns on the name: "Chris Hail Mary", "Fisher Price Rain", "Chris Hails Satan" |
| `google/gemini-2.5-flash-lite` | 0.27 s | 0.53 s | 12 of 12 | Fast, but plain: "Dan's Hail Storm" again and again |
| `meta-llama/llama-3.1-8b-instruct`, `llama-4-scout`, `llama-4-maverick` | 0.2–0.4 s | 0.9 s | 12 of 12 | Weak: "Tyler Storms", and names past the length limit |
| `openai/gpt-4.1-nano`, `gpt-4.1-mini` | 0.6–1.0 s | 1.6 s | 9–12 of 12 | Fair, slower |
| `google/gemma-3-12b-it`, `gemini-3.5-flash-lite`, `mistral-small-3.2-24b` | 0.5–0.8 s | 1.6–3.3 s | 8–10 of 12 | Fair, too often late |

The price of the chosen model: about 300 tokens in and 8 out for one name, near 9 cents for a thousand names.

## Records

- Event `server.team_name.suggested` for every answer: `team_name`, `source`, `fallback_reason` (`no_key`, `timeout`, `error`, `rejected`, or null), `model`, `regenerate`, `duration_ms`.
- Log line `team_name.model.failed` (the call failed or was slow) and `team_name.model.rejected` (the filter refused the text; `model_text` holds its first 80 characters). Each has a ref and an event `server.problem.recorded`.
- The person's name goes to the model and is in no log line. The key is in no log line and no event.

## The key

The secret `openrouter-api-key` in Secret Manager, readable by `fs-api` only. `make pun-key-dev OPENROUTER_KEY_FILE=<file outside the repo> …` stores it, then `make deploy-dev …` starts `fs-api` with it ([deploy.md](deploy.md)). Use a personal key with a low spend limit. Michael's key (January 2) has a limit of $10 a month.
