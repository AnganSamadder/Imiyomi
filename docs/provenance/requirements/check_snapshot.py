#!/usr/bin/env python3
"""Check a publication summary against an exported immutable source inventory."""
import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import re
import sys


def check_contributions(summary, changes_path):
    changes = json.loads(changes_path.read_text(encoding="utf-8"))
    if changes.get("sourceCheckpoint") != summary["sourceCheckpoint"]:
        raise ValueError("Change ledger and summary have different source checkpoints")
    if summary.get("contributionMapping", {}).get("path") != "../changes.json":
        raise ValueError("Contribution mapping must reference the change ledger")
    intake = summary.get("preservedIntake", {})
    if intake.get("pullRequest") != "https://github.com/AnganSamadder/wanikani-mobile-archive/pull/4":
        raise ValueError("Original preserved intake link must remain PR 4")
    if intake.get("headCommit") != "32acc53070b743935214ae24b65e3b85d973ba67":
        raise ValueError("Original preserved intake head must remain unchanged")
    inverse = {row["id"]: [] for row in summary["requirements"]}
    seen = set()
    for change in changes["changes"]:
        change_id = change["id"]
        if not isinstance(change_id, str) or not change_id or change_id in seen:
            raise ValueError("Contribution change IDs must be nonempty and unique")
        seen.add(change_id)
        if not isinstance(change.get("scope"), str) or not change["scope"].strip():
            raise ValueError("Each contribution must describe its specific scope")
        commits = change["sourceCommits"]
        if not isinstance(commits, list) or len(set(commits)) != len(commits):
            raise ValueError("Original source commits must be a list without duplicates")
        if any(not isinstance(sha, str) or not re.fullmatch(r"[0-9a-f]{40}", sha)
               for sha in commits):
            raise ValueError("Original source commits must be full SHAs")
        if type(change["pullRequest"]) is not int or change["pullRequest"] <= 0:
            raise ValueError("Each contribution must reference an assigned PR number")
        repository = change.get("pullRequestRepository")
        if repository not in {
            "https://github.com/AnganSamadder/wanikani-mobile-archive",
            "https://github.com/AnganSamadder/Imiyomi",
            # Older ledgers passed via --changes use the previous repository name.
            "https://github.com/AnganSamadder/wanikani-mobile",
        }:
            raise ValueError("Each contribution must identify its publication repository")
        if (repository == "https://github.com/AnganSamadder/wanikani-mobile-archive"
                and change["pullRequest"] == 4):
            raise ValueError("Preserved archive intake PR 4 is not a replacement contribution")
        squash = change["squashCommit"]
        if squash is not None and (not isinstance(squash, str) or
                                   not re.fullmatch(r"[0-9a-f]{40}", squash)):
            raise ValueError("Squash commit must be a full SHA or null while unrecorded")
        requirements = change["requirements"]
        if not isinstance(requirements, list) or len(set(requirements)) != len(requirements):
            raise ValueError("Change requirement references must be a list without duplicates")
        for requirement in requirements:
            if requirement not in inverse:
                raise ValueError("A change references an unknown requirement")
            inverse[requirement].append(change_id)
    for row in summary["requirements"]:
        if "publicationPullRequest" in row:
            raise ValueError("Legacy blanket publicationPullRequest links are not allowed")
        if row.get("contributionChangeIds") != inverse[row["id"]]:
            raise ValueError("Requirement contributions differ from the change ledger")


def check(snapshot_path, source_path, changes_path=None):
    summary = json.loads(snapshot_path.read_text(encoding="utf-8"))
    source_bytes = source_path.read_bytes()
    source = json.loads(source_bytes)
    if summary.get("schemaVersion") != 3 or summary.get("documentKind") != "publication-provenance-summary":
        raise ValueError("Unsupported publication summary format")
    if not re.fullmatch(r"[0-9a-f]{40}", summary.get("sourceCheckpoint", "")):
        raise ValueError("Source checkpoint must be a full commit SHA")
    if hashlib.sha256(source_bytes).hexdigest() != summary.get("sourceInventorySha256"):
        raise ValueError("Source inventory bytes do not match the recorded SHA-256")
    expected = [
        {
            "id": item["id"],
            "title": item["feature"],
            "area": item["category"],
            "status": item["verdict"],
            "nativeStatus": item["native"]["status"],
        }
        for item in source["items"]
    ]
    actual = summary["requirements"]
    if len({row["id"] for row in expected}) != len(expected):
        raise ValueError("Source inventory contains duplicate requirement IDs")
    if len({row["id"] for row in actual}) != len(actual):
        raise ValueError("Publication summary contains duplicate requirement IDs")
    projected = [{key: row[key] for key in expected[0]} for row in actual] if expected else actual
    if projected != expected:
        raise ValueError("Requirement IDs, order, titles, areas, or statuses differ from the source")
    if summary["requirementCount"] != len(expected):
        raise ValueError("Requirement count differs from the source")
    if summary["statusCounts"] != dict(Counter(row["status"] for row in expected)):
        raise ValueError("Status counts differ from the source")
    milestones = summary.get("historicalMilestones", [])
    milestone_ids = {milestone["id"] for milestone in milestones}
    if len(milestone_ids) != len(milestones):
        raise ValueError("Historical milestone IDs must be unique")
    for row in actual:
        if not set(row.get("historicalMilestoneIds", [])).issubset(milestone_ids):
            raise ValueError("A requirement references an unknown historical milestone")
    check_contributions(summary, changes_path or snapshot_path.parent.parent / "changes.json")
    return len(expected)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-inventory", type=Path, required=True,
                        help="Local JSON export from the recorded source checkpoint")
    parser.add_argument("--snapshot", type=Path,
                        default=Path(__file__).with_name("snapshot.json"))
    parser.add_argument("--changes", type=Path,
                        help="Contribution ledger; defaults to ../changes.json beside the snapshot")
    args = parser.parse_args()
    try:
        count = check(args.snapshot, args.source_inventory, args.changes)
    except (KeyError, TypeError, ValueError, OSError) as error:
        print(f"Publication summary check failed: {error}", file=sys.stderr)
        return 1
    print(f"Publication summary matches all {count} source requirements, statuses and contribution mappings.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
