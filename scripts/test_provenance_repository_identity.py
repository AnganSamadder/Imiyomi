"""Keep archive intake identity distinct from new-repository PR numbering."""
import copy
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
PROVENANCE = ROOT / "docs" / "provenance"
SPEC = importlib.util.spec_from_file_location(
    "check_snapshot", PROVENANCE / "requirements" / "check_snapshot.py"
)
CHECKER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(CHECKER)
CURRENT = "https://github.com/AnganSamadder/Imiyomi"
FORMER = "https://github.com/AnganSamadder/wanikani-mobile"
ARCHIVE = "https://github.com/AnganSamadder/wanikani-mobile-archive"


class RepositoryIdentityTests(unittest.TestCase):
    def setUp(self):
        self.summary = json.loads(
            (PROVENANCE / "requirements" / "snapshot.json").read_text(encoding="utf-8")
        )
        self.ledger = json.loads(
            (PROVENANCE / "changes.json").read_text(encoding="utf-8")
        )

    def add_pr_four(self, repository):
        change = copy.deepcopy(self.ledger["changes"][0])
        change.update(
            id="repository-identity-test-pr-four",
            pullRequest=4,
            pullRequestRepository=repository,
            squashCommit=None,
            requirements=[],
        )
        self.ledger["changes"].append(change)
        return change

    def check(self):
        with tempfile.TemporaryDirectory() as directory:
            ledger_path = Path(directory) / "changes.json"
            ledger_path.write_text(json.dumps(self.ledger), encoding="utf-8")
            CHECKER.check_contributions(self.summary, ledger_path)

    def test_new_repository_pr_four_is_an_independent_contribution(self):
        self.add_pr_four(CURRENT)
        self.check()

    def test_contributions_recorded_before_the_rename_still_verify(self):
        self.add_pr_four(FORMER)
        self.check()

    def test_archive_pr_four_cannot_replace_preserved_intake(self):
        self.add_pr_four(ARCHIVE)
        with self.assertRaisesRegex(ValueError, "Preserved archive intake PR 4"):
            self.check()

    def test_missing_repository_identity_is_rejected(self):
        del self.add_pr_four(CURRENT)["pullRequestRepository"]
        with self.assertRaisesRegex(ValueError, "identify its publication repository"):
            self.check()

    def test_unknown_repository_identity_is_rejected(self):
        self.add_pr_four("https://github.com/AnganSamadder/unrelated")
        with self.assertRaisesRegex(ValueError, "identify its publication repository"):
            self.check()

    def test_neither_name_of_current_repository_can_identify_preserved_intake(self):
        for repository in (CURRENT, FORMER):
            with self.subTest(repository=repository):
                self.summary["preservedIntake"]["pullRequest"] = repository + "/pull/4"
                with self.assertRaisesRegex(ValueError, "Original preserved intake link"):
                    self.check()

    def test_preserved_intake_head_is_immutable(self):
        self.summary["preservedIntake"]["headCommit"] = "0" * 40
        with self.assertRaisesRegex(ValueError, "Original preserved intake head"):
            self.check()


if __name__ == "__main__":
    unittest.main()
