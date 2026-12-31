# Push checks for the shared Flutter branch

Set the name once in **each worktree**, from that checkout's root. Replace
`NAME` with `globe`, `screens`, `android`, `cast`, `feel`, `backend` or `waves`.
For a checkout repurposed from waves to Android, use `android`.

```sh
printf '%s\n' NAME > "$(git rev-parse --git-dir)/fw-lane"
cat "$(git rev-parse --git-dir)/fw-lane"
```

The file lives outside the index. Ordinary repository Git settings are shared
across these worktrees. Do not set a common `fw.lane`. The hook refuses a
missing or unknown name. A lane still takes the push lock, fetches, rebases
and reviews `git diff --stat origin/michael/feature/flutter-globe...HEAD`
before pushing.

[lanes.txt](lanes.txt) lists the owners. A longer match takes precedence.
For example, cast owns `app/tool/cast/` within globe's `app/tool/`.
In `backend/docs/events.md`, screens owns Client events including Controls,
globe owns the native subsection and backend owns the remainder. Renaming
or removing the section headings needs approval.

Git supplies both object IDs on standard input. The hook compares the
advertised remote tip with the proposed commit by triple-dot diff. A fetch
in another worktree cannot move either endpoint. The hook uses the table
from that remote tip when available, checks both sides of renames, and
also checks intermediate commits in a multi-commit push. A new branch
introduces its entire tree. Unknown paths are refused. Fetch and rebase
when Git cannot confirm a fast-forward.

If a refusal shows unintended changes, inspect the listed paths and repair
the commits. For a specific change approved by the orchestrator, prefix
**that push only** with `FW_CROSS_LANE=1`. The hook prints every foreign
path and still requires the worktree identity and the normal app checks.
Keep the override out of shell startup files and shared scripts.

A push that changes the app runs format, analysis, the rule tests and the
tests. A push that changes only `backend/docs/events.md` runs the rule tests
(`make rules`, a few seconds): they compare that page with the app's code.

Run `python3 app/hooks/test_copy.py`: it makes the clean copy that the hook
tests when the pushed commit is not the checked-out one, and fails when the
copy lacks a file that a test of the app reads (the list is `needs=(…)` in
`pre-push`: the app, and `backend/docs/events.md`).

Run `python3 app/hooks/test_lanes.py` from the repository root. The tests
create linked worktrees, a local bare remote and a tiny stand-in Makefile.
They use file transport only. The real hook runs the app's format, analysis,
design rules and test suite for changes to the app.
