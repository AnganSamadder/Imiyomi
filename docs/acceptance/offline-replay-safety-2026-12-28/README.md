# Keep ambiguous offline review answers out of replay

A saved answer can outlive its original account, assignment or interval. A retry must never treat uncertain evidence as permission to submit again.

`REVIEW-022` · `REVIEW-025` · `REVIEW-031` · `REVIEW-040` · `REVIEW-041`

## Reproduce

In the isolated offline fixture, interrupt a review, restart and reconnect. Simulate a lost receipt, a duplicate arriving during lookup, a changed owner and an impossible reading history. In the online-only configuration, confirm Saved Work stays readable without sending.

## What passed

23 unit and 3 UI tests passed on the iPhone 17e Simulator (iOS 27.2). 37 Core tests passed under macOS network denial.

An invalid record can still show Check Status in the offline test scenario. The repository refuses the request before transport. The Saved Work follow-up also removes that action from the screen.

App and test tree `9c7e695adb55cb9364e19e58575b4644291bf87a` under `apps/ios`.

The native run used the Imiyomi test plan with serial execution. It reported zero skips and no runtime warnings. The app’s network guard detected no external requests. Live accounts, hardware and an active VoiceOver session were outside this check.

## Interaction check

After a simulated lost receipt, I continued in the offline fixture and saved a separate answer. Reconnect confirmed only the latter. The online-only fixture offered Check Status and Continue reviews, with no offline option.

The captures come from the branch’s UI tests with synthetic data. The separate hands-on check used the combined app on the same isolated Simulator.

<p>
  <a href="status.png"><img src="status.png" width="224" alt="An unconfirmed offline answer in the enabled fixture offers Check Status"></a>
  <a href="returned.png"><img src="returned.png" width="224" alt="After verification the still-due item returns to Reviews and the original answer stays saved"></a>
</p>

- [An unconfirmed offline answer in the enabled fixture offers Check Status](status.png)
- [After verification the still-due item returns to Reviews and the original answer stays saved](returned.png)

## Scope

Production study remains online-only. The enabled path is checked with a stub transport. This change does not turn on live offline submissions.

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
scripts/test-token-verification.sh --filter 'ReviewRecoveryPretransportProofTests'
cd apps/ios
mkdir -p build
export IOS_SCHEME=Imiyomi-Unit

run=$(mktemp -d "$PWD/build/verification.XXXXXXXX")
echo "Verification files in $run"
export IOS_RESULT_BUNDLE="$run/Tests.xcresult" IOS_TEST_OUTPUT_LOG="$run/test.log"
export IOS_UI_TEST_RUN_ID="$(basename "$run")" IOS_FIXTURE_STORE_PATH="$run/fixtures"
export IOS_FOCUSED_MINIMUM_UNIT_TESTS=1
export IOS_FOCUSED_MINIMUM_UI_TESTS=3
./Scripts/test.sh \
  -only-testing:ImiyomiTests/OfflineReplayFixtureTests \
  -only-testing:ImiyomiUITests/OfflineReferenceUITests/testCheckingUnconfirmedOfflineUploadReturnsStillDueCardToReviews \
  -only-testing:ImiyomiUITests/OfflineReferenceUITests/testColdOfflineReviewSurvivesRelaunchAndReconnect \
  -only-testing:ImiyomiUITests/OfflineReferenceUITests/testOnlineOnlyKeepsSavedAnswersWithoutOfferingOfflineStudyOrSyncingThem

run=$(mktemp -d "$PWD/build/verification.XXXXXXXX")
echo "Verification files in $run"
export IOS_RESULT_BUNDLE="$run/Tests.xcresult" IOS_TEST_OUTPUT_LOG="$run/test.log"
export IOS_UI_TEST_RUN_ID="$(basename "$run")" IOS_FIXTURE_STORE_PATH="$run/fixtures"
export IOS_FOCUSED_MINIMUM_UNIT_TESTS=22
export IOS_FOCUSED_MINIMUM_UI_TESTS=0
./Scripts/test.sh \
  -only-testing:ImiyomiTests/ReviewStaleWorkRecoveryTests
)
```
