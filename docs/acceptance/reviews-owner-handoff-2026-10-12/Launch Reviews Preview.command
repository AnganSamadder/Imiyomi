#!/bin/zsh
set -euo pipefail

previewDevice=67109B9F-D2FE-42FD-83E0-92AAE86306DD
previewDirectory=${0:A:h}
previewNamespace=${1:-owner-reviews-f2d302ec-20261012-01}
previewExpectedHash=bc76c5180baab542e25730050a080ce721dd910c0d573daf9bcf8e0ac7e9abfa
case "$previewNamespace" in
    owner-reviews-f2d302ec-*) ;;
    *) print -u2 'Use an owner-reviews-f2d302ec- namespace; no other store will be opened.'; exit 2 ;;
esac
if [[ "$previewNamespace" == *[^a-zA-Z0-9_-]* ]]; then
    print -u2 'Namespace may contain only letters, digits, underscores and hyphens.'
    exit 2
fi
print 'Synthetic Reviews preview only: no real account or external transport.'
print 'Select WaniKani Owner Reviews Ready 20261012 in Simulator.'
print "Retained namespace: $previewNamespace"
xcrun simctl bootstatus "$previewDevice" -b
if ! previewInstalledApp=$(xcrun simctl get_app_container "$previewDevice" com.angansamadder.wanikani app 2>/dev/null); then
    print -u2 'Cannot confirm the installed preview. Preserving data; refusing automatic installation.'
    exit 3
fi
previewActualHash=$(shasum -a 256 "$previewInstalledApp/WaniKani.debug.dylib")
if [[ "${previewActualHash%% *}" != "$previewExpectedHash" ]]; then
    print -u2 'A different app is installed. Preserving it; refusing replacement.'
    exit 3
fi
env SIMCTL_CHILD_WANIKANI_UI_TESTING=1 \
    SIMCTL_CHILD_WANIKANI_NETWORK_DENY_ALL=1 \
    SIMCTL_CHILD_WANIKANI_UI_TEST_RUN_ID="$previewNamespace" \
    xcrun simctl launch --terminate-running-process "$previewDevice" \
    com.angansamadder.wanikani -UITesting -FixtureAccount \
    -FixtureAccountAuthenticated -FixtureAccountScenario reviewPreviewMixed \
    -AppleLanguages '(en)' -AppleLocale en_US
