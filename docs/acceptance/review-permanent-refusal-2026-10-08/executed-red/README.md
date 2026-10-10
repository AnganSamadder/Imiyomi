# Actual before-fix run: permanent retry failure and control discrepancy

Native source `e9788875`; TESTPREP import `798d58bb`, strict registration
`662d10e3`. Product and expectations stayed unchanged during this run. Exit 65,
finish `2026-10-08 01:33:26.323 UTC`; observer phase 30.206s. Three methods/four
executions: one method/execution passed; two methods/three executions failed.
Zero skips or expected failures.

The actual critical refusal preservation method passes. The new permanent spy
method fails five assertions: the safe reason is replaced by localized text
twice, Retry makes another queue request, and both later request counts are
consequently shifted. Those reproduce the observed load-only classification gap.
Retained recovery/save expectations in that method did not fail.

Both transient control parameters reach the expected empty state with exactly
two queue requests. Their only failure is the new `sessionSaveCount == 1`
expectation. That discrepancy needs source/contract analysis; it is not silently
treated as a product regression or removed to obtain GREEN. Initial outputs and
expectations remain retained here before any correction or source repair.

## Exact execution

```sh
WANIKANI_UI_TESTING=1 WANIKANI_NETWORK_DENY_ALL=1 \
WANIKANI_UI_TEST_RUN_ID=review-permanent-refusal-red-20261008-0134 \
xcodebuild -project apps/ios/WaniKani.xcodeproj \
  -scheme WaniKani-StrictFixtureAudit -configuration StrictFixtureAudit \
  -destination 'platform=iOS Simulator,id=67109B9F-D2FE-42FD-83E0-92AAE86306DD' \
  -derivedDataPath .local/project-ops/critical-account-coherence-20261008/DerivedData \
  -resultBundlePath .local/project-ops/review-permanent-refusal-20261008/review-refusal-red01.xcresult \
  -only-testing:WaniKaniIntegrationTests/ReviewSessionLoadRefusalTests \
  -only-testing:'WaniKaniIntegrationTests/FixtureCriticalStudyRefusalTests/criticalStudyRefusesBeforeAcceptanceAndPublication()' \
  -parallel-testing-enabled NO -maximum-concurrent-test-simulator-destinations 1 \
  -jobs 2 CODE_SIGNING_ALLOWED=NO -quiet test
```

Owned iPhone 17/iOS 26.0.1/build 23A8464. Complete [log](red01.log),
[69-line summary](summary.json) and [123-line tree](tests.json) read by root,
including all seven failure messages and both parameters. xcresulttool readers
exited 0; retained JSON/log bytes match generated outputs.

No new manual/website action or owner mutation occurred in this automated run.
`REVIEW-029` remains partial; appearance, manual disabled-control behavior and
VoiceOver remain open. The prior [manual discovery](../../fixture-critical-account-coherence-2026-10-07/manual/README.md)
is distinct evidence, not this run's result.

## Technical Analysis

The request-count seam proves the permanent refusal still retries. A neighboring
empty-queue save-count assertion is not yet a trustworthy control; diagnose it
without manufacturing an unnecessary recovery write.
