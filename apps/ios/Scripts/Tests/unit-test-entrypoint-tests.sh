#!/bin/bash
set -euo pipefail

scripts_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
temporary_directory="$(cd "$(mktemp -d)" && pwd -P)"
trap 'find "${temporary_directory}" -depth -delete' EXIT
mkdir -p "${temporary_directory}/bin"

# Exercise the real unit wrapper, supervisors and result validator without Xcode.
cat >"${temporary_directory}/bin/xcodebuild" <<'SH'
#!/bin/bash
set -euo pipefail
if [[ "$1" == build-for-testing ]]; then
  mkdir -p "${IOS_DERIVED_DATA_PATH}/Build/Products"
  if [[ "${UNIT_STUB_STALE_ARTIFACT:-0}" == 1 ]]; then exit 0; fi
  touch "${IOS_DERIVED_DATA_PATH}/Build/Products/WaniKani-Unit_iphonesimulator-stub.xctestrun"
else
  if [[ "${UNIT_STUB_EXPECT_APP_NAMESPACE:-0}" == 1 ]]; then
    python3 - "$@" <<'PYTHON'
import os
import sys
values = [value.split("=", 1)[1] for value in sys.argv[1:] if value.startswith("WANIKANI_UI_TEST_RUN_ID=")]
assert values and all(value == os.environ["IOS_UI_TEST_RUN_ID"] for value in values), values
PYTHON
  fi
  if [[ "${UNIT_STUB_EXPECT_FIXTURE_SKIPS:-0}" == 1 ]]; then
    python3 - "$@" <<'PYTHON'
import sys
arguments = sys.argv[1:]
assert "-skip-testing:WaniKaniTests/RootFactoryScenarioIsolationTests/productionBootstrapRecordsOnlySuccessfulSync()" in arguments
assert "-skip-testing:WaniKaniTests/RootFactoryScenarioIsolationTests/failedSyncKeepsTheLastImmutableDisplaySnapshot()" in arguments
assert "-skip-testing:WaniKaniTests/CommunityAuthSessionStoreTests" in arguments
PYTHON
  fi
  if [[ "${UNIT_STUB_EXPECT_COMPONENT_SELECTION:-0}" != 0 ]]; then
    python3 - "$@" <<'PYTHON'
import os
import sys
selectors = [arg for arg in sys.argv[1:] if arg.startswith("-only-testing:")]
assert not any(arg.startswith("-skip-testing:") for arg in sys.argv[1:]), sys.argv
if os.environ["UNIT_STUB_EXPECT_COMPONENT_SELECTION"] == "focused":
    assert selectors == ["-only-testing:WaniKaniTests/RootFactoryScenarioIsolationTests/productionBootstrapRecordsOnlySuccessfulSync()"], selectors
else:
    assert len(selectors) == 40, selectors
    assert "-only-testing:WaniKaniTests/SubjectSearchRefinementRepositoryTests/test_searchRefinementReadsCompleteCommittedCatalogBeforeCapping" in selectors
    assert "-only-testing:WaniKaniTests/SubjectSearchRefinementRepositoryTests/test_searchPagingRevalidatesCommittedCatalogAndAssignmentStage" in selectors
    assert (
        "-only-testing:WaniKaniTests/PreferencesManagerTests/"
        "test_atomicFileStore_fullSavePreservesAFormatPromotedByAnotherWriter"
    ) in selectors
    assert "-only-testing:WaniKaniTests/RootFactoryScenarioIsolationTests/productionBootstrapRecordsOnlySuccessfulSync()" in selectors
    assert "-only-testing:WaniKaniTests/RootFactoryScenarioIsolationTests/failedSyncKeepsTheLastImmutableDisplaySnapshot()" in selectors
PYTHON
  fi
  mkdir -p "${IOS_RESULT_BUNDLE}"
  if [[ "${UNIT_STUB_CREATE_MARKER:-0}" == 1 ]]; then
    marker_directory="${UNIT_STUB_APP_CONTAINER}/Library/Application Support/WaniKaniUITesting"
    mkdir -p "${marker_directory}"
    touch "${marker_directory}/network-policy-violation-${IOS_UI_TEST_RUN_ID}.marker"
  fi
  exit "${UNIT_STUB_TEST_STATUS:-0}"
