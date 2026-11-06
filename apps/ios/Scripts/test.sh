#!/bin/bash
set -euo pipefail

SCHEME="${IOS_SCHEME:-WaniKani}"
TEST_TIMEOUT_SECONDS="${IOS_TEST_TIMEOUT_SECONDS:-1400}"
SIMULATOR_BOOT_REQUEST_TIMEOUT_SECONDS="${IOS_SIMULATOR_BOOT_REQUEST_TIMEOUT_SECONDS:-${IOS_SIMULATOR_PROBE_TIMEOUT_SECONDS:-15}}"
SIMULATOR_BOOT_READINESS_TIMEOUT_SECONDS="${IOS_SIMULATOR_BOOT_READINESS_TIMEOUT_SECONDS:-${IOS_SIMULATOR_PROBE_TIMEOUT_SECONDS:-90}}"
SIMULATOR_CONTAINER_TIMEOUT_SECONDS="${IOS_SIMULATOR_CONTAINER_TIMEOUT_SECONDS:-${IOS_SIMULATOR_PROBE_TIMEOUT_SECONDS:-15}}"
ORCHESTRATION_BUDGET_SECONDS="${IOS_TEST_ORCHESTRATION_BUDGET_SECONDS:-1800}"
TERMINATION_GRACE_SECONDS="${IOS_TEST_TERMINATION_GRACE_SECONDS:-5}"
DERIVED_DATA_PATH="${IOS_DERIVED_DATA_PATH:-build/DerivedData}"
RESULT_BUNDLE="${IOS_RESULT_BUNDLE:-build/TestResults.xcresult}"
OUTPUT_LOG="${IOS_TEST_OUTPUT_LOG:-build/test-output.txt}"
FIXTURE_STORE_PATH="${IOS_FIXTURE_STORE_PATH:-build/fixtures/default}"
UI_TEST_RUN_ID="${IOS_UI_TEST_RUN_ID:-$(basename "${FIXTURE_STORE_PATH}")}"
APP_BUNDLE_ID="${IOS_TEST_APP_BUNDLE_ID:-com.angansamadder.wanikani}"
if [[ ! "${APP_BUNDLE_ID}" =~ ^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$ ]]; then
  echo "IOS_TEST_APP_BUNDLE_ID must be a bundle identifier." >&2
  exit 64
fi

if [[ ! "${UI_TEST_RUN_ID}" =~ ^[A-Za-z0-9._-]+$ ]] || [[ "${#UI_TEST_RUN_ID}" -gt 128 ]]; then
  echo "IOS_UI_TEST_RUN_ID must use 1-128 letters, numbers, dots, underscores, or hyphens." >&2
  exit 64
fi
for argument in "$@"; do
  if [[ "${argument}" == WANIKANI_UI_TEST_RUN_ID=* \
    && "${argument#WANIKANI_UI_TEST_RUN_ID=}" != "${UI_TEST_RUN_ID}" ]]; then
    echo "WANIKANI_UI_TEST_RUN_ID must match the wrapper's IOS_UI_TEST_RUN_ID." >&2
    exit 64
  fi
done
for timeout_value in \
  "${TEST_TIMEOUT_SECONDS}" \
  "${SIMULATOR_BOOT_REQUEST_TIMEOUT_SECONDS}" \
  "${SIMULATOR_BOOT_READINESS_TIMEOUT_SECONDS}" \
  "${SIMULATOR_CONTAINER_TIMEOUT_SECONDS}" \
  "${ORCHESTRATION_BUDGET_SECONDS}" \
  "${TERMINATION_GRACE_SECONDS}"; do
  if ! [[ "${timeout_value}" =~ ^[1-9][0-9]*$ ]]; then
    echo "iOS test and simulator timeout values must be positive integers." >&2
    exit 64
  fi
done

scripts_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ "${WANIKANI_IOS_TEST_ORCHESTRATED:-0}" != "1" ]]; then
  # The outer layer owns the inner supervisor, not the inner command's separate session. Give
  # the inner supervisor enough time to spend 30s inspecting, apply its configured TERM grace,
  # verify SIGKILL for 5s, reap for 1s, and absorb a 5s scheduling margin before outer escalation.
  outer_termination_grace_seconds=$((TERMINATION_GRACE_SECONDS + 41))
  exec env \
    IOS_TEST_TERMINATION_GRACE_SECONDS="${outer_termination_grace_seconds}" \
    "${scripts_directory}/run-with-timeout.sh" \
    "${ORCHESTRATION_BUDGET_SECONDS}" \
    "${OUTPUT_LOG}.orchestration.log" \
    "complete iOS test orchestration" \
    env \
    IOS_TEST_TERMINATION_GRACE_SECONDS="${TERMINATION_GRACE_SECONDS}" \
    WANIKANI_IOS_TEST_ORCHESTRATED=1 \
    "${scripts_directory}/test.sh" "$@"
