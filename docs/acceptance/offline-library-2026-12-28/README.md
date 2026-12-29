# Offer a verified offline library when sync loses its connection

A connection failure can interrupt a lookup even when the current account already has a verified download. A read-only library now offers search and definitions with a route back to sync.

`SUBJECT-006` · `SUBJECT-007` · `SUBJECT-008` · `SUBJECT-011`

## Reproduce

Simulate a disconnected sync with a verified download. Search, open a definition and reconnect. Check another account’s download, removal during refresh and failures while writing the revocation.

## What passed

25 unit and 8 UI tests passed on the iPhone 17e Simulator (iOS 27.2). 100 Core tests passed under macOS network denial.

Three removal regressions reproduced before the fix. All three and the retained-download control passed afterward. The native contrast audit flagged the saved-definition explanation at larger text in dark mode. Shorter, primary text passed the same audit. The offline library and practice spelling branches share the same AppEntrySubmitButton. Each builds independently. After either lands, keep one definition when refreshing the other branch.

App and test tree `4136254381f9ebb05e71b788fcc04c1c950ab944` under `apps/ios`.

The native run used the Imiyomi test plan with serial execution. It reported zero skips and no runtime warnings. The app’s network guard detected no external requests. Live accounts, hardware and an active VoiceOver session were outside this check.

## Interaction check

In dark mode with larger text, I searched 19 saved definitions and opened Image Fixture. The missing image had a written explanation. Retry Sync kept the search text, and Done returned to Today.

The captures come from the branch’s UI tests with synthetic data. The separate hands-on check used the combined app on the same isolated Simulator.

<p>
  <a href="offline.png"><img src="offline.png" width="224" alt="An interrupted sync offers a verified read-only library alongside Retry Sync"></a>
  <a href="search.png"><img src="search.png" width="224" alt="A search returns one saved radical without empty paging controls"></a>
  <a href="definition.png"><img src="definition.png" width="224" alt="A saved definition identifies an unavailable image at larger text in dark mode"></a>
</p>

- [An interrupted sync offers a verified read-only library alongside Retry Sync](offline.png)
- [A search returns one saved radical without empty paging controls](search.png)
- [A saved definition identifies an unavailable image at larger text in dark mode](definition.png)

## Scope

This change enables reading only. Lessons, reviews, audio downloads and account writes remain unavailable through the library.

Reference · [WaniKani API reference](https://docs.api.wanikani.com/20170710/)

## Repeat the focused tests

From the repository root, set `IOS_SIMULATOR_UDID` to an isolated iPhone Simulator. Use the project wrappers to reproduce the selections below.

```sh
(
set -eu
: "${IOS_SIMULATOR_UDID:?Choose an isolated iPhone Simulator}"
export IOS_SIMULATOR_UDID
unset IOS_DESTINATION
make -C apps/ios generate
scripts/test-token-verification.sh --filter 'SyncManagerTests|OfflineReferenceStoreTests|OfflineReferenceAdmissionTests|OfflineReferenceRetentionTests|LevelUpForecastTests|ProgressLocalActivityRepositoryTests|DashboardLocalActivityRepositoryTests|SyncPersistenceTests'
cd apps/ios
mkdir -p build
export IOS_SCHEME=Imiyomi-Unit

run=$(mktemp -d "$PWD/build/verification.XXXXXXXX")
echo "Verification files in $run"
export IOS_RESULT_BUNDLE="$run/Tests.xcresult" IOS_TEST_OUTPUT_LOG="$run/test.log"
export IOS_UI_TEST_RUN_ID="$(basename "$run")" IOS_FIXTURE_STORE_PATH="$run/fixtures"
export IOS_FOCUSED_MINIMUM_UNIT_TESTS=25
export IOS_FOCUSED_MINIMUM_UI_TESTS=8
./Scripts/test.sh \
  -only-testing:ImiyomiTests/OfflineLibraryTests \
  -only-testing:ImiyomiTests/OfflineReferenceBrowserTests \
  -only-testing:ImiyomiTests/OfflineReferenceNavigationTests \
  -only-testing:ImiyomiTests/OfflineReferencePagingTests \
  -only-testing:ImiyomiTests/OfflineReferenceRecoveryTests \
  -only-testing:ImiyomiUITests/ImiyomiUITests/test_todayScenarios_renderSummaryForecastWithoutExternalTraffic \
  -only-testing:ImiyomiUITests/LevelUpForecastUITests \
  -only-testing:ImiyomiUITests/OfflineLibraryUITests
)
```
