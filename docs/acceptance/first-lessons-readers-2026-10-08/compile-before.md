# First execution: compiler failure, not behavior RED

Source `94253e6c`, October 8, 2026. Root-owned incremental strict run 15218
returned exit 65 before tests. Result summary reports unknown/zero tests,
start 03:00:48.757 UTC, finish 03:02:05.115 UTC. Root read the entire
[quiet compiler log](compile-before/initial-red01.log) and
[result summary](compile-before/summary.json). No test or manual pass is claimed.

The compiler identifies the throwing Core selector call inside `#require`:
`call can throw, but it is not marked with 'try' and the error is not handled`.
The correction evaluates the call with `try` first, then unwraps the optional
with the unchanged `#require`. Unsupported selection still throws before the
fatal-error root boundary; once admitted, the same actual-root assertions run.
No expectation, seed, selector or product behavior was weakened or implemented.

```sh
WANIKANI_UI_TESTING=1 WANIKANI_NETWORK_DENY_ALL=1 \
WANIKANI_UI_TEST_RUN_ID=first-lessons-initial-red-20261008-0304 \
xcodebuild -project apps/ios/WaniKani.xcodeproj \
  -scheme WaniKani-StrictFixtureAudit -configuration StrictFixtureAudit \
  -destination 'platform=iOS Simulator,id=67109B9F-D2FE-42FD-83E0-92AAE86306DD' \
  -derivedDataPath .local/project-ops/critical-account-coherence-20261008/DerivedData \
  -resultBundlePath .local/project-ops/first-lessons-initial-20261008/initial-red01.xcresult \
  -only-testing:WaniKaniIntegrationTests/HermeticFirstLessonsInitialAccountSeedTests \
  -only-testing:WaniKaniIntegrationTests/FixtureFirstLessonsAccountCoherenceTests \
  -only-testing:WaniKaniIntegrationTests/FixtureNewUserAccountCoherenceTests \
  -only-testing:'WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/strictHostAdmitsOnlyTheActualFixtureRootGraph()' \
  -parallel-testing-enabled NO -maximum-concurrent-test-simulator-destinations 1 \
  -jobs 2 CODE_SIGNING_ALLOWED=NO -quiet test
```

The run ID is a label, not its start timestamp. Root terminated only its prior
fixture app before this run; no namespace/device clearing or production graph
construction was performed. No worker build/UI/network operation ran. A single
targeted correction and same-check rerun follow; observed behavior RED remains
pending. This compiler failure stays immutable.

## Technical Analysis

- Problem: the macro's throwing argument needs its own explicit error handling.
- Solution: separate the throwing selector evaluation from optional unwrapping.
