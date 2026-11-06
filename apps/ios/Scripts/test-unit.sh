#!/bin/bash
set -euo pipefail

SCHEME="${IOS_SCHEME:-WaniKani-Unit}"
TEST_TIMEOUT_SECONDS="${IOS_TEST_TIMEOUT_SECONDS:-1200}"
BUILD_FOR_TESTING_TIMEOUT_SECONDS="${IOS_BUILD_FOR_TESTING_TIMEOUT_SECONDS:-1200}"
SIMULATOR_BOOT_REQUEST_TIMEOUT_SECONDS="${IOS_SIMULATOR_BOOT_REQUEST_TIMEOUT_SECONDS:-${IOS_SIMULATOR_PROBE_TIMEOUT_SECONDS:-15}}"
SIMULATOR_BOOT_READINESS_TIMEOUT_SECONDS="${IOS_SIMULATOR_BOOT_READINESS_TIMEOUT_SECONDS:-${IOS_SIMULATOR_PROBE_TIMEOUT_SECONDS:-90}}"
ORCHESTRATION_BUDGET_SECONDS="${IOS_TEST_ORCHESTRATION_BUDGET_SECONDS:-2700}"
TERMINATION_GRACE_SECONDS="${IOS_TEST_TERMINATION_GRACE_SECONDS:-5}"
DERIVED_DATA_PATH="${IOS_DERIVED_DATA_PATH:-build/DerivedData}"
RESULT_BUNDLE="${IOS_RESULT_BUNDLE:-build/UnitTestResults.xcresult}"
OUTPUT_LOG="${IOS_TEST_OUTPUT_LOG:-build/unit-test-output.txt}"
BUILD_LOG="${IOS_BUILD_OUTPUT_LOG:-build/unit-build-for-testing-output.txt}"
FIXTURE_STORE_PATH="${IOS_FIXTURE_STORE_PATH:-build/fixtures/default-unit}"

for timeout_value in \
  "${TEST_TIMEOUT_SECONDS}" \
  "${BUILD_FOR_TESTING_TIMEOUT_SECONDS}" \
  "${SIMULATOR_BOOT_REQUEST_TIMEOUT_SECONDS}" \
  "${SIMULATOR_BOOT_READINESS_TIMEOUT_SECONDS}" \
  "${ORCHESTRATION_BUDGET_SECONDS}" \
  "${TERMINATION_GRACE_SECONDS}"; do
  if ! [[ "${timeout_value}" =~ ^[1-9][0-9]*$ ]]; then
    echo "iOS unit-test timeout values must be positive integers." >&2
    exit 64
  fi
done

scripts_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ "${WANIKANI_IOS_UNIT_TEST_ORCHESTRATED:-0}" != "1" ]]; then
  # The outer process owns one safety state and denial latch across boot probes, build, test,
  # result validation, and every inner supervisor cleanup.
  outer_termination_grace_seconds=$((TERMINATION_GRACE_SECONDS + 41))
  exec env \
    IOS_TEST_TERMINATION_GRACE_SECONDS="${outer_termination_grace_seconds}" \
    "${scripts_directory}/run-with-timeout.sh" \
    "${ORCHESTRATION_BUDGET_SECONDS}" \
    "${OUTPUT_LOG}.orchestration.log" \
    "complete iOS unit-test orchestration" \
    env \
    IOS_TEST_TERMINATION_GRACE_SECONDS="${TERMINATION_GRACE_SECONDS}" \
    WANIKANI_IOS_UNIT_TEST_ORCHESTRATED=1 \
    "${scripts_directory}/test-unit.sh" "$@"
fi

# Four inner phases can each require TERM grace, bounded inspection, SIGKILL verification,
# and leader reaping. Keep their maximum designed runtime within the one outer deadline.
supervision_cleanup_reserve_seconds=$((4 * (TERMINATION_GRACE_SECONDS + 36)))
designed_orchestration_seconds=$((
  TEST_TIMEOUT_SECONDS +
    BUILD_FOR_TESTING_TIMEOUT_SECONDS +
    SIMULATOR_BOOT_REQUEST_TIMEOUT_SECONDS +
    SIMULATOR_BOOT_READINESS_TIMEOUT_SECONDS +
    supervision_cleanup_reserve_seconds
))
if ((designed_orchestration_seconds > ORCHESTRATION_BUDGET_SECONDS)); then
  echo "Configured iOS unit-test phases require ${designed_orchestration_seconds}s, exceeding the ${ORCHESTRATION_BUDGET_SECONDS}s orchestration budget." >&2
  exit 64
fi

if [[ -n "${IOS_DESTINATION:-}" ]]; then
  DESTINATION="${IOS_DESTINATION}"
elif [[ -n "${IOS_SIMULATOR_UDID:-}" ]]; then
  DESTINATION="platform=iOS Simulator,id=${IOS_SIMULATOR_UDID}"
else
  DESTINATION="$(./Scripts/select-simulator.sh)"
fi

if [[ -n "${IOS_SIMULATOR_UDID:-}" ]]; then
  SIMULATOR_UDID="${IOS_SIMULATOR_UDID}"
elif [[ "${DESTINATION}" == *"id="* ]]; then
  SIMULATOR_UDID="${DESTINATION##*id=}"
  SIMULATOR_UDID="${SIMULATOR_UDID%%,*}"
else
  SIMULATOR_UDID=""
fi

mkdir -p \
  "$(dirname "${DERIVED_DATA_PATH}")" \
  "$(dirname "${OUTPUT_LOG}")" \
  "$(dirname "${BUILD_LOG}")" \
  "${FIXTURE_STORE_PATH}"

