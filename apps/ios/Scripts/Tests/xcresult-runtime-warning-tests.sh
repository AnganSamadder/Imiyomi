#!/bin/bash
set -euo pipefail

scripts_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
warning_parser="${scripts_dir}/check-xcresult-runtime-warnings.py"
test_script="${scripts_dir}/test.sh"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

parse_result() {
  local build_results_json="$1"
  shift
  local minimum_unit_tests="$1"
  local minimum_ui_tests="$2"
  python3 "${warning_parser}" \
    --build-results <(printf '%s' "${build_results_json}") \
    --minimum-unit-tests "${minimum_unit_tests}" \
    --minimum-ui-tests "${minimum_ui_tests}"
}

make_result() {
  local unit_count="$1"
  local ui_count="$2"
  python3 - "${unit_count}" "${ui_count}" <<'PY'
import json
import sys

def bundle(name, node_type, prefix, count):
    return {
        "name": name,
        "nodeType": node_type,
        "children": [
            {"name": f"{prefix}_{index}", "nodeType": "Test Case", "result": "Passed"}
            for index in range(count)
        ],
    }

print(json.dumps({"testNodes": [
    bundle("WaniKaniTests", "Unit test bundle", "unit", int(sys.argv[1])),
    bundle("WaniKaniUITests", "UI test bundle", "ui", int(sys.argv[2])),
]}))
PY
}

unit_bundle='{"name":"WaniKaniTests","nodeType":"Unit test bundle","children":[{"name":"UnitSuite","nodeType":"Test Suite","children":[{"name":"test_unit","nodeType":"Test Case","result":"Passed"}]}]}'
ui_bundle='{"name":"WaniKaniUITests","nodeType":"UI test bundle","children":[{"name":"UISuite","nodeType":"Test Suite","children":[{"name":"test_ui","nodeType":"Test Case","result":"Passed"}]}]}'
clean_result="{\"testNodes\":[{\"name\":\"WaniKani\",\"nodeType\":\"Test Plan\",\"children\":[${unit_bundle},${ui_bundle}]}]}"
missing_ui_result="{\"testNodes\":[${unit_bundle}]}"
empty_ui_result="{\"testNodes\":[${unit_bundle},{\"name\":\"WaniKaniUITests\",\"nodeType\":\"UI test bundle\",\"children\":[]}]}"
skipped_ui_bundle='{"name":"WaniKaniUITests","nodeType":"UI test bundle","children":[{"name":"UISuite","nodeType":"Test Suite","children":[{"name":"test_skipped","nodeType":"Test Case","result":"Skipped"}]}]}'
skipped_only_ui_result="{\"testNodes\":[${unit_bundle},${skipped_ui_bundle}]}"
failed_ui_bundle='{"name":"WaniKaniUITests","nodeType":"UI test bundle","children":[{"name":"UISuite","nodeType":"Test Suite","children":[{"name":"test_failed","nodeType":"Test Case","result":"Failed"}]}]}'
failed_ui_result="{\"testNodes\":[${unit_bundle},${failed_ui_bundle}]}"
clean_build_results='{"analyzerWarningCount":0,"warningCount":0,"analyzerWarnings":[],"warnings":[]}'
runtime_warning_build_results='{"analyzerWarningCount":0,"warningCount":1,"analyzerWarnings":[],"warnings":[{"issueType":"Runtime Warning","message":"Invalid frame dimension (negative or non-finite).","targetName":"WaniKaniUITests"}]}'
runtime_analyzer_warning_build_results='{"analyzerWarningCount":1,"warningCount":0,"analyzerWarnings":[{"issueType":"Runtime Warning","message":"Main actor violation","className":"RuntimeIssue"}],"warnings":[]}'
ordinary_warning_build_results='{"analyzerWarningCount":0,"warningCount":1,"analyzerWarnings":[],"warnings":[{"issueType":"Swift Compiler Warning","message":"Unused value"}]}'

printf '%s' "${clean_result}" | parse_result "${clean_build_results}" 1 1 >/dev/null ||
  fail "a complete clean test result was rejected"
printf '%s' "${failed_ui_result}" | parse_result "${clean_build_results}" 1 1 >/dev/null ||
  fail "an executed failed test was mistaken for a skipped test"
printf '%s' "${clean_result}" | parse_result "${ordinary_warning_build_results}" 1 1 >/dev/null ||
  fail "an ordinary build warning was mistaken for a runtime warning"

