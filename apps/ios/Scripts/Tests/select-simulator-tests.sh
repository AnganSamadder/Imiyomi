#!/bin/bash
set -euo pipefail

script_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ios_directory="$(cd "${script_directory}/../.." && pwd)"
repository_root="$(cd "${ios_directory}/../.." && pwd)"
selector="${ios_directory}/Scripts/select-simulator.sh"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

run_selector() {
  local devices_json="$1"
  local should_fail_xcrun="${2:-0}"

  WANIKANI_TEST_SIMCTL_JSON="${devices_json}" \
    WANIKANI_TEST_XCRUN_FAIL="${should_fail_xcrun}" \
    bash -c '
      xcrun() {
        if [[ "${WANIKANI_TEST_XCRUN_FAIL}" == "1" ]]; then
          return 42
        fi
        printf "%s\n" "${WANIKANI_TEST_SIMCTL_JSON}"
      }
      export -f xcrun
      exec "$1"
    ' _ "${selector}"
}

assert_selection() {
  local devices_json="$1"
  local expected_udid="$2"
  local actual_destination
  actual_destination="$(run_selector "${devices_json}")" || fail "selector unexpectedly failed"
  [[ "${actual_destination}" == "platform=iOS Simulator,id=${expected_udid}" ]] ||
    fail "expected ${expected_udid}, got ${actual_destination}"
}

assert_failure() {
  local devices_json="$1"
  local expected_message="$2"
  local should_fail_xcrun="${3:-0}"
  local output
  local exit_code

  set +e
  output="$(run_selector "${devices_json}" "${should_fail_xcrun}" 2>&1)"
  exit_code=$?
  set -e

  [[ "${exit_code}" -ne 0 ]] || fail "selector unexpectedly accepted invalid input"
  rg -q "${expected_message}" <<<"${output}" || fail "selector failure omitted: ${expected_message}"
}

assert_selection '{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-18-5":[{"name":"iPhone 16","udid":"UDID-16","isAvailable":true},{"name":"iPhone 17","udid":"UDID-17","isAvailable":true}]}}' 'UDID-17'
assert_selection '{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-18-5":[{"name":"iPhone 17","udid":"OLD","isAvailable":true}],"com.apple.CoreSimulator.SimRuntime.iOS-26-0":[{"name":"iPhone 17","udid":"NEW","isAvailable":true}]}}' 'NEW'
assert_selection '{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-18-5":[{"name":"iPhone 17","udid":"OLD-PREFERRED","isAvailable":true}],"com.apple.CoreSimulator.SimRuntime.iOS-26-0":[{"name":"iPhone 16","udid":"NEW-RUNTIME","isAvailable":true}]}}' 'NEW-RUNTIME'
assert_selection '{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-26-0":[{"name":"iPhone Zebra","udid":"ZEBRA","isAvailable":true},{"name":"iPhone Alpha","udid":"ALPHA-2","isAvailable":true},{"name":"iPhone Alpha","udid":"ALPHA-1","isAvailable":true}]}}' 'ALPHA-1'

assert_failure '{}' 'No available iPhone simulator found'
assert_failure 'not-json' 'Unable to decode simulator list'
assert_failure '{"devices":{"com.apple.CoreSimulator.SimRuntime.watchOS-26-0":[{"name":"Apple Watch","udid":"WATCH","isAvailable":true}]}}' 'No available iPhone simulator found'
assert_failure '{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-26-0":[{"name":"iPhone 17","udid":"","isAvailable":true},{"name":"iPhone 16","udid":"MISSING-AVAILABLE"},{"name":"iPhone 15","udid":"UNAVAILABLE","isAvailable":false}]}}' 'No available iPhone simulator found'
assert_failure '{}' 'Unable to list simulators' 1

workflow="${repository_root}/.github/workflows/ci.yml"
selector_invocation_count="$(rg -c 'IOS_DESTINATION=.*Scripts/select-simulator\.sh' "${workflow}" || true)"
[[ "${selector_invocation_count}" -eq 2 ]] ||
  fail "expected both iOS CI jobs to use Scripts/select-simulator.sh"
! rg -q 'simctl list devices available -j \| python3 -' "${workflow}" ||
  fail "CI must not pipe simulator JSON into a Python heredoc"

echo "Simulator selection tests passed."