fi
SH
cat >"${temporary_directory}/bin/xcrun" <<'SH'
#!/bin/bash
set -euo pipefail
if [[ "$1 $2 $3" == 'xcresulttool get build-results' ]]; then
  if [[ "${UNIT_STUB_RUNTIME_WARNING:-0}" == 1 ]]; then
    printf '%s' '{"analyzerWarnings":[],"warnings":[{"issueType":"Runtime Warning","message":"Synthetic runtime warning"}]}'
  else
    printf '%s' '{"analyzerWarnings":[],"warnings":[]}'
  fi
elif [[ "$1 $2 $3 $4" == 'xcresulttool get test-results tests' ]]; then
  python3 - <<'PY'
import json
import os
print(json.dumps({"testNodes": [{"name": "WaniKaniTests", "nodeType": "Unit test bundle", "children": [
    {"nodeType": "Test Case", "result": os.environ.get("UNIT_STUB_RESULT", "Passed")}
    for _ in range(int(os.environ.get("UNIT_STUB_COUNT", "205")))
]}]}))
PY
elif [[ "$1 $2" == 'simctl get_app_container' ]]; then
  [[ "$4" == "${UNIT_EXPECTED_APP_BUNDLE_ID}" ]] || exit 65
  printf '%s\n' "${UNIT_STUB_APP_CONTAINER}"
elif [[ "$1 $2" == 'simctl boot' || "$1 $2" == 'simctl bootstatus' ]]; then
  exit 0
else
  exit 64
fi
SH
chmod +x "${temporary_directory}/bin/"*

check_unit_wrapper() {
  local expected_status="$1"
  local description="$2"
  shift 2
  local actual_status=0
  (
    cd "${scripts_dir}/.."
    env -u IOS_FOCUSED_MINIMUM_UNIT_TESTS -u IOS_FOCUSED_MINIMUM_UI_TESTS \
      -u WANIKANI_ARTIFACT_UNSAFE_LATCH_FD -u IOS_ARTIFACT_SAFETY_STATE \
      -u IOS_SIMULATOR_UDID -u IOS_SCHEME \
      PATH="${temporary_directory}/bin:${PATH}" \
      IOS_DESTINATION='platform=iOS Simulator,name=Stub' \
      IOS_DERIVED_DATA_PATH="${temporary_directory}/derived" \
      IOS_RESULT_BUNDLE="${temporary_directory}/unit.xcresult" \
      IOS_TEST_OUTPUT_LOG="${temporary_directory}/unit.log" \
      IOS_BUILD_OUTPUT_LOG="${temporary_directory}/build.log" \
      IOS_FIXTURE_STORE_PATH="${temporary_directory}/fixtures" \
      UNIT_STUB_EXPECT_FIXTURE_SKIPS=1 \
      "$@" "${scripts_dir}/test-unit.sh" -quiet
  ) >"${temporary_directory}/output.log" 2>&1 || actual_status=$?
  if [[ "${actual_status}" -ne "${expected_status}" ]]; then
    cat "${temporary_directory}/output.log" >&2
    echo "FAIL: ${description}: expected ${expected_status}, got ${actual_status}" >&2
    exit 1
  fi
}

check_unit_wrapper 0 'ordinary unit minimum'
check_unit_wrapper 2 'below ordinary unit minimum' UNIT_STUB_COUNT=204
check_unit_wrapper 2 'zero-start tests' UNIT_STUB_COUNT=0
check_unit_wrapper 2 'skipped cases do not count' UNIT_STUB_RESULT=Skipped
check_unit_wrapper 1 'runtime warning' UNIT_STUB_RUNTIME_WARNING=1
check_unit_wrapper 42 'test failure status propagates' UNIT_STUB_TEST_STATUS=42
check_unit_wrapper 0 'explicit focused unit minimum' UNIT_STUB_COUNT=1 \
  IOS_FOCUSED_MINIMUM_UNIT_TESTS=1 IOS_FOCUSED_MINIMUM_UI_TESTS=0
