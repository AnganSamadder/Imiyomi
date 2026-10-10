# Passing after repair: permanent refusal and retry controls

Native/app commit `004e775b0b256c1be8e86f360f4dd0a73501be9c`. Root's run
closed exit 0 at `2026-10-08 01:44:20.747 UTC`; observer phase 12.291s.
Eleven methods/thirteen executions passed, zero failures, skips or expected
failures. Two parameterized methods account for four executions.

The permanent-refusal test now preserves the explicit safe reason, refuses
programmatic Retry without another queue request, and preserves saved recovery.
Fresh-load cancellation clears the transient restriction. Offline, unrelated
nil-reason errors and the fixed-clock 429 deadline retain their retry behavior.
The corrected clear/save recorder still matches actual empty-queue persistence.
The critical shared-account readers, admission, direct study refusal, new-user,
empty-queue and actual strict root-factory neighbors also pass.

Both [initial failure](../executed-red/README.md) and
[corrected before-fix control](../executed-corrected-red/README.md) remain intact.
The test correction preceded the native repair; no product persistence change
was made to satisfy the mistaken initial save expectation.

## Exact execution

```sh
WANIKANI_UI_TESTING=1 WANIKANI_NETWORK_DENY_ALL=1 \
WANIKANI_UI_TEST_RUN_ID=review-permanent-refusal-green-20261008-0144 \
xcodebuild -project apps/ios/WaniKani.xcodeproj \
  -scheme WaniKani-StrictFixtureAudit -configuration StrictFixtureAudit \
  -destination 'platform=iOS Simulator,id=67109B9F-D2FE-42FD-83E0-92AAE86306DD' \
  -derivedDataPath .local/project-ops/critical-account-coherence-20261008/DerivedData \
  -resultBundlePath .local/project-ops/review-permanent-refusal-20261008/review-refusal-green03.xcresult \
  -only-testing:WaniKaniIntegrationTests/ReviewSessionLoadRefusalTests \
  -only-testing:'WaniKaniIntegrationTests/FixtureCriticalAccountCoherenceTests/criticalAccountSurvivesRefreshAndRootReconstruction()' \
  -only-testing:WaniKaniIntegrationTests/FixtureCriticalStatisticsAdmissionTests \
  -only-testing:'WaniKaniIntegrationTests/FixtureCriticalStudyRefusalTests/criticalStudyRefusesBeforeAcceptanceAndPublication()' \
  -only-testing:WaniKaniIntegrationTests/FixtureNewUserAccountCoherenceTests \
  -only-testing:'WaniKaniIntegrationTests/FixtureEmptyQueueAccountProjectionTests/test_emptyAccount_rootReaders_preserveReturningAccountAcrossRefreshAndRestoration()' \
  -only-testing:'WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/strictHostAdmitsOnlyTheActualFixtureRootGraph()' \
  -parallel-testing-enabled NO -maximum-concurrent-test-simulator-destinations 1 \
  -jobs 2 CODE_SIGNING_ALLOWED=NO -quiet test
```

Owned iPhone 17/iOS 26.0.1/build 23A8464. Root read the complete
[seven-line log](green03.log), [49-line summary](summary.json) and
[205-line tree](tests.json), including every selected method and both sets of
parameters. Standard xcresulttool readers exited 0; retained output bytes match
the generated files. This was a focused incremental run, not a final clean build,
full suite, XCUITest or manual interaction.

[Separate manual evidence](../manual/README.md) records the rendered control.
`REVIEW-029` remains partial: this passing run does not establish whole-route
website parity, deep navigation, keyboard behavior or spoken VoiceOver.
No owner account mutation, credential access, push or device reset occurred.

## Technical Analysis

The repair retains safe unavailability only for failed loading and shares the
same eligibility rule between the ViewModel action and disabled control. The
shared accepted-submission/reconciliation retry helper is unchanged.
