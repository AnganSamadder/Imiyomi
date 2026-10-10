# Ordinary active Lesson allowance restoration — TESTPREP

October 8, 2026. Prepared on `3394f231` in the existing isolated
`feat/first-lessons-initial-behavior-20261008` worktree. One adjacent-risk
regression, not an active-profile repair or first-lessons acceptance.

## Independent seed facts and predicted failure

The [ordinary active contract](../active-account-coherence-contracts-2026-10-06/plan.md)
and [seed integration record](../active-seed-clock-contracts-2026-10-06/seed-integration.md)
declare level 4, 29 assignments and the ordinary ordered Lesson queue:
assignment 42 / subject 100 Ground Radical, 43 / 101 School Kanji, and
44 / 102 School Vocabulary. The chosen mutation is the literal **42 / 100**;
these are existing synthetic fixture identities, not official API provenance.
No local first-lessons ID, content selector or typed recovery script is used.

At the inspected source, `UITestDashboardFixture.now` is epoch 1736956800.
Initial assignments 10–35 each retain a distinct identity and the same historical
start at epoch 1736870400 (one day earlier). The three Lesson assignments are
visible stage 0, unlocked at the study date, with no start/Review availability.
Default Study Settings declares maximumDailyLessons 15; no initial start is on
the admitted Gregorian/GMT study day. The independent expected allowance is
therefore **15 before acceptance, 14 after one accepted start, still 14 after
same-namespace reconstruction**. Remaining queue is exactly 43/101, 44/102.

Source trace in `AppFlow/AppContainer.swift` at this base:

- `dashboardAssignments` declares all 26 historical starts at `now - 86400`.
- Canonical active admission replaces `resolvedDashboardAssignments` with the
  admitted account's assignments, including restored confirmed Lesson starts.
- `makeFixtureLessonSessionRepository` copies every nonnil dashboard `startedAt`
  into `seededStartedAt` when an admitted study profile exists.
- `fetchDailyLessonAllowance` counts `seededStartedAt + acceptedStarts.v1` dates
  on the study day. The confirmed assignment 42 now appears in both sources after
  reconstruction, predicting **13 instead of 14**. This is a source prediction,
  not observed RED; no execution is claimed.

## One actual-root contract

```text
WaniKaniTests/FixtureActiveLessonAllowanceRestorationTests/test_activeLessonAllowance_confirmedStart_isCountedOnceAfterRootReconstruction
```

One Swift Testing method, one intended execution. It creates actual
`RootAppRuntime` with explicit fixture/authentication/scenario arguments,
deny-all environment and policy preflight, a production-construction trap, a
unique run namespace and owned teardown. It requires an admitted active profile
with the literal fixed clock, Gregorian calendar and GMT zone.

The test establishes literal seed identities, initial queue, maximum and allowance
before completing only assignment 42 at the admitted study date. It requires the
same-ID Radical stage-1 assignment with nil next availability/pass/burn dates,
unchanged nonchosen assignments, unchanged Review history and full-sync date.
It captures completed-assignment and accepted-start receipts as opaque bytes:
no decoding, migration, rewriting or fabricated receipt is used.

Repeated allowance/queue reads and actual Today/Progress load/refresh run before
and after the existing process-relaunch seam reconstructs the same namespace.
They require allowance 14, queue 43/44, unchanged complete account/profile and
receipt bytes, one Lesson activity on the fixed study day and **26 distinct
historical Lessons on the prior day**. Equal historical timestamps must not be
erased or collapsed into one event. Exactly one succeeded Lesson mutation is
allowed in the first root; reconstructed reads must record no mutations. Both
roots must record no external request. No replay submission or Review mutation
is added to this adjacent boundary.

## Ownership, checks and limits

Only the new test and this plan are owned. Existing seeds/tests, selectors,
AppContainer/runtime, storage, registry and project registration are untouched.
Root owns registration, meaningful RED, any repair, GREEN/neighbors and manual
acceptance after the current first-lessons slice. The test prepares assertions;
it does not prove a fix, compile, pass, official behavior or inventory acceptance.

Static source/API trace, full staged diff, named-path scope and whitespace are
reviewed before commit. No build, test, Simulator, browser, network, credential,
account or storage job is run by this worker. Namespace setup/teardown and the
single fixture mutation are code for a later root-owned execution, not performed
during preparation. No push.

## Technical Analysis

Problem: restored confirmed Lesson starts can enter both the dashboard-derived
seed dates and the accepted-start ledger, consuming the daily allowance twice.
Solution: prepare one observable root-restoration contract requiring identity-
correct single consumption while retaining historical starts and opaque receipts.
No production implementation is included.
