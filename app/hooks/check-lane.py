#!/usr/bin/env python3
"""Check an advertised remote object and the exact commit about to replace it."""
import json
import os
from pathlib import Path
import subprocess
import sys

TABLE = "app/hooks/lanes.txt"
CATALOG = "backend/docs/events.md"
HEADINGS = (b"## Client events\n", b"### From the native globe\n",
            b"### Controls\n", b"## The person's profile in Mixpanel\n")


def git(*args):
    return subprocess.check_output(["git", *args])


def rules(base):
    # A proposed change to the table cannot grant itself permission.
    # During the initial rollout the remote has no table yet.
    if base and git("ls-tree", base, "--", TABLE):
        text = git("cat-file", "blob", base + ":" + TABLE).decode()
    else:
        text = Path(__file__).with_name("lanes.txt").read_text(encoding="utf-8")
    owners = {}
    for line in text.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        lane, *paths = line.split()
        if not paths:
            raise ValueError("empty ownership rule for " + lane)
        for path in paths:
            if path in owners or "*" in path[:-1] or path == "*":
                raise ValueError("ambiguous ownership rule for " + path)
            owners[path] = lane
    return owners


def owner(path, owners):
    if path in owners:
        return owners[path]
    best = ""
    for rule in owners:
        if len(rule) <= len(best):
            continue
        if rule.endswith("/") and path.startswith(rule):
            best = rule
        elif rule.endswith("*") and path.startswith(rule[:-1]):
            if "/" not in path[len(rule) - 1:]:
                best = rule
    return owners.get(best, "unassigned")


def worktree_lane(owners):
    # --git-dir is different in every linked checkout, even during a push.
    path = Path(os.fsdecode(git("rev-parse", "--git-dir").rstrip(b"\n"))) / "fw-lane"
    names = sorted(set(owners.values()) - {"any"})
    lane = path.read_text(encoding="utf-8").strip() if path.is_file() else ""
    if not lane or lane not in names:
        raise ValueError(
            "missing or invalid fw-lane in this worktree. From its root run\n"
            "  printf '%s\\n' NAME > \"$(git rev-parse --git-dir)/fw-lane\"\n"
            "Replace NAME with one of " + ", ".join(names))
    return lane


def sections(commit):
    entry = git("ls-tree", commit, "--", CATALOG)
    if not entry.startswith(b"100644 blob "):
        return None
    rest = git("cat-file", "blob", commit + ":" + CATALOG)
    lines = rest.splitlines(keepends=True)
    if any(lines.count(h) != 1 for h in HEADINGS):
        return None
    a, b, c, d = (lines.index(h) for h in HEADINGS)
    if not a < b < c < d:
        return None
    # Compare byte-for-byte, preserving the boundaries between disjoint parts.
    return {"server": (lines[:a], lines[d:]), "client": (lines[a:b], lines[c:d]),
            "native": lines[b:c]}


def changed(old, new):
    # Disabling rename detection exposes both sides, including a removed
    # foreign source. NUL separation keeps spaces and line breaks intact.
    if old:
        names = git("diff", "--no-ext-diff", "--no-renames", "--name-only", "-z",
                    old + "..." + new, "--")
    else:
        names = git("ls-tree", "-r", "-z", "--name-only", new)
    for raw in names.split(b"\0"):
        if not raw:
            continue
        path = os.fsdecode(raw)
        if path == CATALOG and old:
            before, after = sections(old), sections(new)
            if not before or not after:
                yield path, "section boundaries or file type"
            else:
                for key in before:
                    if before[key] != after[key]:
                        yield path + "#" + key, None
        else:
            yield path, None


def ranges(base, tip):
    # Use only the OIDs from Git's hook input. Another checkout may fetch
    # and move origin/<branch> at any time, including while tests run.
    if base and subprocess.run(["git", "merge-base", "--is-ancestor", base, tip]).returncode:
        raise ValueError("fetch and rebase onto the advertised remote commit before pushing")
    yield base, tip
    # A later revert must not conceal a foreign edit in an earlier commit.
    if base:
        commits = git("rev-list", "--parents", base + ".." + tip).decode().splitlines()
        if len(commits) > 1:
            for line in commits:
                commit, *parents = line.split()
                yield (parents[0] if parents else None), commit


def check(base, tip):
    if set(base) == {"0"}:
        base = None
    owners = rules(base)
    lane = worktree_lane(owners)
    if set(tip) == {"0"}:  # No new commits on a deleted ref.
        return 0
    foreign = set()
    for old, new in ranges(base, tip):
        for path, reason in changed(old, new):
            who = reason or owner(path, owners)
            if who not in (lane, "any"):
                foreign.add((path, who))
    if not foreign:
        return 0
    override = os.environ.get("FW_CROSS_LANE") == "1"
    result = "FW_CROSS_LANE=1 override" if override else "refused"
    print(f"pre-push: {result} for {lane}. Changes outside this lane:", file=sys.stderr)
    for path, who in sorted(foreign):
        print(f"  {json.dumps(path)} ({who})", file=sys.stderr)
    if not override:
        print("Check the rebase. Only with orchestrator approval, prefix this push with FW_CROSS_LANE=1.", file=sys.stderr)
    return 0 if override else 1


if __name__ == "__main__":
    try:
        sys.exit(check(*sys.argv[1:]))
    except (ValueError, OSError, subprocess.CalledProcessError) as exc:
        sys.exit(f"pre-push: cannot verify lane ownership. {exc}")
