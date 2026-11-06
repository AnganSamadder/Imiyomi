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
  export IOS_FOCUSED_MINIMUM_UNIT_TESTS=35
  export IOS_FOCUSED_MINIMUM_UI_TESTS=0
fi
scripts_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Xcode 26 omits method-level Swift Testing selections from the plan alone.
# Forward the same authoritative selection explicitly; focused callers retain
# their exact selectors rather than widening to the ordinary component set.
selectors=()
has_focused_selection=0
for argument in "$@"; do
  if [[ "${argument}" == -only-testing:* ]]; then has_focused_selection=1; fi
done
if [[ "${has_focused_selection}" == 1 ]]; then
  exec "${scripts_directory}/test.sh" \
    "WANIKANI_UI_TEST_RUN_ID=${IOS_UI_TEST_RUN_ID}" "$@"
else
  selection="$(python3 - "${scripts_directory}/../WaniKani-NativeContracts.xctestplan" <<'PYTHON'
import json
import sys
with open(sys.argv[1]) as source:
    targets = json.load(source)["testTargets"]
if len(targets) != 1 or targets[0]["target"]["name"] != "WaniKaniTests":
    raise SystemExit("Native component plan must select only WaniKaniTests.")
identifiers = targets[0]["selectedTests"]
if not identifiers or len(set(identifiers)) != len(identifiers):
    raise SystemExit("Native component selection must be nonempty and unique.")
for identifier in identifiers:
    if not isinstance(identifier, str) or "\n" in identifier or "/" not in identifier:
        raise SystemExit("Invalid native component test identifier.")
    print("-only-testing:WaniKaniTests/" + identifier)
PYTHON
)"
  while IFS= read -r selector; do selectors+=("${selector}"); done <<<"${selection}"
fi
exec "${scripts_directory}/test.sh" \
  "WANIKANI_UI_TEST_RUN_ID=${IOS_UI_TEST_RUN_ID}" "${selectors[@]}" "$@"
