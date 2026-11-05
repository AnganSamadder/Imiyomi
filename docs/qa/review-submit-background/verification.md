# Review Submit background verification

The Submit surround now continues the screen background when the keyboard is dismissed. The focused keyboard fill is unchanged.

## Evidence

- Before: accepted base `0f215d4`, with the new rendered regression test. The dark-mode check failed at the color comparison: the bar margin was RGB 40 and the empty screen margin was RGB 20, with a tolerance of 3 per channel.
- After: app and test source `4381006`, based on accepted main `3a759cb`. All three UI checks passed after integrating the tab-bar change. The later commit only updates these notes and screenshot evidence.
- Simulator: iPhone 17 Pro, iOS 26.0, portrait. Synthetic vocabulary review account, isolated storage, external transport denied.
- Three existing `RomajiTextFieldCompositionTests` passed before integration. Their source and input implementation are unchanged by the integrated commits.
- Each UI check enters a draft, dismisses the keyboard without grading, compares both margins beside and below Submit with the screen margin, submits the answer, and performs Undo. Checked light, dark, and Accessibility XXXL text.
- Manual check: submitted synthetic meaning `Room`, advanced to reading, typed `heya` as `へや`, and opened/dismissed Kana Chart with the draft preserved. The manual run produced no transport violation marker.
- Independent standards and specification review found no remaining actionable issue after correcting the test bitmap buffer lifetime.

| Before | After |
| --- | --- |
| ![Gray material strip](before-dark.png) | ![Matching screen background](after-dark.png) |

[Light appearance](after-light.png) and [largest text](after-dark-large.png).

## Reproduce

Run from `apps/ios` with a dedicated Simulator and generated project. The full legacy unit target currently has unrelated missing-type errors, including `DurableAccountCommunityCleanupBoundary` and `ReviewsViewModel`. For these focused runs, project generation temporarily set the `WaniKaniTests` source list to `WaniKaniTests/LogicTests/RomajiTextFieldCompositionTests.swift`. The tracked manifest was restored immediately after `make -C apps/ios generate`; this PR changes no project configuration or test exclusions.

```sh
IOS_SIMULATOR_UDID=<dedicated-simulator-udid> \
IOS_DERIVED_DATA_PATH=build/SubmitBackgroundDerivedData \
IOS_RESULT_BUNDLE=build/submit-background-integration.xcresult \
IOS_TEST_OUTPUT_LOG=build/submit-background-integration.log \
IOS_FIXTURE_STORE_PATH=build/fixtures/submit-background-integration \
IOS_UI_TEST_RUN_ID=submit-background-integration \
IOS_FOCUSED_MINIMUM_UNIT_TESTS=0 \
IOS_FOCUSED_MINIMUM_UI_TESTS=3 \
./Scripts/test.sh -only-testing:WaniKaniUITests/ReviewSubmitBackgroundUITests -jobs 2
```

The six-test pre-integration run also selected `WaniKaniTests/RomajiTextFieldCompositionTests` and required 3 unit tests plus 3 UI tests. Both successful runs passed the wrapper's test-count, denied-transport, and runtime-warning checks. Raw logs and result bundles remain local under `apps/ios/build`.

## Limits

The largest-text screenshot shows existing clipping in the question-count header, outside this bottom-background change. No full accessibility audit, landscape check, or hardware test was performed. Nothing was installed on a phone.
