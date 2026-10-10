# Critical initial-statistics fixture: study limitation review

## Scope and recommendation

Use an explicitly read-only ordinary critical persona for the bounded repair.
Keep its initial statistics readable, but withhold study acceptance until the
confirmed-result contract exists. Do not silently keep baseline counters labeled
as current after an accepted Review.

This is source-only advice, not implemented or tested behavior. Native source
was inspected in `fixture-critical-account-contract-20261007` against
`784e61d3b4f7596eea987d8ea65733532e90e991`; the inspected app/Core files have no
diff from that base. The critical plan and its complete design addendum were read
at `1488c0aca0912becf324f4bb1170ae143e281423`, path
`docs/acceptance/fixture-critical-account-coherence-2026-10-07/plan.md`.
This note is added separately on the clean worker branch after
`f332a0a7acb11ac9923c4e6a81f9d09f5a9b3565`. No Burned source is imported into
the critical baseline, and no source, test, project or existing evidence is edited.

Root's proposed seed has only Room 301 / assignment 2301, vocabulary, stage 2,
started and visible, with nil review availability. Remaining relationship/browser
subjects are explicitly locked and unassigned. Level 4, the profile and study
clock are declared; there are no lessons or due reviews. This proposal supplies
no fabricated scheduler or cohort history. It is not an accepted implementation,
executed result or claim that the current legacy persona already has these facts.

## Existing exposed paths

Paths below start at `apps/ios/`; line references describe the inspected base.

| Entry or boundary | Concrete path and current behavior |
| --- | --- |
| Native tabs and factory ownership | `WaniKani/AppFlow/RootAppView.swift`, `primaryRootView(for:)`, presents `LessonSessionView` and `ReviewSessionView`; Today navigation reaches those same routes. `UITestDashboardAppContainer.makeLessonsViewModel` at AppContainer line 2281 and `makeReviewsViewModel` at 2258 inject the fixture repositories without a critical study-support gate. Root review effect ownership prevents retired-account effects, not unsupported statistics publication. |
| Lesson load and start | `LessonSessionViewModel.load` calls `performLoad(generation:)`, which calls `fetchLessonQueue`, then restores or persists a session. `startQuiz()` at 1324 moves study to quiz; `startPickedLessons()` at 1549 starts the advanced selection. `canStartPickedLessons` checks queue/loading/selection state, not account mutation support. `LessonSessionView` exposes "Start Lesson Quiz" and "Batch, Please". Its keyboard and `lesson-submit-button` actions converge on the same viewmodel. |
| Lesson acceptance and retry | `submitCurrentAnswer`, `continueAfterCorrectAnswer`, `saveCompletedAssignment`, and `submitPersistedLessonCompletion` lead to `UITestLessonSessionRepository.completeLesson(assignmentID:startedAt:)` at AppContainer line 7398. `retryPendingCompletion` can call reconciliation instead; `reconcileLessonCompletion` can publish an already accepted start. `completeLesson` writes the accepted ID/start ledger before calling `publishConfirmedLesson`, so a late store rejection alone is too late to prevent local acceptance. |
| Review answer and acceptance | `ReviewSessionView.actionButtons` exposes `review-submit-button`, then "Next" or "Retry Save". Keyboard submission also calls `ReviewSessionViewModel.submitCurrentAnswer`, which grades and persists local pending progress. `next()` at 1587 prepares a frozen mutation, calls `submitReviewMutation`, or finalizes an already accepted one. Both direct `submitReview` overloads converge on the private method at AppContainer line 6060, which writes server-acceptance ledgers and records success/deduplication. |
| Review confirmation | `finishAcceptedMutation` calls `finalizeAcceptedReviewMutation`; its private implementation at AppContainer line 6762 checks the accepted durable journal, prepares cleaned recovery data and calls store `finalizeConfirmedReview` at 5790. `ReviewMutationAcceptedResult`, `WaniKaniCore/Models/Review.swift:142`, contains a Review and optional assignment, not a lifetime-statistics response. |

At this base `.criticalItems` maps to legacy `.activeMidLevel` and is not admitted
as a canonical critical profile. Its mutable queues are inherited legacy queues,
not the proposed read-only seed. The new initial/read contract does not certify
those study paths. Lessons and Reviews have separate statistic implications:
lesson quiz attempts must not become lifetime Review answers. A legitimate lesson
publication preserves supplied statistics unchanged. Reviews need a separately
declared synthetic accepted statistic/result rule and checked receipt authority;
neither answer totals nor retained Review events establish lifetime streaks.

## Smallest gate for root's proposed seed