check_unit_wrapper 64 'incomplete focused expectations' IOS_FOCUSED_MINIMUM_UNIT_TESTS=1
check_unit_wrapper 1 'stale test artifact cannot be reused' UNIT_STUB_STALE_ARTIFACT=1

# The component host must inspect its own container, including when a test
# catches a blocked transport error and xcodebuild itself returns success.
mkdir -p "${temporary_directory}/component-container"
check_app_wrapper() {
  local expected_status="$1"
  local selection_mode="$2"
  shift 2
  local actual_status=0
  local wrapper_arguments=(-quiet)
  local wrapper_script="${scripts_dir}/test-native-contracts.sh"
  local component_selection="${selection_mode}"
  local expects_fixture_skips=0
  local expected_bundle_id=com.angansamadder.wanikani.componentcontracts
  if [[ "${selection_mode}" == fixture* ]]; then
    wrapper_script="${scripts_dir}/test.sh"
    component_selection=0
    expects_fixture_skips=1
    expected_bundle_id=com.angansamadder.wanikani
  fi
  if [[ "${selection_mode}" == fixture-conflict ]]; then
    wrapper_arguments+=('WANIKANI_UI_TEST_RUN_ID=conflicting-namespace')
  fi
  if [[ "${selection_mode}" == focused ]]; then
    wrapper_arguments+=('-only-testing:WaniKaniTests/RootFactoryScenarioIsolationTests/productionBootstrapRecordsOnlySuccessfulSync()')
  fi
  (
    cd "${scripts_dir}/.."
    env -u IOS_DESTINATION -u IOS_FOCUSED_MINIMUM_UNIT_TESTS \
      -u IOS_FOCUSED_MINIMUM_UI_TESTS -u WANIKANI_ARTIFACT_UNSAFE_LATCH_FD \
      -u IOS_ARTIFACT_SAFETY_STATE \
      PATH="${temporary_directory}/bin:${PATH}" \
      IOS_SIMULATOR_UDID=STUB-UDID \
      IOS_DERIVED_DATA_PATH="${temporary_directory}/component-derived" \
      IOS_RESULT_BUNDLE="${temporary_directory}/component.xcresult" \
      IOS_TEST_OUTPUT_LOG="${temporary_directory}/component.log" \
      IOS_FIXTURE_STORE_PATH="${temporary_directory}/component-fixtures" \
      IOS_SCHEME=WaniKani \
      UNIT_STUB_EXPECT_APP_NAMESPACE=1 \
      UNIT_STUB_EXPECT_COMPONENT_SELECTION="${component_selection}" \
      UNIT_STUB_EXPECT_FIXTURE_SKIPS="${expects_fixture_skips}" \
      UNIT_EXPECTED_APP_BUNDLE_ID="${expected_bundle_id}" \
      UNIT_STUB_APP_CONTAINER="${temporary_directory}/component-container" \
      "$@" /bin/bash "${wrapper_script}" "${wrapper_arguments[@]}"
  ) >"${temporary_directory}/output.log" 2>&1 || actual_status=$?
  if [[ "${actual_status}" -ne "${expected_status}" ]]; then
    cat "${temporary_directory}/output.log" >&2
    echo "FAIL: component wrapper: expected ${expected_status}, got ${actual_status}" >&2
    exit 1
  fi
}
check_app_wrapper 0 ordinary
check_app_wrapper 1 ordinary UNIT_STUB_CREATE_MARKER=1
check_app_wrapper 0 focused IOS_FOCUSED_MINIMUM_UNIT_TESTS=1 IOS_FOCUSED_MINIMUM_UI_TESTS=0
check_app_wrapper 0 fixture IOS_FOCUSED_MINIMUM_UNIT_TESTS=1 IOS_FOCUSED_MINIMUM_UI_TESTS=0
check_app_wrapper 64 fixture-conflict IOS_FOCUSED_MINIMUM_UNIT_TESTS=1 IOS_FOCUSED_MINIMUM_UI_TESTS=0
echo 'Unit entry-point regression tests passed.'
