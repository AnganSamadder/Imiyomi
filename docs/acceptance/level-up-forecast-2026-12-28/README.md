# Explain the earliest supported level-up date

A partial set of saved kanji can make a level look closer to completion than it is. Today and Progress now use a verified roster and Progress shows the reviews behind an estimate.

`TODAY-009` · `TODAY-019` · `TODAY-020` · `PROGRESS-001` · `PROGRESS-002`

## Reproduce

Verify the target on Today and follow its assumptions in Progress. Change levels, check a partial roster and recover an older incomplete catalog. A failed write must leave the previous publication and sync date intact.

## What passed

32 unit and 5 UI tests passed on the iPhone 17e Simulator (iOS 27.2). 82 Core tests passed under macOS network denial.

App and test tree `a8fb93c5f168c9c50b4b7a1a25fd4bc07ac8c852` under `apps/ios`.

The native run used the Imiyomi test plan with serial execution. It reported zero skips and no runtime warnings. The app’s network guard detected no external requests. Live accounts, hardware and an active VoiceOver session were outside this check.

## Interaction check

Today showed 16 of the 17 kanji needed. Progress showed one more to Guru. I expanded the review assumptions and switched to a locked level, which replaced the forecast with the unlock requirement.

The captures come from the branch’s UI tests with synthetic data. The separate hands-on check used the combined app on the same isolated Simulator.

<p>
  <a href="estimate.png"><img src="estimate.png" width="224" alt="The forecast explains the kanji target, the earliest date and the assumptions behind it"></a>
  <a href="timing.png"><img src="timing.png" width="224" alt="Expanding the forecast identifies the kanji still in reviews and explains the timing"></a>
  <a href="missing.png"><img src="missing.png" width="224" alt="A larger text setting in dark appearance shows why an incomplete list has no predicted date"></a>
</p>

- [The forecast explains the kanji target, the earliest date and the assumptions behind it](estimate.png)
- [Expanding the forecast identifies the kanji still in reviews and explains the timing](timing.png)
- [A larger text setting in dark appearance shows why an incomplete list has no predicted date](missing.png)

## Scope

This is a best-case estimate. Later reviews, incorrect answers and missing prerequisites can change the outcome.

Reference · [WaniKani level progress](https://knowledge.wanikani.com/widgets/level-progress/)

## Repeat the focused tests

From the repository root, set `IOS_SIMULATOR_UDID` to an isolated iPhone Simulator. Use the project wrappers to reproduce the selections below.

```sh
(
set -eu
: "${IOS_SIMULATOR_UDID:?Choose an isolated iPhone Simulator}"
export IOS_SIMULATOR_UDID
unset IOS_DESTINATION
make -C apps/ios generate
scripts/test-token-verification.sh --filter 'LevelUpForecastTests|ProgressLocalActivityRepositoryTests|SyncManagerTests|OfflineReferenceStoreTests|SyncPersistenceTests'
cd apps/ios
mkdir -p build
export IOS_SCHEME=Imiyomi-Unit

run=$(mktemp -d "$PWD/build/verification.XXXXXXXX")
echo "Verification files in $run"
export IOS_RESULT_BUNDLE="$run/Tests.xcresult" IOS_TEST_OUTPUT_LOG="$run/test.log"
export IOS_UI_TEST_RUN_ID="$(basename "$run")" IOS_FIXTURE_STORE_PATH="$run/fixtures"
export IOS_FOCUSED_MINIMUM_UNIT_TESTS=32
export IOS_FOCUSED_MINIMUM_UI_TESTS=5
./Scripts/test.sh \
  -only-testing:ImiyomiTests/CriticalItemsPracticeTests \
  -only-testing:ImiyomiTests/LevelUpForecastTests \
  -only-testing:ImiyomiTests/ProgressSnapshotTests \
  -only-testing:ImiyomiUITests/ImiyomiUITests/test_todayScenarios_renderSummaryForecastWithoutExternalTraffic \
  -only-testing:ImiyomiUITests/LevelUpForecastUITests
)
```
