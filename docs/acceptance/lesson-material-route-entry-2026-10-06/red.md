# Loaded Lesson material: executed failing baseline

October 6, 2026, 20:48:42.317–20:49:37.157 UTC. Process session64194 exited65.
One parameterized method executed twice: studying and ungraded quizzing both
failed at the material equality assertion. Zero passed/skipped/expected failures.
The accepted empty Detail snapshot exists, while the same Lesson engine retains
`Picture the ground beneath the line.` and `Floor`. All other context, persisted
session/draft, account scope/projection and mutation-log assertions executed
without reported issues. This matches the [manual direct-return failure](../ground-shared-material-manual-2026-10-06/README.md).

Source parent5402dddd plus project-only registration; no implementation repair.
Lesson VM blob `b93015bd09975491593a1e60d4642ec805a214b0`;
new test blob `a7443cb13069381bd32277f5a816ef699c2d19d7`.
Root read the complete quiet output, exact summary and complete test tree:
[summary](red-summary.json), [test tree](red-tests.json), [output](red-build-test.log).
These are automated contracts, not manual Simulator interactions.

Isolated platform device67109B9F-D2FE-42FD-83E0-92AAE86306DD, iPhone17,
iOS26.0.1(23A8464). Strict fixture scheme, all three guards, parallel testing off.
QA647/PID20442 and the preserved failed namespace were not touched.

Exact command from the integration-runtime worktree:

```sh
env WANIKANI_UI_TESTING=1 WANIKANI_NETWORK_DENY_ALL=1 WANIKANI_UI_TEST_RUN_ID=ground-material-route-entry-red-20261006 xcodebuild -project apps/ios/WaniKani.xcodeproj -scheme WaniKani-StrictFixtureAudit -destination 'platform=iOS Simulator,id=67109B9F-D2FE-42FD-83E0-92AAE86306DD' -derivedDataPath .local/project-ops/runtime-integration/DerivedData -resultBundlePath .local/project-ops/ground-material-route-entry-red-20261006.xcresult -parallel-testing-enabled NO -only-testing:WaniKaniIntegrationTests/FixtureLessonMaterialRouteEntryTests -quiet test > .local/project-ops/ground-material-route-entry-red-20261006.log 2>&1
```

## Technical Analysis

Problem: route return skips the active Lesson's material reader; accepted Detail
edits do not invalidate its cached value. The new contract keeps the existing
engine and uses the actual journaled writer, so reconstruction cannot hide it.
Solution remains pending: refresh only the visible material, preserving session,
draft and owner/generation protections. No parity verdict change or live mutation.
