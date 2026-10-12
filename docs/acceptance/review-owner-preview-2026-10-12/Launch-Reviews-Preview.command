#!/bin/zsh
set -euo pipefail

previewDevice=4347A9CA-84AD-4A5C-B4A4-02C342B3DA65
previewDirectory=${0:A:h}
previewNamespace=${1:-owner-reviews-f8bb9409-20261012-01}
case "$previewNamespace" in
    owner-reviews-f8bb9409-*) ;;
    *) print -u2 'Use an owner-reviews-f8bb9409- namespace; no other store will be opened.'; exit 2 ;;
esac
if [[ "$previewNamespace" == *[^a-zA-Z0-9_-]* ]]; then
    print -u2 'Namespace may contain only letters, digits, underscores and hyphens.'
    exit 2
fi
print 'Synthetic Reviews preview only: no real token, account or external transport.'
print "Owner device: $previewDevice; retained namespace: $previewNamespace"
xcrun simctl bootstatus "$previewDevice" -b
if ! xcrun simctl get_app_container "$previewDevice" com.angansamadder.wanikani app >/dev/null 2>&1; then
    xcrun simctl install "$previewDevice" "$previewDirectory/WaniKani.app"
fi
env SIMCTL_CHILD_WANIKANI_UI_TESTING=1 \
    SIMCTL_CHILD_WANIKANI_NETWORK_DENY_ALL=1 \
    SIMCTL_CHILD_WANIKANI_UI_TEST_RUN_ID="$previewNamespace" \
    xcrun simctl launch --terminate-running-process "$previewDevice" \
    com.angansamadder.wanikani -UITesting -FixtureAccount \
    -FixtureAccountAuthenticated -FixtureAccountScenario reviewPreviewMixed \
    -AppleLanguages '(en)' -AppleLocale en_US