for invalid_result in '{}' "${missing_ui_result}" "${empty_ui_result}" "${skipped_only_ui_result}"; do
  if printf '%s' "${invalid_result}" | parse_result "${clean_build_results}" 1 1 >/dev/null 2>&1; then
    fail "an empty or incomplete combined test result was accepted"
  fi
done

baseline_result="$(make_result 205 4)"
printf '%s' "${baseline_result}" | parse_result "${clean_build_results}" 205 4 >/dev/null ||
  fail "the retained 205-unit/4-UI baseline was rejected"
for below_threshold_result in "$(make_result 204 4)" "$(make_result 205 3)"; do
  if printf '%s' "${below_threshold_result}" | parse_result "${clean_build_results}" 205 4 >/dev/null 2>&1; then
    fail "a below-baseline result was accepted"
  fi
done

set +e
warning_output="$(printf '%s' "${clean_result}" | parse_result "${runtime_warning_build_results}" 1 1 2>&1)"
warning_status=$?
set -e

[[ "${warning_status}" -ne 0 ]] || fail "a runtime warning was accepted"
rg -q 'WaniKaniUITests: Invalid frame dimension' <<<"${warning_output}" ||
  fail "runtime warning output did not identify its target"

set +e
analyzer_warning_output="$(printf '%s' "${clean_result}" | parse_result "${runtime_analyzer_warning_build_results}" 1 1 2>&1)"
analyzer_warning_status=$?
set -e
[[ "${analyzer_warning_status}" -ne 0 ]] || fail "an analyzer runtime warning was accepted"
rg -q 'RuntimeIssue: Main actor violation' <<<"${analyzer_warning_output}" ||
  fail "analyzer runtime warning output did not identify its class"

for malformed_build_results in \
  '{}' \
  '{"analyzerWarnings":[],"warnings":{}}' \
  '{"analyzerWarnings":[],"warnings":[{"message":"Missing issue type"}]}' \
  '{"analyzerWarnings":[{"issueType":"Runtime Warning"}],"warnings":[]}' \
  '{"analyzerWarnings":[],"warnings":[{"issueType":"","message":"Empty issue type"}]}' \
  '{"analyzerWarnings":[],"warnings":[{"issueType":"Runtime Warning","message":""}]}' \
  '{'; do
  if printf '%s' "${clean_result}" | parse_result "${malformed_build_results}" 1 1 >/dev/null 2>&1; then
    fail "malformed or incomplete build issue data was accepted"
  fi
done

if printf '%s' "${clean_result}" | python3 "${warning_parser}" \
  --build-results '/definitely/missing/build-results.json' \
  --minimum-unit-tests 1 \
  --minimum-ui-tests 1 >/dev/null 2>&1; then
  fail "a missing build-results file was accepted"
fi

rg -q 'Scripts/check-xcresult-runtime-warnings\.sh.*RESULT_BUNDLE' "${test_script}" ||
  fail "the combined test gate does not inspect its fresh result bundle"
rg -q -- '--validate-result-bundle' "${scripts_dir}/check-xcresult-runtime-warnings.sh" ||
  fail "the runtime-warning wrapper does not validate result-bundle identity before inspection"
rg -q 'xcresulttool get build-results' "${scripts_dir}/check-xcresult-runtime-warnings.sh" ||
  fail "the production wrapper does not load build issue data"
rg -q 'xcresulttool get test-results tests' "${scripts_dir}/check-xcresult-runtime-warnings.sh" ||
  fail "the production wrapper does not load the executed test tree"
rg -q -- '--build-results' "${scripts_dir}/check-xcresult-runtime-warnings.sh" ||
  fail "the production wrapper does not pass build issue data to the parser"

# Exercise the real wrapper, supervisor identity check, and parser. Only xcresulttool
# is stubbed; all fixtures and the command stub are disposable test-only files.
temporary_directory="$(cd "$(mktemp -d)" && pwd -P)"
cleanup() {
  find "${temporary_directory}" -depth -delete
}
trap cleanup EXIT
result_bundle="${temporary_directory}/tests.xcresult"
mkdir -p "${temporary_directory}/bin" "${result_bundle}"
cat >"${temporary_directory}/bin/xcrun" <<'SH'
#!/bin/bash
set -euo pipefail
printf '%s\n' "$*" >>"${XCRESULT_STUB_CALLS}"
if [[ "$#" -eq 6 && "$1 $2 $3 $4 $6" == 'xcresulttool get build-results --path --compact' ]]; then
  cat "$5/build-results.json"
