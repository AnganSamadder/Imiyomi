# Ground and empty-queue actual-root baseline

October 6, 2026. Automated integration evidence only; no manual Simulator or website-comparison credit.

## Run

- Source: canonical `dba6552c` with only `apps/ios/project.yml` registering the two committed regression files.
- Scheme: `WaniKani-StrictFixtureAudit`; deny-all external transport, parallel testing disabled.
- Run ID: `ground-empty-actual-root-red-20261006`.
- Device: WaniKani Platform Gate 20260924, iPhone 17, iOS 26.0.1 (23A8464), UUID `67109B9F-D2FE-42FD-83E0-92AAE86306DD`.
- Start: 2026-10-06 20:21:41.162 UTC; finish: 20:22:39.727 UTC.
- Exit: 65. Four executed methods: two passed, two failed; zero skipped or expected failures.
- Exact structured output: [summary](red-summary.json), [tests](red-tests.json); complete quiet command log: [log](red-build-test.log).
- Local result bundle: `.local/project-ops/ground-empty-actual-root-red-20261006.xcresult` (ignored, not durable evidence).

## Observed behavior

1. Ground ordinary-account material comparison failed at the required nonnil detail material. Lesson material exists; full detail returns nil. Subsequent field assertions in that method were not reached.
2. Empty current queues failed four assertions across load/refresh and root reconstruction: assignment forecast advertises 12 due while Summary has zero. Summary/Review queue expectations and routed Reviews empty state did not fail.
3. Ground accepted-empty override passed through actual journaled local save, fresh readers and root reconstruction. This is fixture-only; no live personal note/synonym edit.
4. The exact strict-host method `RootFactoryScenarioIsolationTests/strictHostAdmitsOnlyTheActualFixtureRootGraph()` executed and passed. No credit is assigned to nonexistent selectors from older runs.

Inventory: SUBJECT-013/032/033, supporting LESSON-040/042; current availability/forecast comparisons for TODAY-005/007 and the routed empty Review state for REVIEW-019. No separate five-day forecast, new-user dashboard, Lesson-empty or Progress-empty state was audited by this run. These tests do not promote any parity verdict or prove the full persona's remaining history, catalog, Extra Study or appearance states.

## Technical Analysis

Problem: initial Ground material is split between Lesson and detail repositories; the legacy empty persona clears Summary and study queues but retains active due assignments.

Solution: preserve both actual failures before repair. The accepted-empty precedence and strict isolation pass are neighboring safety evidence, not substitutes for manual native comparison. Ground's shared default repair is the next bounded source change; coherent empty-account admission remains a separate pending platform change.
