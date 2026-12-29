# Break down answer accuracy by question and subject type

An overall percentage can hide a gap between reading and meaning. Expand Answer Accuracy in Progress to compare the counts behind each percentage.

`PROGRESS-015` · `PROGRESS-022` · `SUBJECT-037`

## Reproduce

Expand the breakdown, change the activity period and compare the denominators. Test a failed refresh with retained results, retry and inspect the layout in dark appearance with larger text.

## What passed

20 unit and 3 UI tests passed on the iPhone 17e Simulator (iOS 27.2). 9 Core tests passed under macOS network denial.

App and test tree `7331f467c6fc24931781aaa87e0dc5a4b0b653f7` under `apps/ios`.

The native run used the Imiyomi test plan with serial execution. It reported zero skips and no runtime warnings. The app’s network guard detected no external requests. Live accounts, hardware and an active VoiceOver session were outside this check.

## Interaction check

I expanded accuracy by subject type. Vocabulary showed 21 of 50 correct (42%) for both meaning and reading. Today’s separate review period had no retained reviews.

The captures come from the branch’s UI tests with synthetic data. The separate hands-on check used the combined app on the same isolated Simulator.

<p>
  <a href="accuracy.png"><img src="accuracy.png" width="224" alt="Progress separates reading and meaning with counts and percentages"></a>
  <a href="larger-text.png"><img src="larger-text.png" width="224" alt="The vocabulary breakdown stacks its counts at larger text in dark mode"></a>
  <a href="retained.png"><img src="retained.png" width="224" alt="A failed refresh marks retained data and leaves missing counts unknown"></a>
</p>

- [Progress separates reading and meaning with counts and percentages](accuracy.png)
- [The vocabulary breakdown stacks its counts at larger text in dark mode](larger-text.png)
- [A failed refresh marks retained data and leaves missing counts unknown](retained.png)

## Scope

Coverage is limited to available account statistics. The breakdown does not reconstruct historical activity from missing records.

Reference · [WaniKani correct percentage](https://knowledge.wanikani.com/widgets/correct-percentage/)

## Repeat the focused tests

From the repository root, set `IOS_SIMULATOR_UDID` to an isolated iPhone Simulator. Use the project wrappers to reproduce the selections below.

```sh
(
set -eu
: "${IOS_SIMULATOR_UDID:?Choose an isolated iPhone Simulator}"
export IOS_SIMULATOR_UDID
unset IOS_DESTINATION
make -C apps/ios generate
scripts/test-token-verification.sh --filter 'ProgressAnswerAccuracyTests'
cd apps/ios
mkdir -p build
export IOS_SCHEME=Imiyomi-Unit

run=$(mktemp -d "$PWD/build/verification.XXXXXXXX")
echo "Verification files in $run"
export IOS_RESULT_BUNDLE="$run/Tests.xcresult" IOS_TEST_OUTPUT_LOG="$run/test.log"
export IOS_UI_TEST_RUN_ID="$(basename "$run")" IOS_FIXTURE_STORE_PATH="$run/fixtures"
export IOS_FOCUSED_MINIMUM_UNIT_TESTS=20
export IOS_FOCUSED_MINIMUM_UI_TESTS=3
./Scripts/test.sh \
  -only-testing:ImiyomiTests/ProgressAnswerAccuracyTests \
  '-only-testing:ImiyomiTests/ProgressRetainedActivityPresentationTests/checkedHistoryRefreshFailureKeepsRetainedSnapshot()' \
  -only-testing:ImiyomiTests/ProgressSnapshotTests \
  -only-testing:ImiyomiUITests/ProgressCoverageUITests/testAnswerAccuracyExpandsIndependentlyOfReviewPeriods \
  -only-testing:ImiyomiUITests/ProgressCoverageUITests/testAnswerAccuracyExpandsIndependentlyOfReviewPeriods_darkLargerText \
  -only-testing:ImiyomiUITests/ProgressCoverageUITests/testFailedRefreshMarksRetainedCardsAndRetryClearsStaleState_darkLargerText
)
```
