# Make automatic review progression opt-in and pausable

Repeatedly tapping Next can interrupt a run of exact answers. A switch in Settings → Study adds a two-second pause with a visible Pause control before advancing.

`REVIEW-010` · `REVIEW-023` · `REVIEW-025` · `REVIEW-027` · `REVIEW-039` · `SETTINGS-026`

## Reproduce

Enable the setting, enter a near miss and verify it does not advance. Pause a correct answer, wait past the deadline and undo. Answer both sides without tapping Next.

## What passed

30 unit and 2 UI tests passed on the iPhone 17e Simulator (iOS 27.2). 38 Core tests passed under macOS network denial.

App and test tree `ba821618ed3d0322a46b63249377dfd4b2fe58d2` under `apps/ios`.

The native run used the Imiyomi test plan with serial execution. It reported zero skips and no runtime warnings. The app’s network guard detected no external requests. Live accounts, hardware and an active VoiceOver session were outside this check.

## Interaction check

The typo “Bokk” waited for me. After Undo, “Book” advanced to reading. I paused the send countdown on “ほん”, waited beyond two seconds and used Undo to reopen the reading.

The captures come from the branch’s UI tests with synthetic data. The separate hands-on check used the combined app on the same isolated Simulator.

<p>
  <a href="preference.png"><img src="preference.png" width="224" alt="Study settings explain the two-second delay and when a review goes to WaniKani"></a>
  <a href="typo.png"><img src="typo.png" width="224" alt="Typo feedback waits for the learner even when the answer counted"></a>
  <a href="pause.png"><img src="pause.png" width="224" alt="An exact answer gives the learner time to pause or use Undo"></a>
</p>

- [Study settings explain the two-second delay and when a review goes to WaniKani](preference.png)
- [Typo feedback waits for the learner even when the answer counted](typo.png)
- [An exact answer gives the learner time to pause or use Undo](pause.png)

## Scope

Advancing the final required answer can submit a real review in normal study. The test uses a synthetic account and checks cancellation and account replacement.

Reference · [WaniKani study settings](https://knowledge.wanikani.com/wanikani/app-settings/)

## Repeat the focused tests

From the repository root, set `IOS_SIMULATOR_UDID` to an isolated iPhone Simulator. Use the project wrappers to reproduce the selections below.

```sh
(
set -eu
: "${IOS_SIMULATOR_UDID:?Choose an isolated iPhone Simulator}"
export IOS_SIMULATOR_UDID
unset IOS_DESTINATION
make -C apps/ios generate
scripts/test-token-verification.sh --filter 'PreferencesManagerTests|ReviewPromptOrderPersistenceTests'
cd apps/ios
mkdir -p build
export IOS_SCHEME=Imiyomi-Unit

run=$(mktemp -d "$PWD/build/verification.XXXXXXXX")
echo "Verification files in $run"
export IOS_RESULT_BUNDLE="$run/Tests.xcresult" IOS_TEST_OUTPUT_LOG="$run/test.log"
export IOS_UI_TEST_RUN_ID="$(basename "$run")" IOS_FIXTURE_STORE_PATH="$run/fixtures"
export IOS_FOCUSED_MINIMUM_UNIT_TESTS=30
export IOS_FOCUSED_MINIMUM_UI_TESTS=2
./Scripts/test.sh \
  -only-testing:ImiyomiTests/ReviewAutoAdvanceTests \
  -only-testing:ImiyomiTests/ReviewPromptOrderPersistenceTests \
  -only-testing:ImiyomiTests/ReviewPromptOrderTests \
  -only-testing:ImiyomiUITests/ReviewAutoAdvanceUITests/test_exactPairAdvancesAfterPauseUndoAndTypoFeedback \
  -only-testing:ImiyomiUITests/ReviewPromptOrderUITests
)
```
