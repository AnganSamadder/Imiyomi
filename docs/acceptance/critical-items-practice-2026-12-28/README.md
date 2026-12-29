# Practice Critical Items directly from Progress

Critical Items showed where learners struggled but gave no direct way to rehearse those items. A short local quiz now opens from the list and returns there on completion.

`PROGRESS-006` · `PROGRESS-019` · `EXTRA-021`

## Reproduce

Open Progress, start Critical Items practice, miss a question, retry, finish and return to the list. Include hidden items and a shared glyph in synthetic tests.

## What passed

7 unit and 1 UI test passed on the iPhone 17e Simulator (iOS 27.2). 9 Core tests passed under macOS network denial.

A wider run also exposed a pre-existing Extra Study retry failure for a meaning typed into a reading question. It reproduced on main. The separate spelling change covers that behavior. The focused result above includes only Critical Items.

App and test tree `5e889a70d21fde2bf68418600abcd418f8f0af23` under `apps/ios`.

The native run used the Imiyomi test plan with serial execution. It reported zero skips and no runtime warnings. The app’s network guard detected no external requests. Live accounts, hardware and an active VoiceOver session were outside this check.

## Interaction check

I opened Critical Items from Progress. “House” prompted a retry for 部屋. “Room” and “へや” completed both questions, and Back to Progress returned to the list.

The captures come from the branch’s UI tests with synthetic data. The separate hands-on check used the combined app on the same isolated Simulator.

<p>
  <a href="start.png"><img src="start.png" width="224" alt="Critical Items offers two practice questions and explains what stays unchanged"></a>
  <a href="retry.png"><img src="retry.png" width="224" alt="A missed meaning for 部屋 shows the expected answer and offers Try Again"></a>
  <a href="finish.png"><img src="finish.png" width="224" alt="After two questions the learner can return to Progress"></a>
</p>

- [Critical Items offers two practice questions and explains what stays unchanged](start.png)
- [A missed meaning for 部屋 shows the expected answer and offers Try Again](retry.png)
- [After two questions the learner can return to Progress](finish.png)

## Scope

This practice does not change WaniKani review intervals or replace Extra Study. The list depends on the available review statistics.

Reference · [WaniKani item lists](https://knowledge.wanikani.com/widgets/item-lists/)

## Repeat the focused tests

From the repository root, set `IOS_SIMULATOR_UDID` to an isolated iPhone Simulator. Use the project wrappers to reproduce the selections below.

```sh
(
set -eu
: "${IOS_SIMULATOR_UDID:?Choose an isolated iPhone Simulator}"
export IOS_SIMULATOR_UDID
unset IOS_DESTINATION
make -C apps/ios generate
scripts/test-token-verification.sh --filter 'ProgressLocalActivityRepositoryTests'
cd apps/ios
mkdir -p build
export IOS_SCHEME=Imiyomi-Unit

run=$(mktemp -d "$PWD/build/verification.XXXXXXXX")
echo "Verification files in $run"
export IOS_RESULT_BUNDLE="$run/Tests.xcresult" IOS_TEST_OUTPUT_LOG="$run/test.log"
export IOS_UI_TEST_RUN_ID="$(basename "$run")" IOS_FIXTURE_STORE_PATH="$run/fixtures"
export IOS_FOCUSED_MINIMUM_UNIT_TESTS=7
export IOS_FOCUSED_MINIMUM_UI_TESTS=1
./Scripts/test.sh \
  -only-testing:ImiyomiTests/CriticalItemsPracticeTests \
  -only-testing:ImiyomiUITests/CriticalItemsPracticeUITests
)
```
