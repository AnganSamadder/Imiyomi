# Lesson material return: integrated focused gate

October6,2026. IDs LESSON-040/042 and SUBJECT-013/032/033, scoped material freshness.
Root preserved the [manual stale-reader failure](../ground-shared-material-manual-2026-10-06/README.md),
[actual-root red](red.md), [first five passing executions](first-repair.md)
and [held-answer retry red](busy-red.md). None is overwritten by this result.

## Technical Analysis

Problem: active Lesson route return skipped its material reader; a busy answer
retry could additionally miss a newer accepted Detail clear and grade old Floor.
Solution: active studying/quizzing refreshes only the current personal material,
invalidating its ready identity and old read generation while retaining queue,
phase, draft, session and answer owner. Answer checking does not suppress this
read; the obsolete task cannot publish and grading requires fresh readiness.
Save/submission/persistence-recovery safeguards remain unchanged; general
deferred handling for those states is not claimed. No full engine reload,
production dependency or persistence schema change. Caller cancellation was
already covered by the computed sessionIsActive guard; review withdrew that
concern after complete source tracing and the explicit passing execution.

Source4ea7ca20, Lesson VM blob6999dd98725e3d89a68337ab5ca04b543fbcd16b;
actual-root test a7443cb13069381bd32277f5a816ef699c2d19d7;
neighbor test68ec1021849904ef8e64903ce5421980c8c77908.
Independent review cleared the final bounded correction; no test weakening.

## Exact final focused result

20:56:16.885–20:56:47.710 UTC, session78846 exit0. Seven methods/nine executions
passed, zero failed/skipped/expected failures. Root fully read [summary](final-summary.json),
[complete tree](final-tests.json) and [complete quiet output](final-build-test.log).
Same strict67109/iPhone17/iOS26.0.1(23A8464) and three guards, parallel off.
Executed same-engine studying/quizzing, cancellation/retirement, failed lookup
retry, held-answer retry, fresh shared defaults, accepted-empty reconstruction,
and the exact actual-root graph isolation method.

Exact invocation from integration-runtime:

```sh
env WANIKANI_UI_TESTING=1 WANIKANI_NETWORK_DENY_ALL=1 WANIKANI_UI_TEST_RUN_ID=ground-material-route-entry-final-20261006 xcodebuild -project apps/ios/WaniKani.xcodeproj -scheme WaniKani-StrictFixtureAudit -destination 'platform=iOS Simulator,id=67109B9F-D2FE-42FD-83E0-92AAE86306DD' -derivedDataPath .local/project-ops/runtime-integration/DerivedData -resultBundlePath .local/project-ops/ground-material-route-entry-final-20261006.xcresult -parallel-testing-enabled NO -only-testing:WaniKaniIntegrationTests/FixtureLessonMaterialRouteEntryTests -only-testing:WaniKaniIntegrationTests/LessonMaterialRouteEntryTests -only-testing:WaniKaniIntegrationTests/FixtureStudyMaterialReaderTests '-only-testing:WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/strictHostAdmitsOnlyTheActualFixtureRootGraph()' -quiet test > .local/project-ops/ground-material-route-entry-final-20261006.log 2>&1
```

## Bounded manual and safety gate

The [manual packet](../ground-detail-to-lesson-refresh-manual-2026-10-06/README.md)
records the direct Detail clear → existing Lesson before Refresh/relaunch/navigation
could hide the defect, then cancellation, restoration, sampled appearances and
fresh public Helium pre/post comparison. Nine captures and the full interaction
log were independently reviewed. This bounded directional fix passed on7160;
automated passes alone would not prove it.
Spoken VoiceOver, full appearance/fault/orientation coverage and exact live edits
remain unverified. No inventory verdict promotion or exclusion is granted.

QA647's original808 product was recoverably copied before any later install:
`.local/project-ops/preserved-manual-product-80835d5d-20261006/WaniKani.app`.
Installed/copied dylib hashes both d56c652a30c24cbf63fcdcb05c1995176cc5d5adfee6ef8457a8792153dc9386.
Failed and accepted-empty namespaces remain intact. No live owner mutation,
credential access, push, main edit or parked guardrails change in this slice.
