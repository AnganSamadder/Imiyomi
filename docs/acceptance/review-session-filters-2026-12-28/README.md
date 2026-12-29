# Filter a review session by subject type and level

A short session could still start with the wrong material for a learner’s goal. Session size now offers a subject type and an inclusive level range, with a count before committing.

`REVIEW-001` · `REVIEW-011` · `REVIEW-016` · `REVIEW-021`

## Reproduce

Choose a filter with no matches. Clear it, isolate a level-four kanji, then finish its reading and meaning. Reopen Reviews and confirm the remaining subjects are still due. With four matching subjects, type 5. Check the visible range while Done is disabled, correct the entry to 4 and dismiss the keyboard.

## What passed

20 unit and 4 UI tests passed on the iPhone 17e Simulator (iOS 27.2).

With four matches, entering 5 keeps Done disabled and shows the allowed range above the keyboard. Entering 4 enables Done. Clearing filters then keeps the limit at four. An opaque background fixed the contrast of the guidance above the keyboard. The dark-mode check at Accessibility Medium passed contrast and text clipping while typing.

App and test tree `ca26b071d83a6b3fc4aeed741f550617e01e5e3e` under `apps/ios`.

The native run used the Imiyomi test plan with serial execution. It reported zero skips and no runtime warnings. The app’s network guard detected no external requests. Live accounts, hardware and an active VoiceOver session were outside this check.

## Interaction check

Filtering to Level 4 left four matches. Typing five disabled Done and showed the one-to-four range. Clearing the filter brought back all 12 subjects and kept the custom four.

The captures come from the branch’s UI tests with synthetic data. The separate hands-on check used the combined app on the same isolated Simulator.

<p>
  <a href="no-matches.png"><img src="no-matches.png" width="224" alt="With no radicals due, the Clear filters action remains available"></a>
  <a href="range.png"><img src="range.png" width="224" alt="When only four subjects match, entering 5 shows the allowed range above the number pad"></a>
  <a href="limit.png"><img src="limit.png" width="224" alt="Clearing the filters keeps the learner’s four-subject limit"></a>
</p>

- [With no radicals due, the Clear filters action remains available](no-matches.png)
- [When only four subjects match, entering 5 shows the allowed range above the number pad](range.png)
- [Clearing the filters keeps the learner’s four-subject limit](limit.png)

## Scope

The filters apply to a fresh session. They do not alter WaniKani assignments or save a global preset.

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
cd apps/ios
mkdir -p build
export IOS_SCHEME=Imiyomi-Unit

run=$(mktemp -d "$PWD/build/verification.XXXXXXXX")
echo "Verification files in $run"
export IOS_RESULT_BUNDLE="$run/Tests.xcresult" IOS_TEST_OUTPUT_LOG="$run/test.log"
export IOS_UI_TEST_RUN_ID="$(basename "$run")" IOS_FIXTURE_STORE_PATH="$run/fixtures"
export IOS_FOCUSED_MINIMUM_UNIT_TESTS=20
export IOS_FOCUSED_MINIMUM_UI_TESTS=4
./Scripts/test.sh \
  -only-testing:ImiyomiTests/ReviewSessionFilterTests \
  -only-testing:ImiyomiTests/ReviewSessionSizeTests \
  -only-testing:ImiyomiTests/ReviewSessionViewModelTests/test_load_whenRateLimited_relaunchRestoresDeadlineBeforeQueueAccess \
  -only-testing:ImiyomiUITests/ReviewSessionFilterUITests \
  -only-testing:ImiyomiUITests/ReviewSessionSizeUITests
)
```
