# Size a five-minute review session at a chosen pace

Subject counts can hide very different workloads. Choose “I have five minutes” in Session size to see how many subjects fit at 10, 15 or 30 seconds per question.

`REVIEW-002` · `REVIEW-011` · `REVIEW-016` · `REVIEW-027`

## Reproduce

Start with 12 two-sided items. At 15 seconds, expect eight subjects. At 30 seconds, expect four. Reopen the setup, cancel a change and try a custom size.

## What passed

26 unit and 7 UI tests passed on the iPhone 17e Simulator (iOS 27.2).

With four matches, entering 5 keeps Done disabled and shows the allowed range above the keyboard. Entering 4 enables Done. Clearing filters then keeps the limit at four. An opaque background fixed the contrast of the guidance above the keyboard. The dark-mode check at Accessibility Medium passed contrast and text clipping while typing. The five-minute option now follows Custom. Hiding the keyboard restored the estimate and kept the typed count.

App and test tree `33525811bdf0d2c79f723501cfab0cee02dc4458` under `apps/ios`.

The native run used the Imiyomi test plan with serial execution. It reported zero skips and no runtime warnings. The app’s network guard detected no external requests. Live accounts, hardware and an active VoiceOver session were outside this check.

## Interaction check

With 12 due, the five-minute option estimated eight subjects at 15 seconds a question. I picked 30 seconds and applied it. Reviews showed four subjects and eight questions.

The captures come from the branch’s UI tests with synthetic data. The separate hands-on check used the combined app on the same isolated Simulator.

<p>
  <a href="default.png"><img src="default.png" width="224" alt="A 15-second estimate gives eight subjects and leaves a minute for retries"></a>
  <a href="slower.png"><img src="slower.png" width="224" alt="Choosing 30 seconds per question changes the suggestion to four subjects"></a>
  <a href="dark.png"><img src="dark.png" width="224" alt="The estimate and manual override in dark appearance"></a>
</p>

- [A 15-second estimate gives eight subjects and leaves a minute for retries](default.png)
- [Choosing 30 seconds per question changes the suggestion to four subjects](slower.png)
- [The estimate and manual override in dark appearance](dark.png)

## Scope

The estimate never interrupts a session. It uses a pace the learner picks and collects no timing history.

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
cd apps/ios
mkdir -p build
export IOS_SCHEME=Imiyomi-Unit

run=$(mktemp -d "$PWD/build/verification.XXXXXXXX")
echo "Verification files in $run"
export IOS_RESULT_BUNDLE="$run/Tests.xcresult" IOS_TEST_OUTPUT_LOG="$run/test.log"
export IOS_UI_TEST_RUN_ID="$(basename "$run")" IOS_FIXTURE_STORE_PATH="$run/fixtures"
export IOS_FOCUSED_MINIMUM_UNIT_TESTS=26
export IOS_FOCUSED_MINIMUM_UI_TESTS=7
./Scripts/test.sh \
  -only-testing:ImiyomiTests/ReviewSessionFilterTests \
  -only-testing:ImiyomiTests/ReviewSessionPaceTests \
  -only-testing:ImiyomiTests/ReviewSessionSizeTests \
  -only-testing:ImiyomiTests/ReviewSessionViewModelTests/test_load_whenRateLimited_relaunchRestoresDeadlineBeforeQueueAccess \
  -only-testing:ImiyomiUITests/ReviewSessionFilterUITests \
  -only-testing:ImiyomiUITests/ReviewSessionPaceUITests \
  -only-testing:ImiyomiUITests/ReviewSessionSizeUITests
)
```
