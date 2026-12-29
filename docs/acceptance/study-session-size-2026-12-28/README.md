# Let learners choose how many subjects to review

A full queue can be too much for one sitting. Open Session size before answering to choose all due subjects, a preset or a custom count. The rest stay due.

`REVIEW-001` · `REVIEW-002` · `REVIEW-016` · `REVIEW-018` · `REVIEW-020` · `REVIEW-039`

## Reproduce

Start with 12 subjects, select ten, then choose a custom size of one. Finish both questions and return to Reviews. Expect the remaining 11 subjects to be available. Check saving and recovery failures separately. Also try closing the app before and after Finish on Device. A finished item should disappear from Wrap Up. Missing subject data should leave the recovery record intact.

## What passed

108 unit and 2 UI tests passed on the iPhone 17e Simulator (iOS 27.2). 6 Core tests passed under macOS network denial.

At larger text sizes, tapping the center of the stacked Custom row used to miss the field. The same test now opens the number pad, selects four subjects and verifies eight questions. The baseline test for a rate-limit deadline across relaunch failed on main. The focused run here includes that test. The recovery cases cover missing or unrelated subject data on relaunch, a local save interrupted after acceptance and whether a finished item still counts toward Wrap Up. They check that no answer gets posted again. The UI run includes contrast and clipped-text checks on the session sheet.

App and test tree `6a81af9be36e615a490c3a8b447804853f4cb57f` under `apps/ios`.

The native run used the Imiyomi test plan with serial execution. It reported zero skips and no runtime warnings. The app’s network guard detected no external requests. Live accounts, hardware and an active VoiceOver session were outside this check.

## Interaction check

I changed the session size from 12 subjects to three at larger text in dark mode. The review screen showed three of 12 subjects and six questions left.

The captures come from the branch’s UI tests with synthetic data. The separate hands-on check used the combined app on the same isolated Simulator.

<p>
  <a href="size.png"><img src="size.png" width="224" alt="A custom session of one keeps the other eleven subjects due"></a>
  <a href="first.png"><img src="first.png" width="224" alt="The one-subject session includes both required questions"></a>
  <a href="remaining.png"><img src="remaining.png" width="224" alt="Returning to Reviews shows 22 questions across the remaining eleven subjects"></a>
</p>

- [A custom session of one keeps the other eleven subjects due](size.png)
- [The one-subject session includes both required questions](first.png)
- [Returning to Reviews shows 22 questions across the remaining eleven subjects](remaining.png)

## Scope

Use the existing Wrap Up action to finish a session already in progress. The new control is available only before the first answer.

Reference · [WaniKani review controls](https://knowledge.wanikani.com/wanikani/review-buttons/)

## Repeat the focused tests

From the repository root, set `IOS_SIMULATOR_UDID` to an isolated iPhone Simulator. Use the project wrappers to reproduce the selections below.

```sh
(
set -eu
: "${IOS_SIMULATOR_UDID:?Choose an isolated iPhone Simulator}"
export IOS_SIMULATOR_UDID
unset IOS_DESTINATION
make -C apps/ios generate
scripts/test-token-verification.sh --filter 'ReviewAnswerPersistenceRepositoryTests'
cd apps/ios
mkdir -p build
export IOS_SCHEME=Imiyomi-Unit

run=$(mktemp -d "$PWD/build/verification.XXXXXXXX")
echo "Verification files in $run"
export IOS_RESULT_BUNDLE="$run/Tests.xcresult" IOS_TEST_OUTPUT_LOG="$run/test.log"
export IOS_UI_TEST_RUN_ID="$(basename "$run")" IOS_FIXTURE_STORE_PATH="$run/fixtures"
export IOS_FOCUSED_MINIMUM_UNIT_TESTS=108
export IOS_FOCUSED_MINIMUM_UI_TESTS=2
./Scripts/test.sh \
  -only-testing:ImiyomiTests/ReviewCooldownIntervalRecoveryTests/test_finishingJournalOnlyRecoveryCountsOnlyTheRemainingWorkEvenIfInterrupted \
  -only-testing:ImiyomiTests/ReviewCooldownIntervalRecoveryTests/test_interruptedFinishWaitsForTheQueuedSubjectBeforeShowingOrSavingTheNextPrompt \
  -only-testing:ImiyomiTests/ReviewCooldownIntervalRecoveryTests/test_interruptingTheLastJournalOnlyFinishCannotLeaveAnEmptyPrompt \
  -only-testing:ImiyomiTests/ReviewCooldownIntervalRecoveryTests/test_journalOnlyRecoverySurvivesAnotherRelaunchWhenAssignmentIsNoLongerDue \
  -only-testing:ImiyomiTests/ReviewCooldownIntervalRecoveryTests/test_missingSubjectCannotStrandRecoveryAfterTheSubjectReturns \
  -only-testing:ImiyomiTests/ReviewCooldownIntervalRecoveryTests/test_savedRecoveryRejectsMissingOrUnrelatedReplacementWithoutOverwritingTheSession \
  -only-testing:ImiyomiTests/ReviewSessionAuxiliaryMeaningTests \
  -only-testing:ImiyomiTests/ReviewSessionSizeTests \
  -only-testing:ImiyomiTests/ReviewSessionViewModelTests \
  -only-testing:ImiyomiUITests/ReviewSessionSizeUITests
)
```
