#!/bin/sh
set -euC
root=/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/publish-community-related-ui-20261014
[ "$(pwd -P)" = "$root" ] || exit 64
packet=docs/acceptance/community-related-extracted-2026-10-14/native-01
derived=.local/derived-data/community-related-extracted-20261014-01
[ ! -e "$packet" ] && [ ! -e "$derived" ] || exit 64
mkdir -p "$packet"
git rev-parse HEAD > "$packet/source-commit.txt"
git status --short > "$packet/working-tree.txt"
printf '%s\n' 'Fresh isolated Related DerivedData after accepted main/session integration; one owned expensive lane. Focused presentation/profile/root methods only. Host API evidence remains separate.' > "$packet/build-provenance.txt"
trap 'status=$?; printf "phase=extracted-related-native\nexit_code=%s\n" "$status" > "$packet/exit-status.txt"; printf "native_exit_code=%s\n" "$status"' 0
WANIKANI_UI_TEST_RUN_ID=community-related-extracted-native-20261014-01 \
WANIKANI_UI_TESTING=1 WANIKANI_NETWORK_DENY_ALL=1 \
xcodebuild -quiet -project apps/ios/WaniKani.xcodeproj \
  -scheme WaniKani-StrictFixtureAudit \
  -destination 'platform=iOS Simulator,id=FF33FE88-60B0-40DE-AAC0-3DF48DC89FDF' \
  -derivedDataPath "$derived" -resultBundlePath "$root/$packet/focused.xcresult" \
  -parallel-testing-enabled NO \
  -only-testing:WaniKaniIntegrationTests/CommunityRelatedTopicPresentationTests \
  -only-testing:WaniKaniIntegrationTests/CommunityRelatedTopicStatusPresentationTests \
  -only-testing:WaniKaniIntegrationTests/CommunityRelatedTopicParticipantPresentationTests \
  -only-testing:WaniKaniIntegrationTests/CommunityParticipantAccessibilityPresentationTests \
  -only-testing:WaniKaniIntegrationTests/CommunityRelatedParticipantFixtureProfileTests \
  -only-testing:WaniKaniIntegrationTests/CommunityRelatedParticipantRootProfileTests \
  -only-testing:WaniKaniIntegrationTests/CommunityOrdinaryBaseAccountAdmissionTests \
  -only-testing:WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/communityRelatedViewsStrictRootGraphRemainsHermetic \
  -only-testing:WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/strictHostAdmitsOnlyTheActualFixtureRootGraph \
  test > "$packet/focused.log" 2>&1
