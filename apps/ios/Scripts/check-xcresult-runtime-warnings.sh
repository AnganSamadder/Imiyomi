#!/bin/bash
set -euo pipefail

if [[ "$#" -ne 1 ]]; then
  echo "Usage: $0 <result-bundle.xcresult>" >&2
  exit 64
fi

result_bundle="$1"
scripts_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

python3 "${scripts_dir}/session_supervisor.py" \
  --validate-result-bundle "${result_bundle}"

minimum_unit_tests=205
minimum_ui_tests=4
if [[ -n "${IOS_FOCUSED_MINIMUM_UNIT_TESTS+x}${IOS_FOCUSED_MINIMUM_UI_TESTS+x}" ]]; then
  if ! [[ "${IOS_FOCUSED_MINIMUM_UNIT_TESTS:-}" =~ ^[0-9]+$ &&
    "${IOS_FOCUSED_MINIMUM_UI_TESTS:-}" =~ ^[0-9]+$ ]] ||
    ! [[ "${IOS_FOCUSED_MINIMUM_UNIT_TESTS:-}${IOS_FOCUSED_MINIMUM_UI_TESTS:-}" =~ [1-9] ]]; then
    echo "IOS_FOCUSED_MINIMUM_UNIT_TESTS and IOS_FOCUSED_MINIMUM_UI_TESTS must both be nonnegative integers, with at least one positive." >&2
    exit 64
  fi
  minimum_unit_tests="${IOS_FOCUSED_MINIMUM_UNIT_TESTS}"
  minimum_ui_tests="${IOS_FOCUSED_MINIMUM_UI_TESTS}"
fi

temporary_directory="$(mktemp -d "${TMPDIR:-/tmp}/wanikani-xcresult-check.XXXXXX")"
cleanup() {
  find "${temporary_directory}" -depth -delete
}
trap cleanup EXIT
build_results="${temporary_directory}/build-results.json"

xcrun xcresulttool get build-results \
  --path "${result_bundle}" \
  --compact >"${build_results}"

xcrun xcresulttool get test-results tests \
  --path "${result_bundle}" \
  --compact |
  python3 "${scripts_dir}/check-xcresult-runtime-warnings.py" \
    --build-results "${build_results}" \
    --unit-test-bundle "${IOS_EXPECTED_UNIT_TEST_BUNDLE:-WaniKaniTests}" \
    --minimum-unit-tests "${minimum_unit_tests}" \
    --minimum-ui-tests "${minimum_ui_tests}"
