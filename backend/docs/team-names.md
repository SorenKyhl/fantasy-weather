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
| `team_name` | 3–20 characters (the app's limit): letters, digits, spaces and `' & ! -`. It always fits `PUT /leagues/{id}/team`, `POST /leagues` and `POST /leagues/join`. |
| `source` | `model` or `fallback`. For telemetry only; show both the same way. |

Who may call: an account that may play (Google, or a debug account). An anonymous account gets 403 `auth/google_required`: each call can cost money and an anonymous account is free to make.

Limit: 20 calls in ten minutes for each account, then 429 `team_name/too_many`.

## What the app does

1. Show a name of its own at once (any local list). Do not wait for the call.
2. Call. On 200, swap the name in, unless the person has typed in the field.
3. On any error or after 2 seconds, keep the local name. Show no error: the person did not ask for anything.
4. Regenerate button: call again with every name shown so far in `not_these`. Past 20 names, send the newest 20.

## How the server answers

1. With a key, it asks a small model through OpenRouter (`PUN_MODEL`, now `google/gemini-2.5-flash-lite`) for one name, with the first name, the last name and `not_these`. It waits 1.2 seconds at most.
2. The model's text is used only if it passes the filter: one line, 3–20 characters, the characters above, no word from the blocked list (`BLOCKED` in `src/team_names.ts`), not in `not_these`.
3. In every other case (no key, slow, error, filtered out) the built-in generator answers: ten patterns around the name ("Michael's Monsoon", "Hurricane Michael", "Chance of McRoskey"; a pattern that passes 20 characters with a long name is left out) and 24 plain puns ("Snow Problem", "Flake News"). Its names pass the same filter, so a person whose name holds a blocked word gets a plain pun.

The feature works with no key. Dev has no key today, so every answer is `fallback` until Michael gives an OpenRouter key.

## Records

- Event `server.team_name.suggested` for every answer: `team_name`, `source`, `fallback_reason` (`no_key`, `timeout`, `error`, `rejected`, or null), `model`, `regenerate`, `duration_ms`.
- Log line `team_name.model.failed` (the call failed or was slow) and `team_name.model.rejected` (the filter refused the text; `model_text` holds its first 80 characters). Each has a ref and an event `server.problem.recorded`.
- The person's name goes to the model and is in no log line. The key is in no log line and no event.

## The key

The secret `openrouter-api-key` in Secret Manager, readable by `fs-api` only. `make pun-key-dev OPENROUTER_KEY_FILE=<file outside the repo> …` stores it, then `make deploy-dev …` starts `fs-api` with it ([deploy.md](deploy.md)). Use a personal key with a low spend limit. One call is about 150 tokens in and 10 out: at the model's price a thousand names cost about 2 cents.
