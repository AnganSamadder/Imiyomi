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
    --minimum-unit-tests 205 \
    --minimum-ui-tests 4
