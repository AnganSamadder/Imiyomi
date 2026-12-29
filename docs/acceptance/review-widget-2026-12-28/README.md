# Preview a privacy-aware review widget in Debug

A due count can be misleading after another review batch arrives. The Debug app now has a medium widget preview in Settings that uses only sample data.

`TODAY-003` · `TODAY-006`

## Reproduce

Open Review Widget in Debug Settings. Hide the details and change samples. Refresh a stale sample and return to Today. Test dark appearance, larger text and the native accessibility audit.

## What passed

6 unit and 2 UI tests passed on the iPhone 17e Simulator (iOS 27.2).

App and test tree `8993c47b8085eaa3df00d37eb631963831a3dbad` under `apps/ios`.

The native run used the Imiyomi test plan with serial execution. It reported zero skips and no runtime warnings. The app’s network guard detected no external requests. Live accounts, hardware and an active VoiceOver session were outside this check.

## Interaction check

In the Debug preview, I hid the sample count of 18 reviews. Switching to Out of date showed a refresh prompt. Refresh sample restored the original count.

The captures come from the branch’s UI tests with synthetic data. The separate hands-on check used the combined app on the same isolated Simulator.

<p>
  <a href="due.png"><img src="due.png" width="224" alt="Sample widget showing 18 due now and the next batch"></a>
  <a href="hidden.png"><img src="hidden.png" width="224" alt="Private mode hides the count and both times"></a>
  <a href="stale.png"><img src="stale.png" width="224" alt="Out-of-date notice and Refresh sample in dark appearance with larger text"></a>
</p>

- [Sample widget showing 18 due now and the next batch](due.png)
- [Private mode hides the count and both times](hidden.png)
- [Out-of-date notice and Refresh sample in dark appearance with larger text](stale.png)

## Scope

This is an in-app preview. A Home Screen extension needs a provisioned App Group, an account-bound snapshot and signed device testing. The preview is excluded from Release.

Reference · [Apple’s WidgetKit timeline guidance](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date)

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
export IOS_FOCUSED_MINIMUM_UNIT_TESTS=6
export IOS_FOCUSED_MINIMUM_UI_TESTS=2
./Scripts/test.sh \
  -only-testing:ImiyomiTests/ReviewWidgetTimelineTests \
  -only-testing:ImiyomiUITests/ReviewWidgetPreviewUITests
)
```
