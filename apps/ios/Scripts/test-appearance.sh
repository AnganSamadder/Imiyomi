#!/bin/bash
set -euo pipefail

# The broad unit target currently includes obsolete tests for retired types.
# Keep production sources and the normal hermetic test wrapper unchanged while
# selecting the appearance tests and their relevant model neighbors at compile time.
scripts_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ios_directory="$(cd "${scripts_directory}/.." && pwd)"
cd "${ios_directory}"
spec_directory="$(mktemp -d "${TMPDIR:-/tmp}/wanikani-appearance-spec.XXXXXX")"
restore_project() {
  local original_status=$?
  trap - EXIT
  if ! make generate; then
    echo "Unable to restore the canonical generated projects." >&2
    exit 1
  fi
  rm -f "${spec_directory}/project.yml"
  rmdir "${spec_directory}"
  exit "${original_status}"
}
trap restore_project EXIT

python3 - "${ios_directory}/project.yml" "${spec_directory}/project.yml" <<'PY'
from pathlib import Path
import sys

source = Path(sys.argv[1]).read_text()
old = "    sources: [WaniKaniTests]\n"
if source.count(old) != 1:
    raise SystemExit("Appearance manifest expected exactly one broad unit source entry.")
tests = [
    "ViewModelTests/ThemeControllerTests.swift",
    "ViewModelTests/AppColorThemeTests.swift",
    "ViewModelTests/ForecastPresentationTests.swift",
    "ModelsTests/ProgressSnapshotTests.swift",
]
replacement = "    sources:\n" + "".join(f"      - WaniKaniTests/{test}\n" for test in tests)
Path(sys.argv[2]).write_text(source.replace(old, replacement))
PY

WANIKANI_INFO_PLIST_BUILD_PATH="WaniKani/App/Info.plist" \
  xcodegen generate --spec "${spec_directory}/project.yml" --project . --project-root .

if [[ "$#" -eq 0 ]]; then
  set -- \
    -only-testing:WaniKaniTests/ThemeControllerTests \
    -only-testing:WaniKaniTests/AppColorThemeTests \
    -only-testing:WaniKaniTests/ForecastPresentationTests \
    -only-testing:WaniKaniTests/ProgressSnapshotTests \
    -only-testing:WaniKaniUITests/AppearanceUITests \
    -only-testing:WaniKaniUITests/WaniKaniUITests/test_settingsThemePicker_persistsAcrossRelaunch
fi
IOS_FOCUSED_MINIMUM_UNIT_TESTS="${IOS_FOCUSED_MINIMUM_UNIT_TESTS:-29}" \
IOS_FOCUSED_MINIMUM_UI_TESTS="${IOS_FOCUSED_MINIMUM_UI_TESTS:-5}" \
  ./Scripts/test.sh "$@"
