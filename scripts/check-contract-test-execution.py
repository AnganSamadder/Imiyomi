#!/usr/bin/env python3
"""Reject successful test commands that did not complete a contract test."""

from pathlib import Path
import re
import sys


def has_completed_contract_test(output: str) -> bool:
    output = re.sub(r"\x1b\[[0-?]*[ -/]*[@-~]", "", output)
    xctest_completed = re.search(r"^Test Case .+ passed \(", output, re.MULTILINE)
    swift_testing_completed = (
        re.search(r"^[✔✓] Test (?!run with ).+ passed after ", output, re.MULTILINE)
        and re.search(
            r"^[✔✓] Test run with [1-9][0-9]* tests?(?: in [1-9][0-9]* suites?)? passed after ",
            output,
            re.MULTILINE,
        )
    )
    return bool(xctest_completed or swift_testing_completed)


if __name__ == "__main__":
    if not has_completed_contract_test(Path(sys.argv[1]).read_text()):
        raise SystemExit("No completed contract test cases; refusing a zero-start or skipped-only pass.")
