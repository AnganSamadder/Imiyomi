#!/bin/bash
set -euo pipefail

# The broad unit target currently includes obsolete tests for retired types.
# Keep production sources and the normal hermetic test wrapper unchanged while
# selecting the appearance tests and their relevant model neighbors at compile time.
scripts_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ios_directory="$(cd "${scripts_directory}/.." && pwd)"
cd "${ios_directory}"
spec_directory="$(mktemp -d "${TMPDIR:-/tmp}/wanikani-appearance-spec.XXXXXX")"
active_child_pid=""
cancellation_status=0

request_cancellation() {
  cancellation_status="$1"
  # Latch the first signal. A second signal must not interrupt the child's drain.
  trap '' HUP INT TERM
  if [[ -n "${active_child_pid}" ]]; then
    # TERM reaches background commands even when the shell inherited ignored INT.
    # test.sh's existing supervisor owns and drains its native process session.
    kill -TERM "${active_child_pid}" 2>/dev/null || true
  fi
}
trap 'request_cancellation 129' HUP
trap 'request_cancellation 130' INT
trap 'request_cancellation 143' TERM

run_owned_command() {
  if [[ "${cancellation_status}" -ne 0 ]]; then
    return "${cancellation_status}"
  fi
  "$@" &
  active_child_pid=$!
  # A signal may arrive between spawning the child and recording its PID.
  if [[ "${cancellation_status}" -ne 0 ]]; then
    kill -TERM "${active_child_pid}" 2>/dev/null || true
  fi
  local command_status=0
  wait "${active_child_pid}" || command_status=$?
  if [[ "${cancellation_status}" -ne 0 ]]; then
    # A trapped signal interrupts wait before the child exits. Reap it before
    # restoring the project; repeated cancellation signals are already ignored.
    wait "${active_child_pid}" || true
    command_status="${cancellation_status}"
  fi
  active_child_pid=""
  return "${command_status}"
}

restore_project() {
  local original_status=$?
  trap - EXIT
  trap '' HUP INT TERM
  if [[ -n "${active_child_pid}" ]]; then
    kill -TERM "${active_child_pid}" 2>/dev/null || true
    wait "${active_child_pid}" || true
  fi
  if [[ "${cancellation_status}" -ne 0 ]]; then
    original_status="${cancellation_status}"
  fi
  if ! make generate; then
    echo "Unable to restore the canonical generated projects." >&2
    if [[ "${original_status}" -eq 0 ]]; then original_status=1; fi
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
    "PresentationTests/AdaptiveForegroundTests.swift",
    "ViewModelTests/StudyContentPresentationTests.swift",
]
replacement = "    sources:\n" + "".join(f"      - WaniKaniTests/{test}\n" for test in tests)
Path(sys.argv[2]).write_text(source.replace(old, replacement))
PY

run_owned_command env WANIKANI_INFO_PLIST_BUILD_PATH="WaniKani/App/Info.plist" \
  xcodegen generate --spec "${spec_directory}/project.yml" --project . --project-root .

if [[ "$#" -eq 0 ]]; then
  set -- \
    -only-testing:WaniKaniTests/ThemeControllerTests \
    -only-testing:WaniKaniTests/AppColorThemeTests \
    -only-testing:WaniKaniTests/ForecastPresentationTests \
    -only-testing:WaniKaniTests/ProgressSnapshotTests \
    -only-testing:WaniKaniTests/AdaptiveForegroundTests \
    -only-testing:WaniKaniTests/StudyContentPresentationTests \
    -only-testing:WaniKaniUITests/AppearanceUITests \
    -only-testing:WaniKaniUITests/WaniKaniUITests/test_settingsThemePicker_persistsAcrossRelaunch
fi
run_owned_command env IOS_FOCUSED_MINIMUM_UNIT_TESTS="${IOS_FOCUSED_MINIMUM_UNIT_TESTS:-39}" \
IOS_FOCUSED_MINIMUM_UI_TESTS="${IOS_FOCUSED_MINIMUM_UI_TESTS:-7}" \
  ./Scripts/test.sh "$@"
