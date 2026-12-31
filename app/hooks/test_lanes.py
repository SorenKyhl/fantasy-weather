#!/usr/bin/env python3
"""Local pushes only. A bare repository, two linked checkouts and a tiny Makefile."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

BRANCH = "michael/feature/flutter-globe"
REF = "refs/heads/" + BRANCH
HOOKS = Path(__file__).resolve().parent
EVENTS = "backend/docs/events.md"
CATALOG = """## Server events
server row
## Client events
app row
### From the native globe
native row
### Controls
controls row
## The person's profile in Mixpanel
profile row
"""


class PushTest(unittest.TestCase):
    def run_git(self, *args, at=None, ok=True, override=None):
        env = self.env.copy()
        if override is not None:
            env["FW_CROSS_LANE"] = override
        run = subprocess.run(["git", *args], cwd=at or self.root, env=env,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        self.assertEqual(run.returncode == 0, ok, run.stdout)
        return run.stdout.strip()

    def put(self, path, data="sample\n", at=None):
        f = (at or self.root) / path
        f.parent.mkdir(exist_ok=True, parents=True)
        f.write_text(data, encoding="utf-8")

    def lane(self, name, at=None):
        directory = self.run_git("rev-parse", "--git-dir", at=at)
        self.put(Path(directory) / "fw-lane", name + "\n", at=at)

    def commit(self, at=None):
        self.run_git("add", "-A", at=at)
        self.run_git("commit", "-qm", "fixture", at=at)
        return self.run_git("rev-parse", "HEAD", at=at)

    def push(self, tip="HEAD", **kw):
        return self.run_git("push", "origin", tip + ":" + REF, **kw)

    def setUp(self):
        box = tempfile.TemporaryDirectory()
        self.addCleanup(box.cleanup)
        path = Path(box.name)
        self.root, self.other, self.remote = path/"globe", path/"screens", path/"remote.git"
        self.log = path/"checks"
        self.env = {k: v for k, v in os.environ.items()
                    if not k.startswith(("GIT_", "FW_"))}
        self.env.update(HOME=str(path), GIT_CONFIG_NOSYSTEM="1", GIT_ALLOW_PROTOCOL="file",
                        CHECK_LOG=str(self.log), GIT_TERMINAL_PROMPT="0")
        self.run_git("init", "-q", "-b", BRANCH, str(self.root), at=path)
        self.run_git("config", "user.name", "Hook Test")
        self.run_git("config", "user.email", "hooks@example.invalid")
        self.put("app/Makefile",
                 ".PHONY: format analyze rules test\nformat analyze rules test:\n"
                 "\t@test -z \"$$GIT_DIR$$GIT_INDEX_FILE\"\n"
                 "\t@echo $@ >> \"$$CHECK_LOG\"\n")
        h = self.root/"app/hooks"
        h.mkdir()
        for f in ("pre-push", "lanes.txt", "check-lane.py"):
            shutil.copy2(HOOKS/f, h/f)
        self.put(EVENTS, CATALOG)
        self.put("app/ios/Runner/FramePacing.swift", "previous policy\n")
        self.put("app/tool/replay-pacing.swift", "previous replay\n")
        self.base = self.commit()
        self.run_git("clone", "-q", "--bare", ".", str(self.remote))
        self.run_git("remote", "add", "origin", str(self.remote))
        self.run_git("worktree", "add", "-qb", "screens", str(self.other))
        self.run_git("config", "core.hooksPath", "app/hooks")

    def test_local_identity_required_even_with_override(self):
        self.run_git("config", "fw.lane", "globe")  # shared config must be ignored
        self.put("app/ios/Runner/Map.swift")
        self.commit()
        self.assertIn("$(git rev-parse --git-dir)/fw-lane", self.push(ok=False))
        for bad in ("missing", "any", "globe\nscreens", ""):
            self.lane(bad)
            self.assertIn("fw-lane", self.push(ok=False, override="1"))
        self.assertFalse(self.log.exists())

    def test_linked_worktrees_use_the_advertised_object_not_shared_tracking_ref(self):
        self.lane("globe")
        self.lane("screens", at=self.other)
        self.put("app/ios/Runner/FramePacing.swift", "warm response\n")
        self.put("app/tool/replay-pacing.swift", "new replay\n")
        actual = self.commit()
        self.push()
        # Reproduce the old-tree/new-parent mistake. Only the remote's own
        # tip exposes the two silent reversions. A shared tracking ref can
        # point at either the older commit or the object being pushed.
        self.put("app/lib/game/score.dart", at=self.other)
        self.run_git("add", "-A", at=self.other)
        tree = self.run_git("write-tree", at=self.other)
        stale = self.run_git("commit-tree", tree, "-p", actual, "-m", "stale index", at=self.other)
        for moved in (self.base, stale):
            self.run_git("update-ref", "refs/remotes/origin/"+BRANCH, moved)
            result = self.push(stale, at=self.other, ok=False)
            self.assertIn("FramePacing.swift", result)
            self.assertIn("replay-pacing.swift", result)
            self.assertNotIn("score.dart", result)
        self.assertEqual(actual, self.run_git("rev-parse", REF, at=self.remote))
        self.assertEqual(self.log.read_text().split(), ["format", "analyze", "rules", "test"])

    def test_linked_checkout_can_push_its_own_work_and_only_its_own_work(self):
        self.lane("globe")
        self.lane("screens", at=self.other)
        self.put("app/test/game/screen.dart", at=self.other)
        self.commit(at=self.other)
        self.push(at=self.other)
        self.put("app/assets/ui/feel/icon.png", at=self.other)
        self.put("app/assets/ui/sfx/select.wav", at=self.other)
        self.commit(at=self.other)
        self.assertEqual(self.push(at=self.other, ok=False).count("(feel)"), 2)

    def test_real_own_commit_only_even_if_tracking_ref_lags(self):
        self.lane("globe")
        self.lane("screens", at=self.other)
        self.put("app/ios/Runner/New.swift")
        self.commit()
        self.push()
        self.run_git("merge", "--ff-only", BRANCH, at=self.other)
        self.put("app/docs/screens/notes.md", at=self.other)
        self.commit(at=self.other)
        self.run_git("update-ref", "refs/remotes/origin/"+BRANCH, self.base)
        self.push(at=self.other)

    def test_native_table_is_not_owned_by_screens_or_backend(self):
        self.put(EVENTS, CATALOG.replace("native row", "wrong owner"))
        self.commit()
        for name in ("screens", "backend", "android"):
            self.lane(name)
            self.assertIn(EVENTS+"#native", self.push(ok=False))
        self.lane("globe")
        self.push()

    def test_foreign_backend_only_and_transient_edits_are_checked(self):
        self.lane("screens")
        self.put("backend/src/changed.ts")
        self.commit()
        self.assertIn("backend/src/changed.ts", self.push(ok=False))
        self.run_git("rm", "-q", "backend/src/changed.ts")
        self.put("app/lib/game/score.dart")
        self.commit()
        self.assertIn("backend/src/changed.ts", self.push(ok=False))
        self.assertFalse(self.log.exists())

    def test_rename_deletion_unusual_names_and_override(self):
        self.lane("screens")
        self.put("app/lib/game/score.dart")
        self.run_git("mv", "app/tool/replay-pacing.swift", "app/lib/game/replay.dart")
        self.run_git("rm", "-q", "app/ios/Runner/FramePacing.swift")
        self.put("app/lib/game-other/space here\nalso.dart")
        self.commit()
        for value in ("true", "0", "1"):
            message = self.push(override=value, ok=value=="1")
            self.assertIn("replay-pacing.swift", message)
            self.assertIn("FramePacing.swift", message)
            self.assertIn("space here\\nalso.dart", message)
        self.assertIn("FW_CROSS_LANE=1", message)
        self.assertEqual(self.log.read_text().split(), ["format","analyze","rules","test"])

    def test_override_keeps_checks_and_does_not_affect_later_pushes(self):
        self.lane("globe")
        self.put("app/Makefile", "format:\n\t@echo error on purpose; exit 1\n")
        self.commit()
        self.assertIn("make format", self.push(ok=False, override="1"))
        self.assertIn("app/Makefile", self.push(ok=False))

    def test_all_lanes_and_nested_ownership(self):
        for name, paths in {
            "globe": ("app/docs/globe-release.md", "app/ios/T.swift", "app/tool/camera.py",
                      "app/test/wind_test.dart", "app/assets/tiles/coverage.json"),
            "screens": ("app/assets/ui/tab.png", "app/lib/game/page.dart", "app/docs/screens/a.md"),
            "backend": ("backend/src/a.ts", "public/cities.js", "docs/data/a.json", "data/stations.csv"),
            "android": ("app/docs/android-pair.md", "app/android/engine.cpp", "labs/android/test.py"),
            "feel": ("app/assets/ui/sfx/a.wav", "app/assets/ui/feel/a.png","app/lib/feel/b.dart"),
            "cast": ("app/assets/cast/a.cast","app/tool/cast/mesh.py","app/docs/cast.md"),
            "waves": ("labs/waves/a.dart",)
        }.items():
            self.lane(name)
            for path in paths:
                self.put(path)
            for shared in ("app/pubspec.yaml","app/pubspec.lock","app/lib/main.dart","app/analysis_options.yaml"):
                self.put(shared, name)
            self.commit()
            self.push()
        self.lane("globe")
        for path in ("app/tool/cast/build.py","app/docs/android-test.md","app/docs/screens/a.md",
                     "app/docs/cast.md","app/lib/game/page.dart","app/iosTwo/source.swift"):
            self.put(path,"unintended")
        self.commit()
        result = self.push(ok=False)
        for name in ("cast", "android", "screens", "unassigned"):
            self.assertIn("("+name+")",result)

    def test_one_catalog_three_zones(self):
        s = CATALOG
        for lane, rows in (("backend",("server","profile")), ("screens",("app","controls")),
                           ("globe",("native",))):
            self.lane(lane)
            for row in rows:
                s=s.replace(row+" row",row+" changed")
            self.put(EVENTS,s)
            self.commit()
            self.push()
        # A change to the catalog alone runs the rule tests, and no other
        # step: they compare the catalog with the app's code.
        self.assertEqual(self.log.read_text().split(), ["rules"] * 3)
        self.put(EVENTS,s.replace("controls changed","bad").replace("server changed","bad"))
        self.commit()
        result = self.push(ok=False)
        self.assertIn(EVENTS+"#client",result)
        self.assertIn(EVENTS+"#server",result)

    def test_missing_catalog_delimiters_require_approval(self):
        self.lane("backend")
        self.put(EVENTS,CATALOG.replace("### Controls","### New"))
        self.commit()
        self.assertIn("section boundaries",self.push(ok=False))

    def test_proposed_table_and_dirty_files_do_not_change_permissions(self):
        self.lane("screens")
        self.put("app/lib/game/a.dart")
        tip = self.commit()
        self.put("app/hooks/lanes.txt","screens app/ios/ app/hooks/\n")
        self.put("app/ios/foreign.swift")
        self.push(tip)
        self.commit()
        self.assertIn("app/ios/foreign.swift", self.push(ok=False))


if __name__ == "__main__":
    unittest.main(verbosity=2)