fi

# Six inner supervised phases can each require TERM grace, process inspection, SIGKILL
# verification, and leader reaping. The outer supervisor above applies one monotonic 30-minute
# deadline to simulator selection, every inner phase, final warning inspection, and diagnostics.
supervision_cleanup_reserve_seconds=$((6 * (TERMINATION_GRACE_SECONDS + 36)))
designed_orchestration_seconds=$((
  TEST_TIMEOUT_SECONDS +
    SIMULATOR_BOOT_REQUEST_TIMEOUT_SECONDS +
    SIMULATOR_BOOT_READINESS_TIMEOUT_SECONDS +
    (3 * SIMULATOR_CONTAINER_TIMEOUT_SECONDS) +
    supervision_cleanup_reserve_seconds
))
if ((designed_orchestration_seconds > ORCHESTRATION_BUDGET_SECONDS)); then
  echo "Configured iOS test phases require ${designed_orchestration_seconds}s, exceeding the ${ORCHESTRATION_BUDGET_SECONDS}s orchestration budget." >&2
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
  echo "Combined UI tests require IOS_SIMULATOR_UDID or an id-based IOS_DESTINATION." >&2
  exit 64
fi

if [[ ! "${SIMULATOR_UDID}" =~ ^[A-Za-z0-9-]+$ ]]; then
  echo "Invalid simulator UDID for combined UI tests." >&2
  exit 64
fi

mkdir -p \
  "$(dirname "${DERIVED_DATA_PATH}")" \
  "$(dirname "${OUTPUT_LOG}")" \
  "${FIXTURE_STORE_PATH}"

if [[ "${RESULT_BUNDLE}" != *.xcresult ]]; then
  echo "Refusing to replace a result path without an .xcresult suffix: ${RESULT_BUNDLE}" >&2
  exit 64
fi
python3 ./Scripts/session_supervisor.py --remove-result-bundle "${RESULT_BUNDLE}"
export IOS_DERIVED_DATA_PATH="${DERIVED_DATA_PATH}"
export IOS_RESULT_BUNDLE="${RESULT_BUNDLE}"
export IOS_TEST_OUTPUT_LOG="${OUTPUT_LOG}"
export IOS_FIXTURE_STORE_PATH="${FIXTURE_STORE_PATH}"
export IOS_SIMULATOR_UDID="${SIMULATOR_UDID}"
export IOS_UI_TEST_RUN_ID="${UI_TEST_RUN_ID}"

