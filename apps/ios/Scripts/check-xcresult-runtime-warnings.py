#!/usr/bin/env python3
"""Validate xcresult test scale and fail when runtime warnings are present."""

import argparse
import json
import sys
from pathlib import Path
from typing import Any


REQUIRED_BUNDLES = {
    "WaniKaniTests": "Unit test bundle",
    "WaniKaniIntegrationTests": "Unit test bundle",
    "WaniKaniUITests": "UI test bundle",
}


ISSUE_COLLECTIONS = ("warnings", "analyzerWarnings")


def load_build_results(path: Path) -> dict[str, Any]:
    try:
        with path.open(encoding="utf-8") as build_results_file:
            build_results = json.load(build_results_file)
    except OSError as error:
        raise ValueError(f"Unable to read xcresult build results: {error}") from error
    except json.JSONDecodeError as error:
        raise ValueError(f"Unable to decode xcresult build results: {error}") from error

    if not isinstance(build_results, dict):
        raise ValueError("xcresult build results must be a JSON object")

    for collection_name in ISSUE_COLLECTIONS:
        issues = build_results.get(collection_name)
        if not isinstance(issues, list):
            raise ValueError(f"xcresult build results are missing the {collection_name} issue array")
        for index, issue in enumerate(issues):
            if not isinstance(issue, dict):
                raise ValueError(f"{collection_name}[{index}] must be an issue object")
            issue_type = issue.get("issueType")
            if not isinstance(issue_type, str) or not issue_type.strip():
                raise ValueError(f"{collection_name}[{index}] is missing a non-empty issueType")
            message = issue.get("message")
            if not isinstance(message, str) or not message.strip():
                raise ValueError(f"{collection_name}[{index}] is missing a non-empty message")

    return build_results


def collect_runtime_warnings(build_results: dict[str, Any]) -> list[tuple[str, str]]:
    runtime_warnings: list[tuple[str, str]] = []

    for collection_name in ISSUE_COLLECTIONS:
        for issue in build_results[collection_name]:
            if issue["issueType"] != "Runtime Warning":
                continue
            context = next(
                (
                    issue[key]
                    for key in ("targetName", "className", "sourceURL")
                    if isinstance(issue.get(key), str) and issue[key]
                ),
                collection_name,
            )
            runtime_warnings.append((context, issue["message"]))

    return runtime_warnings


def count_executed_test_cases(node: Any) -> int:
    if isinstance(node, dict):
        is_executed_test = (
            node.get("nodeType") == "Test Case"
            and isinstance(node.get("result"), str)
            and node.get("result") != "Skipped"
        )
        count = 1 if is_executed_test else 0
        return count + sum(count_executed_test_cases(value) for value in node.values())
    if isinstance(node, list):
        return sum(count_executed_test_cases(value) for value in node)
    return 0


def collect_required_bundle_counts(node: Any, counts: dict[str, int]) -> None:
    if isinstance(node, dict):
        name = node.get("name")
        expected_type = REQUIRED_BUNDLES.get(name) if isinstance(name, str) else None
        if expected_type is not None and node.get("nodeType") == expected_type:
            counts[name] += count_executed_test_cases(node.get("children", []))
            return
        for value in node.values():
            collect_required_bundle_counts(value, counts)
    elif isinstance(node, list):
        for value in node:
            collect_required_bundle_counts(value, counts)


def parse_arguments() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument("--build-results", type=Path, required=True)
    parser.add_argument("--minimum-unit-tests", type=int, required=True)
    parser.add_argument("--minimum-ui-tests", type=int, required=True)
    parser.add_argument(
        "--unit-test-bundle", choices=("WaniKaniTests", "WaniKaniIntegrationTests"),
        default="WaniKaniTests",
    )
    return parser.parse_args()


def main() -> int:
    arguments = parse_arguments()
    try:
        build_results = load_build_results(arguments.build_results)
    except ValueError as error:
        print(error, file=sys.stderr)
        return 2

    try:
        result_tree = json.load(sys.stdin)
    except json.JSONDecodeError as error:
        print(f"Unable to decode xcresult test tree: {error}", file=sys.stderr)
        return 2

    bundle_counts = {name: 0 for name in REQUIRED_BUNDLES}
    collect_required_bundle_counts(result_tree, bundle_counts)
    minimum_counts = {
        arguments.unit_test_bundle: arguments.minimum_unit_tests,
        "WaniKaniUITests": arguments.minimum_ui_tests,
    }
    incomplete_bundles = [
        f"{name}={bundle_counts[name]} (minimum {minimum_counts[name]})"
        for name in minimum_counts
        if bundle_counts[name] < minimum_counts[name]
    ]
    if incomplete_bundles:
        print(
            "Combined result is below its executed-test baseline: " + ", ".join(incomplete_bundles),
            file=sys.stderr,
        )
        return 2

    warnings = collect_runtime_warnings(build_results)
    if not warnings:
        print("No runtime warnings found in xcresult build results.")
        return 0

    for context, message in warnings:
        print(f"Runtime warning in {context}: {message}", file=sys.stderr)
    print(f"Found {len(warnings)} runtime warning(s).", file=sys.stderr)
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
