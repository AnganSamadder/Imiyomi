#!/usr/bin/env python3
"""Prove that a Swift file rename neither imports nor hides lint violations."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest


WRAPPER = Path(__file__).resolve().parents[1] / "lint-changed.sh"


class LintChangedTests(unittest.TestCase):
    def test_renamed_file_only_reports_new_violations(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
            env["GIT_CONFIG_GLOBAL"] = os.devnull

            def git(*args):
                return subprocess.check_output(
                    ["git", "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid", *args],
                    cwd=root, env=env, text=True
                ).strip()

            def lint():
                return subprocess.run(
                    ["bash", str(WRAPPER)], cwd=root, env=env, text=True,
                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT
                )

            git("init", "-q")
            old = root / "Old.swift"
            long_value = "a" * 128
            old.write_text(f'let existing = "{long_value}"\nlet count = 1\n')
            git("add", "Old.swift")
            git("commit", "-qm", "Existing warning")
            env["IOS_LINT_BASE_REF"] = git("rev-parse", "HEAD")

            git("mv", "Old.swift", "New.swift")
            git("commit", "-qm", "Move without changes")
            moved = lint()
            self.assertEqual(moved.returncode, 0, moved.stdout)

            new = root / "New.swift"
            new.write_text(new.read_text() + f'let added = "{long_value}"\n')
            git("commit", "-qam", "New warning in the renamed file")
            self.assertTrue(git("diff", "--name-status", "--find-renames",
                                env["IOS_LINT_BASE_REF"], "HEAD").startswith("R"))
            edited = lint()
            self.assertEqual(edited.returncode, 1, edited.stdout)
            self.assertIn("New.swift:3:", edited.stdout)
            self.assertIn("line_length", edited.stdout)
            self.assertNotIn("New.swift:1:", edited.stdout)


if __name__ == "__main__":
    unittest.main()
