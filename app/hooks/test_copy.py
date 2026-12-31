#!/usr/bin/env python3
"""The clean copy that pre-push tests must hold every file that `make check`
reads. Run from anywhere inside the repository: python3 app/hooks/test_copy.py"""
from pathlib import Path
import re
import subprocess
import tempfile
import unittest

HOOKS = Path(__file__).resolve().parent


def git(*args, cwd):
    return subprocess.run(
        ["git", *args], cwd=cwd, check=True, capture_output=True, text=True
    ).stdout.strip()


class CleanCopy(unittest.TestCase):
    def setUp(self):
        try:
            self.root = Path(git("rev-parse", "--show-toplevel", cwd=HOOKS))
        except (subprocess.CalledProcessError, FileNotFoundError):
            self.skipTest("not in a git checkout (the hook's own clean copy)")
        hook = (HOOKS / "pre-push").read_text()
        found = re.search(r"^needs=\((.*)\)$", hook, re.M)
        self.assertIsNotNone(found, "pre-push names what it copies in needs=(…)")
        self.needs = found.group(1).split()
        # The copy is made from that list, not from the app alone.
        self.assertIn('git archive "$sha" "${needs[@]}"', hook)
        self.assertNotIn('"$sha" app |', hook)

    def copy(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        archive = subprocess.run(
            ["git", "archive", "HEAD", *self.needs],
            cwd=self.root, check=True, capture_output=True,
        ).stdout
        subprocess.run(["tar", "-x", "-C", folder.name], input=archive, check=True)
        return Path(folder.name)

    def test_the_copy_has_the_catalog_and_the_globe_list(self):
        copy = self.copy()
        self.assertTrue((copy / "backend/docs/events.md").is_file())
        self.assertTrue((copy / "app/docs/globe-events.json").is_file())
        self.assertTrue((copy / "app/Makefile").is_file())

    def test_the_copy_has_each_file_that_a_test_reads_outside_the_app(self):
        copy = self.copy()
        missing = []
        for test in (self.root / "app/test").rglob("*.dart"):
            for path in re.findall(r"File\(\s*'(\.\./[^'$]+)'", test.read_text()):
                if not (copy / "app" / path).resolve().is_file():
                    missing.append(f"{test.relative_to(self.root)} reads {path}")
        self.assertEqual(missing, [], "add the path to needs=(…) in pre-push")


if __name__ == "__main__":
    unittest.main()
