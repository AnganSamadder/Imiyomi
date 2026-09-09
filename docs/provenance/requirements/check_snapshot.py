#!/usr/bin/env python3
"""Check a publication summary against an exported immutable source inventory."""
import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import re
import sys


def check(snapshot_path, source_path):
    summary = json.loads(snapshot_path.read_text(encoding="utf-8"))
    source_bytes = source_path.read_bytes()
    source = json.loads(source_bytes)
    if summary.get("schemaVersion") != 1 or summary.get("documentKind") != "publication-provenance-summary":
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
    return len(expected)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-inventory", type=Path, required=True,
                        help="Local JSON export from the recorded source checkpoint")
    parser.add_argument("--snapshot", type=Path,
                        default=Path(__file__).with_name("snapshot.json"))
    args = parser.parse_args()
    try:
        count = check(args.snapshot, args.source_inventory)
    except (KeyError, TypeError, ValueError, OSError) as error:
        print(f"Publication summary check failed: {error}", file=sys.stderr)
        return 1
    print(f"Publication summary matches all {count} source requirements and statuses.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
