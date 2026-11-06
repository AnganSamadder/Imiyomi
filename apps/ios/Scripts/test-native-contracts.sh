#!/bin/bash
set -euo pipefail

# These production-composition assertions use synthetic accounts on a dedicated
# Simulator. The fixture-host lane continues to deny production construction.
if [[ -z "${IOS_SIMULATOR_UDID:-}" ]]; then
  echo 'Native component contracts require an explicitly owned Simulator UDID.' >&2
  exit 64
fi
if [[ -n "${IOS_DESTINATION:-}" ]]; then
  echo 'Use IOS_SIMULATOR_UDID, not IOS_DESTINATION, for native component contracts.' >&2
  exit 64
fi
export IOS_SCHEME=WaniKani-NativeContracts
export IOS_TEST_APP_BUNDLE_ID=com.angansamadder.wanikani.componentcontracts
export IOS_UI_TEST_RUN_ID="${IOS_UI_TEST_RUN_ID:-native-component-contracts}"
if [[ -z "${IOS_FOCUSED_MINIMUM_UNIT_TESTS+x}${IOS_FOCUSED_MINIMUM_UI_TESTS+x}" ]]; then
  export IOS_FOCUSED_MINIMUM_UNIT_TESTS=26
  export IOS_FOCUSED_MINIMUM_UI_TESTS=0
fi
scripts_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "${scripts_directory}/test.sh" \
  "WANIKANI_UI_TEST_RUN_ID=${IOS_UI_TEST_RUN_ID}" "$@"