if [[ "${RESULT_BUNDLE}" != *.xcresult ]]; then
  echo "Refusing to replace a result path without an .xcresult suffix: ${RESULT_BUNDLE}" >&2
  exit 64
fi
python3 ./Scripts/session_supervisor.py --remove-result-bundle "${RESULT_BUNDLE}"
export IOS_DERIVED_DATA_PATH="${DERIVED_DATA_PATH}"
export IOS_RESULT_BUNDLE="${RESULT_BUNDLE}"
export IOS_TEST_OUTPUT_LOG="${OUTPUT_LOG}"
export IOS_BUILD_OUTPUT_LOG="${BUILD_LOG}"
export IOS_FIXTURE_STORE_PATH="${FIXTURE_STORE_PATH}"
export IOS_SIMULATOR_UDID="${SIMULATOR_UDID}"

run_unit_simulator_probe() {
  local probe_timeout_seconds="$1"
  local probe_name="$2"
  local probe_description="$3"
  local probe_log="${BUILD_LOG}.simulator-${probe_name}.log"
  local probe_status
  shift 3

  echo "${probe_description} (up to ${probe_timeout_seconds}s; log: ${probe_log})..." >&2
  if ./Scripts/run-with-timeout.sh \
    "${probe_timeout_seconds}" \
    "${probe_log}" \
    "${probe_description}" \
    "$@" >/dev/null 2>&1; then
    return 0
  else
    probe_status=$?
  fi
  echo "${probe_description} ended with status ${probe_status}; continuing. See ${probe_log}." >&2
  return "${probe_status}"
}

if [[ -n "${SIMULATOR_UDID}" ]]; then
  run_unit_simulator_probe \
    "${SIMULATOR_BOOT_REQUEST_TIMEOUT_SECONDS}" \
    boot \
    "unit-test simulator boot request" \
    xcrun simctl boot "${SIMULATOR_UDID}" || true
  run_unit_simulator_probe \
    "${SIMULATOR_BOOT_READINESS_TIMEOUT_SECONDS}" \
    bootstatus \
    "unit-test simulator boot readiness" \
    xcrun simctl bootstatus "${SIMULATOR_UDID}" -b || true
fi

echo "Running unit tests for scheme: ${SCHEME}"
echo "Step 1/2: build-for-testing"
build_sentinel="$(mktemp "${BUILD_LOG}.started.XXXXXX")"
trap 'rm -f "${build_sentinel}"' EXIT
./Scripts/run-with-timeout.sh \
  "${BUILD_FOR_TESTING_TIMEOUT_SECONDS}" \
  "${BUILD_LOG}" \
  "build-for-testing for ${SCHEME}" \
  xcodebuild build-for-testing \
  -project WaniKani.xcodeproj \
  -scheme "${SCHEME}" \
  -destination "${DESTINATION}" \
  -destination-timeout 120 \
  -derivedDataPath "${DERIVED_DATA_PATH}" \
  -maximum-parallel-testing-workers 1 \
  -parallel-testing-enabled NO \
  "$@"

test_run_paths=()
while IFS= read -r test_run_path; do
  test_run_paths+=("${test_run_path}")
done < <(find "${DERIVED_DATA_PATH}/Build/Products" -maxdepth 1 \
  -name "${SCHEME}_*iphonesimulator*.xctestrun" -newer "${build_sentinel}")
if [[ "${#test_run_paths[@]}" -ne 1 ]]; then
  echo "Expected one fresh .xctestrun for ${SCHEME}; found ${#test_run_paths[@]}." >&2
  exit 1
fi
XCTESTRUN_PATH="${test_run_paths[0]}"

echo "Step 2/2: test-without-building using ${XCTESTRUN_PATH}"
test_arguments=(
  test-without-building
  -xctestrun "${XCTESTRUN_PATH}"
  -destination "${DESTINATION}"
  -resultBundlePath "${RESULT_BUNDLE}"
  -parallel-testing-enabled NO
  -test-timeouts-enabled YES
  -default-test-execution-time-allowance 60
  -maximum-test-execution-time-allowance 180
  -only-testing:WaniKaniTests
)
# Xcode 26 does not reliably apply method-level Swift Testing plan exclusions.
# Keep the plan authoritative and enforce the same exclusions on the command.
if [[ "${SCHEME}" == WaniKani || "${SCHEME}" == WaniKani-Unit ]]; then
  fixture_skips="$(python3 "${scripts_directory}/test-plan-skips.py" "${scripts_directory}/../WaniKani.xctestplan")"
  while IFS= read -r identifier; do
    if [[ -n "${identifier}" ]]; then test_arguments+=("${identifier}"); fi
  done <<<"${fixture_skips}"
fi
./Scripts/run-with-timeout.sh \
  "${TEST_TIMEOUT_SECONDS}" \
  "${OUTPUT_LOG}" \
  "xcodebuild for ${SCHEME}" \
  xcodebuild "${test_arguments[@]}" "$@"

# Unit-only runs retain the ordinary unit minimum and require no UI cases.
# A focused run must still supply both explicit minima to the shared validator.
if [[ -z "${IOS_FOCUSED_MINIMUM_UNIT_TESTS+x}${IOS_FOCUSED_MINIMUM_UI_TESTS+x}" ]]; then
  export IOS_FOCUSED_MINIMUM_UNIT_TESTS=205
  export IOS_FOCUSED_MINIMUM_UI_TESTS=0
fi
./Scripts/check-xcresult-runtime-warnings.sh "${RESULT_BUNDLE}"
echo "Unit tests complete. Results: ${RESULT_BUNDLE}"
