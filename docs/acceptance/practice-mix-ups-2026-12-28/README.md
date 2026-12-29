# Compare and practice items mixed up in Extra Study

A wrong answer can be the right answer for a different learned item. “Check for a Mix-Up” lets the learner compare alternatives, choose a pair and practice both before returning to the original question.

`EXTRA-002` · `EXTRA-007` · `EXTRA-008` · `EXTRA-010` · `EXTRA-019` · `EXTRA-021`

## Reproduce

Pick an ambiguous match, practice both items and return to the original retry. Reopen the comparison and check that one mistake still counts once. Test a reading ending in n and a guided correction.

## What passed

20 unit and 6 UI tests passed on the iPhone 17e Simulator (iOS 27.2). 6 Core tests passed under macOS network denial.

The previous layout moved the completion margin from 16 to 53 points. A regression test checks the same leading edge throughout. The workflow sends the new repository suite to the existing network-denied Core script. No workflow settings changed. Earlier runs timed out during XCTest animation waits. I split the checks by scenario and tested the longer retry flow on its own. All 26 original cases passed on the same build with unchanged deadlines and assertions. A regression covers a learned item with a contradictory block and a separate blocked alternative. Lookup follows the same exact-answer rules as practice.

App and test tree `d1320f086691111858ec25ced696286ecfcb7546` under `apps/ios`.

The native run used the Imiyomi test plan with serial execution. It reported zero skips and no runtime warnings. The app’s network guard detected no external requests. Live accounts, hardware and an active VoiceOver session were outside this check.

## Interaction check

Entering “roof” for 部 offered a pair with 屋. I reset the quiz, edited “rooff” and finished both items. Closing it restored the original mistake at zero of five. The original retry advanced the count to one.

The captures come from the branch’s UI tests with synthetic data. The separate hands-on check used the combined app on the same isolated Simulator.

<p>
  <a href="compare.png"><img src="compare.png" width="224" alt="A second confirmed mix-up in this session shows both meanings and the pair quiz"></a>
  <a href="retry.png"><img src="retry.png" width="224" alt="The quiz keeps an exact-spelling near miss available to edit"></a>
  <a href="complete.png"><img src="complete.png" width="224" alt="Both items are correct and the learner can return to the original question"></a>
</p>

- [A second confirmed mix-up in this session shows both meanings and the pair quiz](compare.png)
- [The quiz keeps an exact-spelling near miss available to edit](retry.png)
- [Both items are correct and the learner can return to the original question](complete.png)

## Scope

The count clears with the session. The feature excludes cached personal synonyms because older material does not preserve visibility. Pair practice never submits a review.

Reference · [WaniKani Extra Study](https://knowledge.wanikani.com/widgets/extra-study/)

## Repeat the focused tests

From the repository root, set `IOS_SIMULATOR_UDID` to an isolated iPhone Simulator. Use the project wrappers to reproduce the selections below.

```sh
(
set -eu
: "${IOS_SIMULATOR_UDID:?Choose an isolated iPhone Simulator}"
export IOS_SIMULATOR_UDID
unset IOS_DESTINATION
make -C apps/ios generate
scripts/test-token-verification.sh --filter 'ExtraStudyMixUpRepositoryTests|ExtraStudyAnswerCheckerTests'
cd apps/ios
mkdir -p build
export IOS_SCHEME=Imiyomi-Unit

run=$(mktemp -d "$PWD/build/verification.XXXXXXXX")
echo "Verification files in $run"
export IOS_RESULT_BUNDLE="$run/Tests.xcresult" IOS_TEST_OUTPUT_LOG="$run/test.log"
export IOS_UI_TEST_RUN_ID="$(basename "$run")" IOS_FIXTURE_STORE_PATH="$run/fixtures"
export IOS_FOCUSED_MINIMUM_UNIT_TESTS=20
export IOS_FOCUSED_MINIMUM_UI_TESTS=2
./Scripts/test.sh \
  -only-testing:ImiyomiTests/ExtraStudyAnswerCheckerTests \
  -only-testing:ImiyomiTests/ExtraStudyMixUpTests \
  -only-testing:ImiyomiTests/ExtraStudySpellingTests \
  -only-testing:ImiyomiTests/StudyHubViewModelTests/test_extraStudySession_auxiliaryAndQuestionKindAnswers_preserveNonGradedRetrySemantics \
  -only-testing:ImiyomiUITests/ExtraStudyMixUpUITests/testOnlyANewGradedMistakeShowsTheSessionRepeatLabel \
  -only-testing:ImiyomiUITests/ExtraStudyMixUpUITests/testReadingPairFinalizesGradedKanaAndKeepsGuidedDraftEditable

run=$(mktemp -d "$PWD/build/verification.XXXXXXXX")
echo "Verification files in $run"
export IOS_RESULT_BUNDLE="$run/Tests.xcresult" IOS_TEST_OUTPUT_LOG="$run/test.log"
export IOS_UI_TEST_RUN_ID="$(basename "$run")" IOS_FIXTURE_STORE_PATH="$run/fixtures"
export IOS_FOCUSED_MINIMUM_UNIT_TESTS=0
export IOS_FOCUSED_MINIMUM_UI_TESTS=1
./Scripts/test.sh \
  -only-testing:ImiyomiUITests/ExtraStudyMixUpUITests/testWrongMeaningOpensPrivatePairAndReturnsToOriginalRetry

run=$(mktemp -d "$PWD/build/verification.XXXXXXXX")
echo "Verification files in $run"
export IOS_RESULT_BUNDLE="$run/Tests.xcresult" IOS_TEST_OUTPUT_LOG="$run/test.log"
export IOS_UI_TEST_RUN_ID="$(basename "$run")" IOS_FIXTURE_STORE_PATH="$run/fixtures"
export IOS_FOCUSED_MINIMUM_UNIT_TESTS=0
export IOS_FOCUSED_MINIMUM_UI_TESTS=1
./Scripts/test.sh \
  -only-testing:ImiyomiUITests/ExtraStudySpellingUITests/testRetryMeaningTypoInDarkModeAtLargerText

run=$(mktemp -d "$PWD/build/verification.XXXXXXXX")
echo "Verification files in $run"
export IOS_RESULT_BUNDLE="$run/Tests.xcresult" IOS_TEST_OUTPUT_LOG="$run/test.log"
export IOS_UI_TEST_RUN_ID="$(basename "$run")" IOS_FIXTURE_STORE_PATH="$run/fixtures"
export IOS_FOCUSED_MINIMUM_UNIT_TESTS=0
export IOS_FOCUSED_MINIMUM_UI_TESTS=2
./Scripts/test.sh \
  -only-testing:ImiyomiUITests/ExtraStudySpellingUITests/testRetryMeaningTypoFromToday \
  -only-testing:ImiyomiUITests/ExtraStudySpellingUITests/testSavedQuestionStaysReachableThroughRefreshFailure
)
```
