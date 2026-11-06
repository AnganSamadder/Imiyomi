#!/usr/bin/env python3
"""Emit explicit XCTest/Swift Testing exclusions from the shared fixture plan."""
import json
import sys

with open(sys.argv[1]) as source:
    plan = json.load(source)
for target in plan["testTargets"]:
    name = target["target"]["name"]
    if name not in ("WaniKaniTests", "WaniKaniUITests"):
        raise SystemExit("Unexpected fixture test target: " + name)
    for identifier in target.get("skippedTests", []):
        if not isinstance(identifier, str) or not identifier or "\n" in identifier:
            raise SystemExit("Invalid fixture test exclusion.")
        print("-skip-testing:" + name + "/" + identifier)
