#!/bin/bash
set -euo pipefail

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
workflow="${repository_root}/.github/workflows/ci.yml"
gate_script="${repository_root}/apps/ios/Scripts/ci-gate.sh"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

extract_job() {
  local job_name="$1"
  awk -v heading="  ${job_name}:" '
    $0 == heading { in_job = 1 }
    in_job && $0 ~ /^  [a-zA-Z0-9_-]+:$/ && $0 != heading { exit }
    in_job { print }
  ' "${workflow}"
}

extract_step() {
  local job="$1"
  local step_name="$2"
  awk -v heading="      - name: ${step_name}" '
    $0 == heading { in_step = 1 }
    in_step && $0 ~ /^      - name:/ && $0 != heading { exit }
    in_step { print }
  ' <<<"${job}"
}

ci_gate_job="$(extract_job ci-gate)"
packages_job="$(extract_job packages)"
android_job="$(extract_job android)"
ios_job="$(extract_job ios)"
filter_job="$(extract_job filter)"
coverage_job="$(extract_job ios-coverage)"

python3 - "${repository_root}/turbo.json" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as turbo_file:
    configuration = json.load(turbo_file)

for required_variable in (
    "IOS_ARTIFACT_SAFETY_STATE",
    "IOS_UI_TEST_RUN_ID",
    "IOS_TEST_TERMINATION_GRACE_SECONDS",
):
    if required_variable not in configuration.get("globalEnv", []):
        raise SystemExit(f"FAIL: Turbo strict environment drops {required_variable}")
PY

[[ "$(rg -c '^    name: CI Gate$' "${workflow}" || true)" == "1" ]] ||
  fail "workflow must expose exactly one CI Gate status"
rg -q '^    if: always\(\)$' <<<"${ci_gate_job}" || fail "CI Gate must run after failures or skips"
rg -q '^    needs: \[filter, packages, android, ios\]$' <<<"${ci_gate_job}" ||
  fail "CI Gate must aggregate every required job"
rg -q 'uses: actions/checkout@v4' <<<"${ci_gate_job}" || fail "CI Gate must check out its decision script"
rg -q 'apps/ios/Scripts/ci-gate\.sh' <<<"${ci_gate_job}" || fail "CI Gate must invoke its tested decision script"

rg -q '^        run: brew install ripgrep xcodegen swiftgen swiftlint$' <<<"${ios_job}" ||
  fail "iOS CI does not explicitly install its contract and lint helpers"
rg -q '^      - name: Verify iOS CI safety contracts$' <<<"${ios_job}" ||
  fail "iOS CI does not name its deterministic safety-contract step"
rg -q '^        run: apps/ios/Scripts/Tests/ci-gate-tests\.sh$' <<<"${ios_job}" ||
  fail "iOS CI does not run the deterministic safety-contract suite"
contract_step_line="$(rg -n '^      - name: Verify iOS CI safety contracts$' <<<"${ios_job}" | cut -d: -f1)"
helper_step_line="$(rg -n '^      - name: Install iOS toolchain helpers$' <<<"${ios_job}" | cut -d: -f1)"
generate_step_line="$(rg -n '^      - name: Generate iOS project$' <<<"${ios_job}" | cut -d: -f1)"
[[ -n "${helper_step_line}" && -n "${contract_step_line}" && -n "${generate_step_line}" ]] ||
  fail "iOS CI safety-contract ordering steps must all exist"
[[ "${helper_step_line}" -lt "${contract_step_line}" && "${contract_step_line}" -lt "${generate_step_line}" ]] ||
  fail "iOS CI must install helpers, then run safety contracts before Xcode generation"
rg -q 'Scripts/lint-changed\.sh' <<<"${ios_job}" || fail "iOS CI does not run incremental SwiftLint"
rg -q 'xcodebuild analyze' <<<"${ios_job}" || fail "iOS CI does not run static analysis"
rg -q 'bun run ios:test$' <<<"${ios_job}" ||
  fail "iOS CI must run the safe combined unit and UI suite"