Reuse `UITestFixtureAccountProjectionStore.StoreError: LocalizedError` at
AppContainer line 5624. Root can add one explicit unsupported-study case and a
small internal guard based on the validated envelope's critical study profile.
The case and helper names remain root-owned. Suggested message:

> This fixture supports initial statistics only. Lessons and reviews are unavailable until confirmed study-result publication is supported.

Do not make `snapshot()` or every `load()` throw that limitation. Today, Progress,
Subject Detail and checked statistics reads must remain available. Admission and
payload validation still fail closed for malformed or incompatible data. This
study restriction applies to the newly admitted ordinary critical profile, not
all named scenarios or nil-projection legacy/diagnostic repositories.

Invoke the guard at these boundaries, before state changes:

- Lessons: `fetchLessonQueue` before restoration/discard/persistence; also
  `fetchAvailableLessonQueue` for the advanced picker. Guard `completeLesson`
  before completion-envelope or accepted ID/start writes, and
  `reconcileLessonCompletion` before confirmed publication. Enforce inside
  `publishConfirmedLesson` too, so a direct store call cannot bypass the policy.
- Reviews: `startReviewSession` before returning work or consuming scripted
  state; `submitReviewMutation` before changing the durable journal; the common
  private `submitReview` before accepted-ledger writes or success records; and
  `finalizeAcceptedReviewMutation` before cleanup/publication. Enforce inside
  `finalizeConfirmedReview` for direct store calls. A critical recovery attempt
  through `reconcileReviewMutation` must not turn unsupported state into an
  actionable accepted result; preserve its journal and report the limitation.

The factory-owned `accountProjection` already reaches both repositories. One
store-owned profile decision avoids a global flag or duplicated persona checks
in generic session views. Existing `.failed(message)` presentations can expose
the localized reason; their Retry routes must still fail without study acceptance.
Do not represent unsupported actions as network faults or require repeated Retry
to make them work. UI disabling alone cannot protect repository/direct callers.

Keep `availableLessonSubjectIDs()` and Today reads truthful for the declared
empty lesson queue. Zero due work follows the proposed account, not a policy
that discards work and pretends it was absent. Keep `saveReviewStateData` as local
metadata persistence, preserving statistics and account state; it is not a
confirmed study result. Never clear an existing journal, namespace or receipt
to install this limitation. Existing content replay is a separate read path:
`startQuiz()` already requires `contentReplayRequest == nil`; do not give replay
study-acceptance or lifetime-statistics credit.

## Observable acceptance and limits

Root's next bounded checks should establish all of the following:

1. The actual ordinary critical root admits the declared initial account and
   statistics. Today reports truthful zero lessons/due reviews; Progress and
   Room Detail retain the agreed identity, assignment and complete initial
   statistic through refresh and reconstruction.
2. Opening either study tab, advanced lesson selection or a supported retry
   reports the explicit fixture limitation. No graded prompt, successful lesson
   completion or accepted Review can be reached through controls or keyboard.
   A disabled control must have a visible/accessibility-readable reason.
3. Direct repository and confirmed-store acceptance/finalization calls reject
   with the localized limitation before any accepted ID ledger, completed-start
   record, receipt, account/history/statistic publication or journal cleanup.
   Preserve an existing recovery journal byte-for-byte at the checked boundary.
   Do not claim merely hiding buttons establishes this result.
4. Account, statistics, profile and full-sync freshness remain unchanged across
   failed attempts and reconstruction. No successful/deduplicated study mutation
   or external request is recorded; production construction remains trapped.
   Distinguish allowed local metadata from confirmed account publication.
5. Existing active/empty/new-user and dedicated diagnostic behavior remains
   compatible. Absence of statistics stays unspecified and is not backfilled.

An alternative that keeps Review completion enabled needs persisted validity
metadata and consistent baseline-only labels in every statistics reader,
including Progress critical membership and Detail streaks. A warning shown only
before submission cannot make stale counters current after refresh/relaunch.
That is more work than withholding study for this initial-only fixture.

No build, test, Simulator, Helium or network action occurred here. This note adds
no guard and proves no native presentation. TODAY-011, PROGRESS-006, SUBJECT-037
and full study-capable critical-persona readiness remain partial. Re-enable study
only after root declares and executes the confirmed result/receipt/statistics
contract, including write failure, recovery, exact/stale replay and atomic
assignment/history/statistic/journal publication. No official streak formula or
new fixture machinery is inferred here.

## Technical Analysis

- Problem: existing critical study routes can accept work without an account-owned
  lifetime-statistics result, while initial/read coherence alone cannot certify
  those mutations.
- Solution: recommend a profile-scoped, explicitly explained read-only limitation
  at session and direct confirmation boundaries; root owns implementation and
  execution.
