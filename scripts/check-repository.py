#!/usr/bin/env python3
"""Reject private operational files and accidental build artifacts in a PR tree."""
import hashlib
import os
import pathlib
import re
import subprocess
import sys


# The 151 historical records are fixed. Adding a row cannot authorize a new log.
ARCHIVE_SHA256 = "7f74f25b3fd8557856e0798ed79406c8f8aaf47f3874ef2741aa343973acd04a"


def publication_paths():
    # Frozen at 434a291ae with git ls-files --stage -- 'docs/acceptance/*.log'.
    # Compare whole index records: mode, blob ID, merge stage and exact path.
    archive = pathlib.Path(__file__).resolve().parents[1] / "docs/provenance/acceptance-logs.txt"
    snapshot = archive.read_bytes().replace(b"\r\n", b"\n")
    if hashlib.sha256(snapshot).hexdigest() != ARCHIVE_SHA256:
        sys.exit("The historical acceptance log inventory differs from 434a291ae.")
    archived = set(snapshot.splitlines())
    edited_logs = subprocess.check_output([
        "git", "diff", "--name-only", "-z", "--", "docs/acceptance/*.log"
    ]).split(b"\0")
    entries = subprocess.check_output(["git", "ls-files", "--stage", "-z"])
    for entry in entries.split(b"\0"):
        if not entry:
            continue
        name = entry.split(b"\t", 1)[1]
        if entry not in archived or name in edited_logs:
            yield os.fsdecode(name)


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
    # A nested invocation must check every tracked path against the same inventory.
    os.chdir(subprocess.check_output(["git", "rev-parse", "--show-toplevel"]).rstrip(b"\n"))
    bad = violations(publication_paths())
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