artifact_jobs=("${ios_job}" "${coverage_job}")
artifact_upload_names=("Upload iOS xcresults" "Upload iOS coverage report")
for artifact_index in "${!artifact_jobs[@]}"; do
  artifact_job="${artifact_jobs[${artifact_index}]}"
  artifact_upload_name="${artifact_upload_names[${artifact_index}]}"
  artifact_upload_step="$(extract_step "${artifact_job}" "${artifact_upload_name}")"
  safety_validation_line="$(rg -n '^      - name: Validate iOS artifact safety$' <<<"${artifact_job}" | cut -d: -f1)"
  artifact_upload_line="$(rg -n -F "      - name: ${artifact_upload_name}" <<<"${artifact_job}" | cut -d: -f1)"

  [[ -n "${safety_validation_line}" && -n "${artifact_upload_line}" ]] ||
    fail "iOS artifact safety validation and upload steps must both exist"
  [[ "${safety_validation_line}" -lt "${artifact_upload_line}" ]] ||
    fail "iOS artifact safety must be validated before ${artifact_upload_name}"
  rg -q 'steps\.validate-ios-xcresult\.outcome == .success.' <<<"${artifact_upload_step}" ||
    fail "${artifact_upload_name} must require successful result-bundle validation"
  rg -q 'steps\.validate-ios-artifact-safety\.outcome == .success.' <<<"${artifact_upload_step}" ||
    fail "${artifact_upload_name} must require trustworthy producer safety"

  rg -q -- '--validate-result-bundle' <<<"${artifact_job}" ||
    fail "iOS artifact upload must validate the exact result bundle"
  rg -q 'steps\.validate-ios-xcresult\.outcome == .success.' <<<"${artifact_job}" ||
    fail "iOS xcresult upload must require successful identity validation"
  rg -q -- '--validate-log-artifacts' <<<"${artifact_job}" ||
    fail "iOS log upload must validate its recursive artifact tree without following links"
  rg -q 'steps\.validate-ios-logs\.outcome == .success.' <<<"${artifact_job}" ||
    fail "iOS log upload must require successful no-follow validation"
  rg -q -- '--validate-artifact-safety-state' <<<"${artifact_job}" ||
    fail "iOS log upload must validate a dedicated producer-safety state"
  rg -q 'steps\.validate-ios-artifact-safety\.outcome == .success.' <<<"${artifact_job}" ||
    fail "iOS log upload must require a trustworthy safe producer outcome"
  if rg -q 'outputs\.exit-status|exit-status [=!]=' <<<"${artifact_job}"; then
    fail "iOS log upload must not infer artifact safety from command exit status"
  fi
  rg -Fq 'path: apps/ios/${{ env.IOS_RESULT_BUNDLE }}' <<<"${artifact_job}" ||
    fail "iOS xcresult upload must use only the isolated validated result path"
  if rg -q 'apps/ios/build/\*.*\.xcresult|apps/ios/build/\*\*/\*.*\.xcresult' <<<"${artifact_job}"; then
    fail "iOS xcresult upload must not rediscover unvalidated bundles by wildcard"
  fi
done
if rg -q 'steps\.ios-tests\.outcome == .success.' <<<"${ios_job}"; then
  fail "iOS logs must remain available for ordinary test failures"
fi
if rg -q 'steps\.ios-coverage-tests\.outcome == .success.' <<<"${coverage_job}"; then
  fail "iOS coverage logs must remain available for ordinary test failures"
fi
rg -q '^        if: always\(\)$' <<<"${coverage_job}" ||
  fail "iOS coverage artifacts must upload after failed or timed-out test runs"
rg -Fq 'apps/ios/build/logs/**' <<<"${coverage_job}" ||
  fail "iOS coverage artifacts must retain diagnostic logs"

if rg -q '\.turbo/runs' "${workflow}"; then
  fail "CI must not recursively upload mutable Turbo summary trees"
fi
for non_ios_artifact_job in "${packages_job}" "${android_job}"; do
  if rg -q 'uses: actions/upload-artifact@v4' <<<"${non_ios_artifact_job}"; then
    fail "non-iOS jobs must not publish artifacts without retained upload identity"
  fi
done

for shared_input in \
  package.json \
  bunfig.toml \
  bun.lock \
  turbo.json \
  .swiftlint.yml \
  'packages/**'; do
  rg -Fq -- "- '${shared_input}'" <<<"${filter_job}" ||
    fail "iOS changed-files filter omits shared input ${shared_input}"
done

for variable in \
  IOS_ARTIFACT_SAFETY_STATE \
  IOS_DERIVED_DATA_PATH \
  IOS_RESULT_BUNDLE \
  IOS_TEST_OUTPUT_LOG \
  IOS_FIXTURE_STORE_PATH; do
  rg -q "${variable}:" <<<"${ios_job}" || fail "iOS CI does not isolate ${variable}"
done

assert_gate() {
  local expected_status="$1"
  local filter_result="$2"
  local packages_result="$3"
  local android_result="$4"
  local ios_result="$5"
  local ios_required="$6"
  local actual_status

  set +e
  FILTER_RESULT="${filter_result}" \
    PACKAGES_RESULT="${packages_result}" \
    ANDROID_RESULT="${android_result}" \
    IOS_RESULT="${ios_result}" \
    IOS_REQUIRED="${ios_required}" \
    "${gate_script}" >/dev/null 2>&1
  actual_status=$?
  set -e

  [[ "${actual_status}" -eq "${expected_status}" ]] ||
    fail "gate returned ${actual_status}; expected ${expected_status} for ${filter_result}/${packages_result}/${android_result}/${ios_result}/required=${ios_required}"
}

assert_gate 0 success success success success true
assert_gate 1 failure success success success true
assert_gate 1 success failure success success true
assert_gate 1 success success cancelled success true
assert_gate 1 success success success skipped true
assert_gate 0 success success success skipped false
assert_gate 0 success success success success false
assert_gate 1 success success success failure false
assert_gate 1 success success success cancelled false
assert_gate 64 success success success success unexpected

"${repository_root}/apps/ios/Scripts/Tests/select-simulator-tests.sh"
ambient_contract_directory="$(cd "$(mktemp -d)" && pwd -P)"
cleanup_ambient_contract_directory() {
  find "${ambient_contract_directory}" -depth -delete
}
trap cleanup_ambient_contract_directory EXIT
IOS_ARTIFACT_SAFETY_STATE="${ambient_contract_directory}/ambient.state" \
  "${repository_root}/apps/ios/Scripts/Tests/test-harness-isolation-tests.sh"
if [[ -e "${ambient_contract_directory}/ambient.state" ||
  -L "${ambient_contract_directory}/ambient.state" ]]; then
  fail "isolation contracts modified the job-level artifact-safety state"
fi
"${repository_root}/apps/ios/Scripts/Tests/xcresult-runtime-warning-tests.sh"
"${repository_root}/apps/ios/Scripts/Tests/ui-test-safety-contract-tests.sh"

echo "CI Gate workflow regression tests passed."
