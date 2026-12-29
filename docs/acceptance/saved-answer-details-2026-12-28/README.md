# Explain what happened to each answer in Saved Work

A saved answer and a confirmed submission can look alike. Open Saved Work to see where the answer is stored, what was confirmed and what can still be checked.

`REVIEW-015` · `REVIEW-022` · `REVIEW-024` · `REVIEW-031` · `REVIEW-040`

## Reproduce

Open Saved Work after an interrupted review. Inspect a locally saved answer and a response that could not be confirmed. Verify that background answer fields cannot take input and the original draft is still available after dismissal.

## What passed

12 unit and 4 UI tests passed on the iPhone 17e Simulator (iOS 27.2). 38 Core tests passed under macOS network denial.

A model test and a UI test both reproduced the duplicate draft before the fix. The UI run also checks contrast and clipped text on the list and details. An earlier run timed out waiting for animation completion before opening Saved Work. The rerun kept the original deadline.

App and test tree `5b6820cd0fc1954c02839c03d5ac3706d881a724` under `apps/ios`.

The native run used the Imiyomi test plan with serial execution. It reported zero skips and no runtime warnings. The app’s network guard detected no external requests. Live accounts, hardware and an active VoiceOver session were outside this check.

## Interaction check

In the simulated online-only session I chose Continue reviews after a lost response. Saved Work labeled the upload unconfirmed. “Speech” appeared only in the original session detail. The separate offline fixture also showed local answers.

The captures come from the branch’s UI tests with synthetic data. The separate hands-on check used the combined app on the same isolated Simulator.

<p>
  <a href="status.png"><img src="status.png" width="224" alt="An unconfirmed upload in Saved Work keeps the typed answer private"></a>
  <a href="session.png"><img src="session.png" width="224" alt="Opening the original session shows the local grade once and identifies the archived assignment"></a>
  <a href="large.png"><img src="large.png" width="224" alt="Local Answers shows the saved grade at the largest text size in dark appearance"></a>
</p>

- [An unconfirmed upload in Saved Work keeps the typed answer private](status.png)
- [Opening the original session shows the local grade once and identifies the archived assignment](session.png)
- [Local Answers shows the saved grade at the largest text size in dark appearance](large.png)

## Scope

Reading an archive cannot submit its contents. A missing receipt remains unconfirmed, even after relaunch.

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
export IOS_FOCUSED_MINIMUM_UNIT_TESTS=12
export IOS_FOCUSED_MINIMUM_UI_TESTS=4
./Scripts/test.sh \
  -only-testing:ImiyomiTests/ReviewSavedWorkStatusTests \
  -only-testing:ImiyomiTests/ReviewStaleWorkRecoveryTests/test_archiveReadFailureRetainsEvidenceAndRetryClearsTheError \
  -only-testing:ImiyomiTests/ReviewStaleWorkRecoveryTests/test_archivingOtherAssignmentPreservesCurrentDraftAndIncludesReplacement \
  -only-testing:ImiyomiTests/ReviewStaleWorkRecoveryTests/test_completePretransportFeedbackCanBeArchivedButNeverSubmittedIntoNewInterval \
  -only-testing:ImiyomiTests/ReviewStaleWorkRecoveryTests/test_explicitArchivePreservesOldHalfAndStartsReplacementWithoutReplayingIt \
  -only-testing:ImiyomiTests/ReviewStaleWorkRecoveryTests/test_inheritedUnconfirmedAnswerIsReadOnlyAndFailedCheckDoesNotClaimAServerResponse \
  -only-testing:ImiyomiTests/ReviewStaleWorkRecoveryTests/test_uncertainOfflineAnswerWithInconsistentHistoryStillReservesOnlyItsInterval \
  -only-testing:ImiyomiUITests/OfflineReferenceUITests/testCheckingUnconfirmedOfflineUploadReturnsStillDueCardToReviews \
  -only-testing:ImiyomiUITests/OfflineReferenceUITests/testContinueOfflineLeavesUnconfirmedReviewAndKeepsAnswersReachableAtLargestText \
  -only-testing:ImiyomiUITests/OfflineReferenceUITests/testOnlineOnlyKeepsRecoveryForAnUnconfirmedOnlineSubmission \
  -only-testing:ImiyomiUITests/OfflineReferenceUITests/testOnlineOnlyKeepsSavedAnswersWithoutOfferingOfflineStudyOrSyncingThem
)
```
