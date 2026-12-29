# Offer reading-first and meaning-first review pairs

Some learners want to answer both sides of a subject together. Settings → Study now offers “Paired, Reading First” and “Paired, Meaning First”. Spaced remains the default.

`REVIEW-011` · `REVIEW-012` · `REVIEW-021` · `SETTINGS-025`

## Reproduce

Choose Reading First, open Reviews and answer the reading for 部. Undo, answer again and relaunch. Continue to the meaning for the same kanji. Repeat with the opposite preference in the scheduling tests.

## What passed

111 unit and 1 UI test passed on the iPhone 17e Simulator (iOS 27.2). 1 Core test passed under macOS network denial.

The original queue tests included English answers on reading prompts. Reproduced three failures by fixing the question order in the test harness. The updated cases still check each step, retry interval and Undo.

App and test tree `4eb28ecfa2f2b021113ff965d5e438bbb2f507a7` under `apps/ios`.

The native run used the Imiyomi test plan with serial execution. It reported zero skips and no runtime warnings. The app’s network guard detected no external requests. Live accounts, hardware and an active VoiceOver session were outside this check.

## Interaction check

I selected Paired, Reading First in Study settings. After answering the reading for 部, undoing it and answering again, Next opened the meaning for the same kanji.

The captures come from the branch’s UI tests with synthetic data. The separate hands-on check used the combined app on the same isolated Simulator.

<p>
  <a href="settings.png"><img src="settings.png" width="224" alt="Study preferences with Paired, Reading First selected"></a>
  <a href="reading.png"><img src="reading.png" width="224" alt="Reading prompt for 部 with 24 questions left"></a>
  <a href="meaning.png"><img src="meaning.png" width="224" alt="Meaning for the same kanji after relaunch with 23 questions left"></a>
</p>

- [Study preferences with Paired, Reading First selected](settings.png)
- [Reading prompt for 部 with 24 questions left](reading.png)
- [Meaning for the same kanji after relaunch with 23 questions left](meaning.png)

## Scope

Changing order applies to new sessions. Existing snapshots without this setting use the previous spaced behavior.

Reference · [WaniKani’s explanation of interleaving](https://knowledge.wanikani.com/wanikani/interleaving/)

## Repeat the focused tests

From the repository root, set `IOS_SIMULATOR_UDID` to an isolated iPhone Simulator. Use the project wrappers to reproduce the selections below.

```sh
(
set -eu
: "${IOS_SIMULATOR_UDID:?Choose an isolated iPhone Simulator}"
export IOS_SIMULATOR_UDID
unset IOS_DESTINATION
make -C apps/ios generate
scripts/test-token-verification.sh --filter 'ReviewPromptOrderPersistenceTests'
cd apps/ios
mkdir -p build
export IOS_SCHEME=Imiyomi-Unit

run=$(mktemp -d "$PWD/build/verification.XXXXXXXX")
echo "Verification files in $run"
export IOS_RESULT_BUNDLE="$run/Tests.xcresult" IOS_TEST_OUTPUT_LOG="$run/test.log"
export IOS_UI_TEST_RUN_ID="$(basename "$run")" IOS_FIXTURE_STORE_PATH="$run/fixtures"
export IOS_FOCUSED_MINIMUM_UNIT_TESTS=111
export IOS_FOCUSED_MINIMUM_UI_TESTS=1
./Scripts/test.sh \
  -only-testing:ImiyomiTests/ReviewCooldownIntervalRecoveryTests \
  -only-testing:ImiyomiTests/ReviewPromptOrderPersistenceTests \
  -only-testing:ImiyomiTests/ReviewPromptOrderTests \
  -only-testing:ImiyomiTests/ReviewRemainingQuestionCountTests \
  -only-testing:ImiyomiTests/ReviewServingPolicyTests \
  -only-testing:ImiyomiTests/ReviewSessionQueueTests \
  -only-testing:ImiyomiTests/ReviewWrapUpBatchTests \
  -only-testing:ImiyomiUITests/ReviewPromptOrderUITests
)
```
