#!/usr/bin/env python3
"""Reject private operational files and accidental build artifacts in a PR tree."""
import os
import pathlib
import re
import subprocess
import sys


def violations(paths):
    rejected = []
    private_parts = {".local", ".worktrees", ".codex", ".cursor", ".sisyphus", "node_modules", "DerivedData", "xcuserdata", ".build", ".gradle", ".turbo", "__pycache__", "build"}
    artifact_suffixes = {".xcresult", ".xcarchive", ".ipa", ".keystore", ".jks", ".p12", ".mobileprovision", ".xcuserstate", ".pyc", ".log"}
    for name in paths:
        path = pathlib.PurePosixPath(name)
        if private_parts.intersection(path.parts) or any(pathlib.PurePosixPath(part).suffix in artifact_suffixes for part in path.parts):
            rejected.append(name)
        elif (path.name.startswith("rollout-") and path.suffix == ".jsonl") or path.name in {".DS_Store", "local.properties", "test_output.txt"} or (path.name.startswith(".env") and path.name not in {".env.example", ".env.template"}):
            rejected.append(name)
    return rejected


def main():
    paths = subprocess.check_output(["git", "ls-files", "-z"]).decode().split("\0")
    bad = violations(filter(None, paths))
    for name in bad:
        print(f"Excluded publication artifact: {name}", file=sys.stderr)
    if bad:
        return 1
    base = os.environ.get("BASE_SHA", "")
    if base and base != "0" * 40:
        if not re.fullmatch(r"[0-9a-f]{40}", base):
            raise ValueError("BASE_SHA must be a full commit SHA")
        subprocess.run(["git", "diff", "--check", base, "HEAD"], check=True)
    else:
        subprocess.run(["git", "show", "--format=", "--check", "HEAD"], check=True)
    print("Tracked publication contents passed. Application acceptance is checked separately.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
