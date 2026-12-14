"""Exercise the publication command without touching the developer's index."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
LOG = (
    "docs/acceptance/community-category-restoration-2026-10-11/"
    "automated/green-02-complete.log"
)


class AcceptanceLogTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.work = Path(directory.name)
        self.env = dict(os.environ, GIT_INDEX_FILE=str(self.work / "index"))
        self.env["GIT_DIR"] = self.git("rev-parse", "--absolute-git-dir")
        self.env["BASE_SHA"] = self.git("rev-parse", "HEAD")
        self.env["GIT_WORK_TREE"] = directory.name
        self.blob = self.git("rev-parse", "HEAD:" + LOG)
        self.git("update-index", "--add", "--cacheinfo", "100644", self.blob, LOG)
        self.git("checkout-index", LOG)

    def git(self, *args):
        return subprocess.check_output(
            ["git", *args], cwd=self.env.get("GIT_WORK_TREE", ROOT), env=self.env, text=True
        ).strip()

    def check(self, *rejected, cwd=None):
        run = subprocess.run(
            [sys.executable, ROOT / "scripts/check-repository.py"],
            cwd=cwd or self.work, env=self.env, capture_output=True, text=True,
        )
        self.assertEqual(run.returncode, 1 if rejected else 0, run.stderr[:400])
        self.assertCountEqual(run.stderr.splitlines(), [
            f"Excluded publication artifact: {path}" for path in rejected
        ])

    def test_unchanged_archive_passes(self):
        self.check()

    def test_nested_invocation_checks_the_whole_tree_with_root_relative_paths(self):
        self.git("update-index", "--add", "--cacheinfo", "100644", self.blob, "outside.log")
        self.check("outside.log", cwd=(self.work / LOG).parent)

    def test_changed_blob_at_the_original_path_is_rejected(self):
        other = self.git("rev-parse", "HEAD:README.md")
        self.git("update-index", "--cacheinfo", "100644", other, LOG)
        self.git("checkout-index", "--force", LOG)
        self.check(LOG)

    def test_unstaged_edit_to_an_archived_log_is_rejected(self):
        (self.work / LOG).write_text("different contents\n", encoding="utf-8")
        self.check(LOG)

    def test_link_at_the_original_path_is_rejected(self):
        self.git("update-index", "--cacheinfo", "120000", self.blob, LOG)
        self.check(LOG)

    def test_copying_archived_bytes_does_not_exempt_other_paths(self):
        paths = [
            "docs/acceptance/new/run.log",
            "docs/acceptance/new/.env",
            "docs/acceptance/new/build/output.txt",
            "docs/acceptance/new/session.xcresult/Info.plist",
            "other/run.log",
        ]
        for path in paths:
            self.git("update-index", "--add", "--cacheinfo", "100644", self.blob, path)
        self.check(*paths)