elif [[ "$#" -eq 7 && "$1 $2 $3 $4 $5 $7" == 'xcresulttool get test-results tests --path --compact' ]]; then
  cat "$6/tests.json"
else
  echo "Unexpected xcrun arguments: $*" >&2
  exit 64
fi
SH
chmod +x "${temporary_directory}/bin/xcrun"

check_wrapper() {
  local expected_status="$1"
  local description="$2"
  local test_tree="$3"
  local build_results_json="$4"
  local actual_status
  local output
  shift 4
  printf '%s' "${test_tree}" >"${result_bundle}/tests.json"
  printf '%s' "${build_results_json}" >"${result_bundle}/build-results.json"
  : >"${temporary_directory}/xcresult-calls"
  set +e
  # Deliberately invalid identity fixtures must not deny a caller's artifact latch.
  output="$(env -u IOS_FOCUSED_MINIMUM_UNIT_TESTS -u IOS_FOCUSED_MINIMUM_UI_TESTS \
    -u WANIKANI_ARTIFACT_UNSAFE_LATCH_FD -u IOS_EXPECTED_UNIT_TEST_BUNDLE \
    PATH="${temporary_directory}/bin:${PATH}" \
    XCRESULT_STUB_CALLS="${temporary_directory}/xcresult-calls" \
    "$@" "${scripts_dir}/check-xcresult-runtime-warnings.sh" "${result_bundle}" 2>&1)"
  actual_status=$?
  set -e
  [[ "${actual_status}" -eq "${expected_status}" ]] ||
    fail "${description}: expected ${expected_status}, got ${actual_status}: ${output}"
}

integration_result="${missing_ui_result//WaniKaniTests/WaniKaniIntegrationTests}"
check_wrapper 0 'explicit integration target' "${integration_result}" "${clean_build_results}" \
  IOS_EXPECTED_UNIT_TEST_BUNDLE=WaniKaniIntegrationTests \
  IOS_FOCUSED_MINIMUM_UNIT_TESTS=1 IOS_FOCUSED_MINIMUM_UI_TESTS=0
check_wrapper 2 'integration cannot satisfy the ordinary unit target' "${integration_result}" "${clean_build_results}" \
  IOS_FOCUSED_MINIMUM_UNIT_TESTS=1 IOS_FOCUSED_MINIMUM_UI_TESTS=0
check_wrapper 2 'unit cannot satisfy the integration target' "${missing_ui_result}" "${clean_build_results}" \
  IOS_EXPECTED_UNIT_TEST_BUNDLE=WaniKaniIntegrationTests \
  IOS_FOCUSED_MINIMUM_UNIT_TESTS=1 IOS_FOCUSED_MINIMUM_UI_TESTS=0
check_wrapper 0 'focused unit-only exact minimum' "${missing_ui_result}" "${clean_build_results}" \
  IOS_FOCUSED_MINIMUM_UNIT_TESTS=1 IOS_FOCUSED_MINIMUM_UI_TESTS=0
unit_only_result="$(make_result 3 0)"
ui_only_result="{\"testNodes\":[${ui_bundle}]}"
check_wrapper 0 'focused unit-only multiple tests' "${unit_only_result}" "${clean_build_results}" \
  IOS_FOCUSED_MINIMUM_UNIT_TESTS=3 IOS_FOCUSED_MINIMUM_UI_TESTS=0
check_wrapper 0 'focused UI-only exact minimum' "${ui_only_result}" "${clean_build_results}" \
  IOS_FOCUSED_MINIMUM_UNIT_TESTS=0 IOS_FOCUSED_MINIMUM_UI_TESTS=1
check_wrapper 0 'focused combined exact minima' "${clean_result}" "${clean_build_results}" \
  IOS_FOCUSED_MINIMUM_UNIT_TESTS=1 IOS_FOCUSED_MINIMUM_UI_TESTS=1
check_wrapper 0 'focused exceeded minimum' "${unit_only_result}" "${clean_build_results}" \
  IOS_FOCUSED_MINIMUM_UNIT_TESTS=2 IOS_FOCUSED_MINIMUM_UI_TESTS=0

for invalid_tree in '{}' "$(make_result 0 0)" \
  "${missing_ui_result//Passed/Skipped}" \
  "${missing_ui_result//WaniKaniTests/WaniKaniCoreTests}"; do
  check_wrapper 2 'focused unit-only must execute the named target' "${invalid_tree}" "${clean_build_results}" \
    IOS_FOCUSED_MINIMUM_UNIT_TESTS=1 IOS_FOCUSED_MINIMUM_UI_TESTS=0
