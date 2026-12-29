# Offer exact spelling in Extra Study

A tolerated typo can make it hard to practice spelling. Extra Study now has an optional exact-spelling check. The original tolerant behavior stays on by default.

`EXTRA-007` · `EXTRA-008` · `EXTRA-010` · `EXTRA-011` · `EXTRA-019` · `EXTRA-021`

## Reproduce

From Today, open Recent Mistakes. Enter a near miss, enable exact spelling and correct the draft. On a new question, hide the keyboard and cancel End Session. Choose Keep and Exit, resume from Today and relaunch. Discard the session and verify the draft stays gone.

## What passed

52 unit and 5 UI tests passed on the iPhone 17e Simulator (iOS 27.2). 6 Core tests passed under macOS network denial.

The adjacent retry case for a meaning entered on a reading question failed on main and passed with this change. Two keyboard scenarios also failed on main because they targeted a removed accessory. They now exercise Hide Keyboard in the toolbar and check that dismissal leaves the draft ungraded and the original counts intact. XCTest hit its animation wait limit in an earlier pass. The final run kept the same deadlines and assertions. The offline library and practice spelling branches share the same AppEntrySubmitButton. Each builds independently. After either lands, keep one definition when refreshing the other branch. An exact accepted server meaning takes precedence over a duplicate block. A blocked whitelist-only alternative stays rejected in the answer checker and details.

App and test tree `a0566eaf22564d172e38c223dbbfa2ff9b54e741` under `apps/ios`.

The native run used the Imiyomi test plan with serial execution. It reported zero skips and no runtime warnings. The app’s network guard detected no external requests. Live accounts, hardware and an active VoiceOver session were outside this check.

## Interaction check

In Recent Mistakes, exact spelling held “partt” at zero completed questions. Edit Answer restored my draft. Correcting it to “part” completed one question.

The captures come from the branch’s UI tests with synthetic data. The separate hands-on check used the combined app on the same isolated Simulator.

<p>
  <a href="retry.png"><img src="retry.png" width="224" alt="A near miss leaves all five questions outstanding and offers Edit Answer"></a>
  <a href="correct.png"><img src="correct.png" width="224" alt="Correcting the same answer advances progress once"></a>
  <a href="large.png"><img src="large.png" width="224" alt="The hint and Edit Answer stay visible in dark mode at larger text"></a>
</p>

- [A near miss leaves all five questions outstanding and offers Edit Answer](retry.png)
- [Correcting the same answer advances progress once](correct.png)
- [The hint and Edit Answer stay visible in dark mode at larger text](large.png)

## Scope

This setting applies to practice only. It does not change scheduling or send grades.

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
scripts/test-token-verification.sh --filter 'ExtraStudyAnswerCheckerTests|VocabularyKanjiReadingContractTests'
cd apps/ios
mkdir -p build
export IOS_SCHEME=Imiyomi-Unit

run=$(mktemp -d "$PWD/build/verification.XXXXXXXX")
echo "Verification files in $run"
export IOS_RESULT_BUNDLE="$run/Tests.xcresult" IOS_TEST_OUTPUT_LOG="$run/test.log"
export IOS_UI_TEST_RUN_ID="$(basename "$run")" IOS_FIXTURE_STORE_PATH="$run/fixtures"
export IOS_FOCUSED_MINIMUM_UNIT_TESTS=52
export IOS_FOCUSED_MINIMUM_UI_TESTS=5
./Scripts/test.sh \
  -only-testing:ImiyomiTests/ExtraStudyAnswerCheckerTests \
  -only-testing:ImiyomiTests/ExtraStudyDisplayMeaningPrecedenceTests \
  -only-testing:ImiyomiTests/ExtraStudyDisplayValueTests \
  -only-testing:ImiyomiTests/ExtraStudyMeaningPrecedenceTests \
  -only-testing:ImiyomiTests/ExtraStudySpellingTests \
  -only-testing:ImiyomiTests/StudyHubViewModelTests \
  -only-testing:ImiyomiUITests/ExtraStudySpellingUITests \
  -only-testing:ImiyomiUITests/ImiyomiUITests/test_extraStudyFixture_endConfirmation_preservesOrDiscardsOnlyOnChoice \
  -only-testing:ImiyomiUITests/ImiyomiUITests/test_extraStudyFixture_keyboardDismissal_neverGradesDrafts
)
```