run_simulator_probe() {
  local probe_timeout_seconds="$1"
  local probe_name="$2"
  local probe_description="$3"
  local probe_log="${OUTPUT_LOG}.simulator-${probe_name}.log"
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

record_test_diagnostic() {
  local message="$1"
  local policy_log="${OUTPUT_LOG}.policy.log"
  printf '%s\n' "${message}" >&2
  if ! ./Scripts/run-with-timeout.sh \
    "${SIMULATOR_CONTAINER_TIMEOUT_SECONDS}" \
    "${policy_log}" \
    "test policy diagnostic logging" \
    /usr/bin/printf '%s\n' "${message}" >/dev/null 2>&1; then
    echo "Unable to retain the test policy diagnostic; see console output." >&2
  fi
  return 0
}

if ! raw_probe_state_directory="$(mktemp -d "${TMPDIR:-/tmp}/wanikani-simulator-probes.XXXXXX")"; then
  echo "Unable to create simulator-probe state directory." >&2
  exit 73
fi
probe_state_directory="$(cd "${raw_probe_state_directory}" && pwd -P)"
cleanup_probe_state() {
  find "${probe_state_directory}" -depth -delete
}
trap cleanup_probe_state EXIT

capture_app_container() {
  local probe_name="$1"
  local probe_description="$2"
  local result_file="$3"
  shift 3
  : >"${result_file}"
  run_simulator_probe \
    "${SIMULATOR_CONTAINER_TIMEOUT_SECONDS}" \
    "${probe_name}" \
    "${probe_description}" \
    /bin/bash -c 'result_file="$1"; shift; exec "$@" >"${result_file}"' \
    _ "${result_file}" "$@"
}

read_validated_container_path() {
  local result_file="$1"
  local line_count
  local container_path
  line_count="$(awk 'END { print NR }' "${result_file}")"
  IFS= read -r container_path <"${result_file}" || true
  if [[ "${line_count}" -ne 1 || "${container_path}" != /* ]]; then
    return 65
  fi
  printf '%s\n' "${container_path}"
}

# Boot selected simulator when destination uses explicit UDID.
run_simulator_probe \
  "${SIMULATOR_BOOT_REQUEST_TIMEOUT_SECONDS}" \
  boot \
  "simulator boot request" \
  xcrun simctl boot "${SIMULATOR_UDID}" || true
run_simulator_probe \
  "${SIMULATOR_BOOT_READINESS_TIMEOUT_SECONDS}" \
  bootstatus \
  "simulator boot readiness" \
  xcrun simctl bootstatus "${SIMULATOR_UDID}" -b || true

marker_relative_path="Library/Application Support/WaniKaniUITesting/network-policy-violation-${UI_TEST_RUN_ID}.marker"
preflight_container_result="${probe_state_directory}/preflight-container.txt"
if capture_app_container \
    preflight-container \
    "pre-test app-container inspection" \
    "${preflight_container_result}" \
    xcrun simctl get_app_container \
    "${SIMULATOR_UDID}" \
    "${APP_BUNDLE_ID}" \
    data &&
  app_container_before="$(read_validated_container_path "${preflight_container_result}")"; then
  rm -f "${app_container_before}/${marker_relative_path}"
fi

echo "Running tests for scheme: ${SCHEME}"
test_arguments=(
  test
  -project WaniKani.xcodeproj
  -scheme "${SCHEME}"
  -destination "${DESTINATION}"
  -destination-timeout 120
  -derivedDataPath "${DERIVED_DATA_PATH}"
  -resultBundlePath "${RESULT_BUNDLE}"
  -parallel-testing-enabled NO
  -test-timeouts-enabled YES
  -default-test-execution-time-allowance 90
  -maximum-test-execution-time-allowance 240
  "WANIKANI_UI_TEST_RUN_ID=${UI_TEST_RUN_ID}"
)
if [[ "${SCHEME}" == WaniKani || "${SCHEME}" == WaniKani-Unit ]]; then
  fixture_skips="$(python3 "${scripts_directory}/test-plan-skips.py" "${scripts_directory}/../WaniKani.xctestplan")"
  while IFS= read -r identifier; do
    if [[ -n "${identifier}" ]]; then test_arguments+=("${identifier}"); fi
  done <<<"${fixture_skips}"
fi
set +e
./Scripts/run-with-timeout.sh \
  "${TEST_TIMEOUT_SECONDS}" \
  "${OUTPUT_LOG}" \
  "xcodebuild for ${SCHEME}" \
  xcodebuild "${test_arguments[@]}" "$@"
test_status=$?
set -e

network_policy_status=0
postflight_container_result="${probe_state_directory}/postflight-container.txt"
if ! capture_app_container \
    postflight-container \
    "post-test app-container inspection" \
    "${postflight_container_result}" \
    xcrun simctl get_app_container \
    "${SIMULATOR_UDID}" \
    "${APP_BUNDLE_ID}" \
    data; then
  if [[ "${test_status}" -eq 0 ]]; then
    record_test_diagnostic \
      "Unable to inspect the UI test app container for network-policy violations."
    network_policy_status=1
  fi
elif ! app_container_after="$(read_validated_container_path "${postflight_container_result}")"; then
  if [[ "${test_status}" -eq 0 ]]; then
    record_test_diagnostic \
      "Simulator returned an invalid app-container path for network-policy inspection."
    network_policy_status=1
  fi
elif [[ -e "${app_container_after}/${marker_relative_path}" ]]; then
  record_test_diagnostic "UI test process attempted an external network request."
  network_policy_status=1
fi

if [[ "${test_status}" -ne 0 ]]; then
  exit "${test_status}"
fi
if [[ "${network_policy_status}" -ne 0 ]]; then
  exit "${network_policy_status}"
fi

./Scripts/check-xcresult-runtime-warnings.sh "${RESULT_BUNDLE}"
echo "Tests complete. Results: ${RESULT_BUNDLE}"
