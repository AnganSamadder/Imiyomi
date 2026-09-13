#!/usr/bin/env python3
"""Render parity subgate counts from inventory.json without changing verdicts."""
import argparse
from collections import Counter
import json
from pathlib import Path
import sys


START, END = "<!-- parity-totals:start -->", "<!-- parity-totals:end -->"
PARITY = Path(__file__).resolve().parents[1] / "designs/reference/parity"
FIELDS = {
    "Final verdict": "verdict",
    "Native implementation": "native.status",
    "Website observation": "website.status",
    "Local functional acceptance": "verification.manualSimulator.status",
    "Visual acceptance": "verification.visualComparison.status",
    "Light mode": "verification.lightMode",
    "Dark mode": "verification.darkMode",
    "Dynamic Type": "verification.dynamicType",
    "Accessibility": "verification.accessibility",
    "Automated evidence": "verification.automated.status",
}


def render(items):
    ids = [item["id"] for item in items]
    if any(not item_id for item_id in ids) or len(ids) != len(set(ids)):
        raise ValueError("Inventory IDs must be nonempty and unique")
    lines = [START, f"Inventory items: {len(items)}. Generated from inventory.json; subgate passes are not full verification.", "", "| Measure | Counts |", "| --- | --- |"]
    for label, path in FIELDS.items():
        values = []
        for item in items:
            value = item
            for key in path.split("."):
                value = value[key]
            if not isinstance(value, str) or not value:
                raise ValueError(f"Invalid status for {item['id']}: {path}")
            values.append(value)
        counts = "; ".join(f"{key}: {count}" for key, count in sorted(Counter(values).items()))
        lines.append(f"| {label} | {counts} |")
    return "\n".join(lines + [END])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--inventory", type=Path, default=PARITY / "inventory.json")
    parser.add_argument("--dashboard", type=Path, default=PARITY / "CURRENT_STATUS.md")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--write", action="store_true")
    mode.add_argument("--check", action="store_true")
    args = parser.parse_args()
    try:
        generated = render(json.loads(args.inventory.read_text())["items"])
        if not (args.write or args.check):
            print(generated)
            return 0
        original = args.dashboard.read_text()
        if original.count(START) != 1 or original.count(END) != 1:
            raise ValueError("Dashboard needs exactly one parity-totals marker pair")
        start, end = original.index(START), original.index(END) + len(END)
        if end <= start:
            raise ValueError("Dashboard parity-totals markers are reversed")
        updated = original[:start] + generated + original[end:]
        if args.check and updated != original:
            print("Parity totals are stale. Run parity-status.py --write.", file=sys.stderr)
            return 1
        if args.write and updated != original:
            args.dashboard.write_text(updated)
        print("Parity totals match inventory.json.")
        return 0
    except (OSError, ValueError, KeyError, TypeError) as error:
        print(str(error), file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