done
for invalid_tree in '{}' "$(make_result 0 0)" "{\"testNodes\":[${skipped_ui_bundle}]}"; do
  check_wrapper 2 'focused UI-only must execute tests' "${invalid_tree}" "${clean_build_results}" \
    IOS_FOCUSED_MINIMUM_UNIT_TESTS=0 IOS_FOCUSED_MINIMUM_UI_TESTS=1
done
check_wrapper 2 'focused unit count below minimum' "${unit_only_result}" "${clean_build_results}" \
  IOS_FOCUSED_MINIMUM_UNIT_TESTS=4 IOS_FOCUSED_MINIMUM_UI_TESTS=0
check_wrapper 2 'focused UI count below minimum' "${ui_only_result}" "${clean_build_results}" \
  IOS_FOCUSED_MINIMUM_UNIT_TESTS=0 IOS_FOCUSED_MINIMUM_UI_TESTS=2
check_wrapper 0 'executed failures still count; test.sh owns failure status' "${failed_ui_result}" "${clean_build_results}" \
  IOS_FOCUSED_MINIMUM_UNIT_TESTS=1 IOS_FOCUSED_MINIMUM_UI_TESTS=1

# Use a complete baseline so configuration errors cannot pass by failing the count gate.
check_wrapper 64 'missing focused UI expectation' "${baseline_result}" "${clean_build_results}" \
  IOS_FOCUSED_MINIMUM_UNIT_TESTS=1
check_wrapper 64 'missing focused unit expectation' "${baseline_result}" "${clean_build_results}" \
  IOS_FOCUSED_MINIMUM_UI_TESTS=1
for invalid_minimum in '' -1 1.5 abc +1 ' 1' 0x1; do
  check_wrapper 64 'invalid focused unit expectation' "${baseline_result}" "${clean_build_results}" \
    IOS_FOCUSED_MINIMUM_UNIT_TESTS="${invalid_minimum}" IOS_FOCUSED_MINIMUM_UI_TESTS=1
  check_wrapper 64 'invalid focused UI expectation' "${baseline_result}" "${clean_build_results}" \
    IOS_FOCUSED_MINIMUM_UNIT_TESTS=1 IOS_FOCUSED_MINIMUM_UI_TESTS="${invalid_minimum}"
done
for zero in 0 00; do
  check_wrapper 64 'zero/zero focused expectations' "${baseline_result}" "${clean_build_results}" \
    IOS_FOCUSED_MINIMUM_UNIT_TESTS="${zero}" IOS_FOCUSED_MINIMUM_UI_TESTS="${zero}"
done

check_wrapper 1 'focused unit runtime warning' "${missing_ui_result}" "${runtime_warning_build_results}" \
  IOS_FOCUSED_MINIMUM_UNIT_TESTS=1 IOS_FOCUSED_MINIMUM_UI_TESTS=0
check_wrapper 1 'focused UI analyzer runtime warning' "${ui_only_result}" "${runtime_analyzer_warning_build_results}" \
  IOS_FOCUSED_MINIMUM_UNIT_TESTS=0 IOS_FOCUSED_MINIMUM_UI_TESTS=1
check_wrapper 2 'focused malformed warning data' "${missing_ui_result}" \
  '{"analyzerWarnings":[],"warnings":[{"message":"Missing issue type"}]}' \
  IOS_FOCUSED_MINIMUM_UNIT_TESTS=1 IOS_FOCUSED_MINIMUM_UI_TESTS=0
check_wrapper 0 'default 205-unit/4-UI baseline' "${baseline_result}" "${clean_build_results}"
for below_threshold_result in "$(make_result 204 4)" "$(make_result 205 3)"; do
  check_wrapper 2 'default below-baseline rejection' "${below_threshold_result}" "${clean_build_results}"
done

real_result_bundle="${result_bundle}"
result_bundle="${temporary_directory}/linked.xcresult"
ln -s "${real_result_bundle}" "${result_bundle}"
check_wrapper 73 'focused result identity check' "${missing_ui_result}" "${clean_build_results}" \
  IOS_FOCUSED_MINIMUM_UNIT_TESTS=1 IOS_FOCUSED_MINIMUM_UI_TESTS=0
[[ ! -s "${temporary_directory}/xcresult-calls" ]] ||
  fail 'xcresulttool inspected a result bundle before its identity was validated'

echo "XCResult runtime-warning regression tests passed."
