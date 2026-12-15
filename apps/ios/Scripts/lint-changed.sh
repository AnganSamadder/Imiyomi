#!/bin/bash
set -euo pipefail

python3 "$(dirname "${BASH_SOURCE[0]}")/check-adaptive-foregrounds.py"

if ! command -v swiftlint >/dev/null 2>&1; then
  echo "SwiftLint is required. Install it with: brew install swiftlint" >&2
  exit 1
fi

repository_root="$(git rev-parse --show-toplevel)"
cd "${repository_root}"

base_ref="${IOS_LINT_BASE_REF:-}"
if [[ -z "${base_ref}" && -n "${GITHUB_BASE_REF:-}" ]]; then
  base_ref="origin/${GITHUB_BASE_REF}"
fi
base_ref="${base_ref:-HEAD^}"

if ! git rev-parse --verify "${base_ref}^{commit}" >/dev/null 2>&1; then
  echo "Unable to resolve SwiftLint base revision: ${base_ref}" >&2
  exit 1
fi

# Both queries need the original and new paths. Passing only destinations to the
# patch query makes Git report every line of a renamed file as an addition.
swift_diff=(--find-renames --diff-filter=ACMR "${base_ref}...HEAD" -- '*.swift')
swift_files=()
while IFS= read -r swift_file; do
  [[ -n "${swift_file}" ]] && swift_files+=("${swift_file}")
done < <(git diff --name-only "${swift_diff[@]}")

if [[ "${#swift_files[@]}" -eq 0 ]]; then
  echo "No changed Swift lines to lint."
  exit 0
fi

temporary_dir="$(mktemp -d)"
cleanup() {
  find "${temporary_dir}" -depth -delete
}
trap cleanup EXIT

diff_file="${temporary_dir}/changes.diff"
violations_file="${temporary_dir}/violations.json"
git diff --unified=0 --no-color "${swift_diff[@]}" >"${diff_file}"

# The repository recovery snapshot has known legacy violations. Downgrade them
# for collection, then fail only when a violation lands on a newly added line.
swiftlint lint \
  --lenient \
  --quiet \
  --reporter json \
  "${swift_files[@]}" >"${violations_file}"

python3 - "${repository_root}" "${diff_file}" "${violations_file}" <<'PY'
import json
import pathlib
import re
import sys

repository_root = pathlib.Path(sys.argv[1]).resolve()
diff_lines = pathlib.Path(sys.argv[2]).read_text().splitlines()
violations = json.loads(pathlib.Path(sys.argv[3]).read_text())

added_lines: dict[str, set[int]] = {}
current_file: str | None = None
hunk_pattern = re.compile(r"@@ -\d+(?:,\d+)? \+(\d+)(?:,(\d+))? @@")

for diff_line in diff_lines:
    if diff_line.startswith("+++ b/"):
        current_file = diff_line[6:]
        added_lines.setdefault(current_file, set())
        continue
    if current_file is None or not diff_line.startswith("@@"):
        continue
    match = hunk_pattern.search(diff_line)
    if match is None:
        continue
    start = int(match.group(1))
    count = int(match.group(2) or "1")
    added_lines[current_file].update(range(start, start + count))

new_violations = []
for violation in violations:
    line = violation.get("line")
    file_value = violation.get("file")
    if not isinstance(line, int) or not isinstance(file_value, str):
        continue
    try:
        relative_file = str(pathlib.Path(file_value).resolve().relative_to(repository_root))
    except ValueError:
        continue
    if line in added_lines.get(relative_file, set()):
        new_violations.append((relative_file, line, violation))

for relative_file, line, violation in sorted(
    new_violations,
    key=lambda item: (item[0], item[1], item[2].get("character", 1), item[2].get("rule_id", "")),
):
    column = violation.get("character", 1)
    severity = violation.get("severity", "warning")
    reason = violation.get("reason", "SwiftLint violation")
    rule_id = violation.get("rule_id", "unknown")
    print(f"{relative_file}:{line}:{column}: {severity}: {reason} ({rule_id})")

if new_violations:
    print(f"Found {len(new_violations)} SwiftLint violation(s) on added lines.", file=sys.stderr)
    raise SystemExit(1)

print(f"SwiftLint found no violations on added lines across {len(added_lines)} changed file(s).")
PY
