#!/bin/sh
set -euC
root=/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/publish-community-session-boundary-20261013
[ "$(pwd -P)" = "$root" ] || exit 64
packet=docs/acceptance/community-session-boundary-prerequisite-2026-10-13/native-resumed-20261014-05
derived=.local/derived-data/community-session-prerequisite-20261014-01
[ ! -e "$packet" ] && [ -d "$derived" ] || exit 64
mkdir -p "$packet"
git rev-parse HEAD > "$packet/source-commit.txt"
git status --short > "$packet/working-tree.txt"
printf '%s\n' 'Integration after accepted main6706eb9e Review commits. Community source and root factory are unchanged from manually accepted0e5a31ca. Reuse compatible owned DerivedData, compile changed neighbors and rerun selected six session/root methods; do not add overlapping runs as unique tests.' > "$packet/cache-provenance.txt"
trap 'status=$?; printf "phase=native-main-integration\nexit_code=%s\n" "$status" > "$packet/exit-status.txt"; printf "native_exit_code=%s\n" "$status"' 0
WANIKANI_UI_TEST_RUN_ID=community-session-prerequisite-native-20261014-05 \
WANIKANI_UI_TESTING=1 WANIKANI_NETWORK_DENY_ALL=1 \
xcodebuild -quiet -project apps/ios/WaniKani.xcodeproj \
  -scheme WaniKani-StrictFixtureAudit \
  -destination 'platform=iOS Simulator,id=FF33FE88-60B0-40DE-AAC0-3DF48DC89FDF' \
  -derivedDataPath "$derived" -resultBundlePath "$root/$packet/focused.xcresult" \
  -parallel-testing-enabled NO \
  -only-testing:WaniKaniIntegrationTests/CommunitySessionBoundaryAvailabilityTests \
  -only-testing:WaniKaniIntegrationTests/CommunitySessionViewModelTests/test_load_whenCredentialExists_presentsStoredWithoutReturningCredential \
  -only-testing:WaniKaniIntegrationTests/CommunitySessionViewModelTests/test_load_whileHeld_cannotBeReplacedByInvalidationAuthorizationOrClear \
  -only-testing:WaniKaniIntegrationTests/CommunitySessionViewModelTests/test_clearAccountData_whileHeld_cannotBeRelabeledByInvalidationAuthorizationOrSignOut \
  -only-testing:WaniKaniIntegrationTests/AppContainerTests/test_fixtureRuntime_whenEveryRootFactoryIsExercised_neverBuildsProductionDependenciesOrAllowsExternalTraffic \
  test > "$packet/focused.log" 2>&1
