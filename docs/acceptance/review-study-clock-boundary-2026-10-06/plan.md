# Review study timestamp boundary

October 6, 2026. Source base: `cfb832a9`. Scope: opt-in `ReviewSessionViewModel` timestamp dependency and these written criteria only. Root owns fixture wiring, regression tests, project configuration and the Xcode/Simulator lane. No runtime clock-coherence pass or parity promotion is claimed.

## Interface and safety facts

Add initializer argument `studyNow: (() -> Date)? = nil`, resolved once to the existing `now` closure when omitted. Place it before `now` to retain the final operational closure parameter and existing trailing-closure call behavior. Call `studyNow()` only at the existing `gradedAt` capture in `submitCurrentAnswer()`. Production and all unchanged callers continue to use the same clock as before.

Two safety facts define the boundary:

1. One grading event supplies one timestamp to the attempt record and pending completion; the accepted request must retain that exact frozen value through retries/relaunch.
2. Operational retry checks, reconciliation/journal transitions and session-save dates remain on `now`. A frozen study date must not freeze elapsed retry behavior or change the wall-clock date passed by the existing retry UI.

## Traced consumers

Source: `apps/ios/WaniKani/FeaturesApp/Reviews/ViewModels/ReviewSessionViewModel.swift`; locations below refer to the base commit.

- Around lines 1382–1425: `gradedAt` becomes `ReviewAttemptRecord.timestamp`, `PendingReviewSnapshot.updatedAt`, and `SessionItem.pendingUpdatedAt`. Non-graded guidance returns before this capture, so it creates no study event.
- Around line 1611: `next()` prepares `ReviewMutationPayload.createdAt` from `commit.updatedAt`, not another clock read. The pending identity readback around line 446 verifies equality between that payload and pending completion.
- Around line 830: legacy pending completion preparation also uses the persisted pending `updatedAt`. This edit does not normalize legacy dates or change journal schema.
- Around lines 2737, 2768 and 2846: restoration reconstructs pending/session/Undo timestamps from stored values. Attempt history restores `stored.timestamp`. Those paths are unchanged and must remain independent of the newly supplied study clock.
- Undo retains its existing pending timestamp/fallback rules. A genuinely new graded answer after Undo can sample the study clock again; retrying an already frozen submission cannot.
- Retry eligibility and deadline creation around lines 527, 596, 776, 1590, 1732, 1898 and 1981 keep `now`. Session snapshots, journal update times and accepted-finalization save times likewise retain the operational clock. No blanket `Date()` replacement is part of this change.

## Root-owned red/green criteria

1. **Reproduce the actual factory gap first.** In a fresh guarded ordinary high-workload account, obtain `makeReviewsViewModel`, load, answer subject 1000 through `submitCurrentAnswer`, then inspect the saved attempt/pending timestamp before `next()`. Expect the declared fixture study anchor. At the current root wiring this should fail because the ViewModel receives wall-clock `now` and no study override. A hand-built receipt with a fixed date is not a valid failing-before check.
2. **Wire and accept through that same factory.** Once root supplies the admitted fixture study clock, run the same path through `next()`. Assert attempt timestamp, frozen payload `createdAt`, accepted Review date, assignment/subject identity and published activity agree. For the declared unchanged workload seed, Today Reviews Completed becomes 19, previous-day stays 14, due count becomes 199, Days Studied remains 2, and `lastFullSyncDate` stays unchanged. This interface commit alone cannot make that test green because it intentionally does not wire the root.
3. **Default and operational behavior.** A focused ViewModel test that omits `studyNow` must retain an injected `now` timestamp. An opt-in test with distinct study/operational times must grade using the study value while an existing rate-limit/retry path uses the operational deadline. Preserve existing deadline assertions; do not add tests for labels or every call site.
4. **Restore a frozen submission.** Persist graded/pending work, recreate the ViewModel with a different study-clock value, then complete/reconcile using the saved payload. Require the original timestamp and one accepted submission/activity event. A failure, response-loss recovery or relaunch must not rewrite a frozen timestamp to the new study time. Exercise the real supported journal path, not private-field mutation.

The broader account-calendar, Lesson allowance, Extra Study window, namespace compatibility and manual appearance checks remain in `docs/acceptance/fixture-clock-coherence-2026-10-06/plan.md`. Existing October 2026 fixture receipts remain historical data; this interface does not migrate them to the January 2025 anchor.

## Verification and limitations

Worker verification: inspected initializer/callers and the grading→pending→payload→restoration chain; `git diff --check` passed. No build, test execution, Xcode, Simulator, browser, live request, or account mutation was performed. Root owns an actual-factory failing-before result, focused passing-after evidence after wiring, and committed-product manual validation.

Technical Analysis: one ViewModel clock currently serves both study dates and operational recovery. This opt-in dependency separates only the graded study timestamp while preserving default behavior, frozen-payload restoration and retry timing. The remaining integration risk is root choosing the correct admitted fixture clock; this preparatory change does not establish that wiring or prove full clock parity.

## Focused ViewModel contract addendum — October 6, 2026

Scope: REVIEW-020, REVIEW-021, REVIEW-023; supporting timestamp boundary for PROGRESS-007 and PROGRESS-012, not a Progress validation claim. Added `apps/ios/WaniKaniTests/ViewModelTests/ReviewStudyClockBoundaryTests.swift`, with one parameterized method, `frozenStudyTimestampSurvivesOperationalCooldownAndRestoration(usesStudyClock:)`, covering opt-in and default clocks (two executions when run).

The real ViewModel grades one radical, persists its attempt/pending timestamp, encounters an explicitly scripted operational retry deadline, and restores that pending work after the supplied study clock changes. Retrying before the deadline must send nothing. Advancing only the operational clock to the deadline must permit one accepted finalization, preserving the original timestamp on both requests and in the single-answer completion summary. Passing `nil` for `studyNow` checks the existing injected-`now` fallback. Snapshot save time remains operational.

The shared mock's automatic rate-limit error path derives its deadline from a preparation timestamp that equals the payload date; that assumption cannot model distinct clocks. This test therefore uses the existing scripted mutation-result seam with an explicit operational deadline, matching the production repository's operational journal date without editing shared mocks. It checks ViewModel gating/restoration, not production transport deadline calculation, disk persistence, root factory admission, activity projection or visual parity.

Status: source/diff review only; test compilation and execution are **unverified**. Root must register the new test source as needed and run it after acquiring the Xcode lane, alongside the actual-factory clock regression. No build, Simulator interaction, website observation, network request or live mutation occurred in this worker slice. No inventory status is promoted.
