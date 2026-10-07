# Lesson material on route return

October 6, 2026. Source baseline `9ef0cd63439a4dda0d17f1c4b974403315fe170a`. Scope: LESSON-040/042 and SUBJECT-013/032/033 shared-material freshness only. No whole requirement is verified by this slice.

The integrator reports a manual reproduction on committed product `80835`: ordinary active Ground Lessons cached the seeded note and Floor synonym; a native Detail edit accepted an empty value, but returning directly to the existing Lesson screen kept its stale material. The Lesson-owned save path worked. This worker has not repeated that observation and does not claim the integrator's screenshots as new evidence.

## Source boundary and safety facts

`LessonSessionView` invokes `loadWhenPresented` from its route-activity task. The ViewModel returns early for `.studying` and `.quizzing`; its material reader also returns early when the current subject was already loaded successfully. Fresh ViewModels can read accepted empty material, so reconstructing one would hide this defect.

The fix must refresh only the visible subject's personal material. It must retain phase, subject, queue, quiz position, answer draft, completion intent and account scope. A late read cannot publish after retirement, subject change or replacement by a newer read. A meaning prompt must not grade with old synonyms while its material refresh is pending or failed. Production account generation checks remain in the existing repositories; this slice must not bypass them.

Root owns composition, shared repositories, test target registration and the only build/Simulator lane. This worker owns the Lesson ViewModel, new focused tests and this packet. Reserved future paths are `.local/DerivedData-lesson-material-return` and `.local/results-lesson-material-return`; neither was created or used. Test namespaces start with `lesson-material-route-entry-` and a fresh UUID. No device is allocated.

## Acceptance criteria

1. Through the guarded ordinary active root, retain one Lesson ViewModel after it loads Ground subject 100 / assignment 42. Clear notes and synonyms through the actual Detail ViewModel's save operation, then call the existing Lesson's real `loadWhenPresented`. The visible material must equal the accepted empty snapshot.
2. Exercise studying and an ungraded meaning quiz. Return must preserve the exact saved Lesson snapshot, phase, subject, progress, draft and account projection. Require exactly one accepted local material mutation, no new write on return and no outbound request.
3. While a route-entry refresh is held, an old synonym must not grade. Retirement or cancellation must prevent a late result from publishing. A retry after a transient material failure must use the new authoritative material without rebuilding the Lesson queue or discarding its draft.
4. Root must run the new actual-root regression before integrating the fix and record the intended stale-material failure. After integration, run the same test plus the bounded cancellation/retry neighbors. This source-only worker runs no tests and claims no RED/GREEN result.
5. On the committed integrated product, manually repeat Detail clear followed by direct return to the already-open Ground Lesson, without Next/Previous, Refresh or relaunch. Verify empty values and retained context, then sample Light/Default, Dark/Default and Accessibility Medium. Preserve the original failure captures and compare personal-material semantics with the read-only public Helium reference. Live account mutation remains prohibited.

## Test-first checkpoint

`FixtureLessonMaterialRouteEntryTests.detailClearRefreshesExistingLessonOnRouteEntry` is parameterized over studying and quizzing. It uses the real root Detail writer and the same Lesson engine before and after route return. It compares the accepted snapshot and asserts unchanged persisted session, account scope/projection, draft and mutation log. Both executions are unexecuted in this worker. Root must register the new file before running it.

Technical Analysis: the accepted material exists in the shared repository, but the active Lesson engine never invalidates its per-subject read cache on route return. Refreshing the current material with existing ownership guards can close that gap without restarting study or rewriting the saved session.

## Proposed implementation and neighbors

For studying and quizzing, `loadWhenPresented` refreshes only the current subject's material. It defers during material save, answer checking, completion submission or session-persistence recovery. A forced material read cancels an older read, invalidates its cached-ready identity and acquires a new load generation. Meaning readiness becomes pending before the await, so old synonyms cannot grade during the refresh. Existing generation, current-subject, retirement and task-cancellation guards still control publication. No full Lesson load, persistence write, draft clear or quiz restart was added.

`LessonMaterialRouteEntryTests` adds two focused neighbors. `heldRefreshCannotGradeOldSynonymsOrPublishAfterOwnerEnds` covers caller cancellation and engine retirement with a deliberately late material result; the cancelled route can return again and read an authoritative empty snapshot without losing its draft or persisted session. `failedRefreshCanRetryWithoutRestartingQuizOrReusingRemovedSynonym` covers a transient lookup failure, route-entry retry and actual incorrect grading of the removed Floor synonym. The existing Lesson repository mock supplies session persistence; a small actor controls only material read outcomes. These tests are unexecuted here, as is the actual-root regression. Root owns registration, RED/GREEN execution and committed-product manual comparison.

## Review follow-up: route return during answer retry

The first proposal's busy guard skips a route return during answer checking; it does not defer that return. `routeReturnDuringHeldAnswerRetryCannotGradeRemovedSynonym` exposes this seam: fail material lookup, hold the subsequent answer retry, replace the shared store with an accepted empty snapshot, return to the same Lesson, then release the obsolete Floor read. The Lesson must retain its queue, subject, draft and saved session before grading, and must grade the removed synonym as incorrect afterward. This is a test-only checkpoint, unexecuted by this worker.

Cancellation review also raised a possible publication after caller cancellation. Source tracing shows `sessionIsActive` includes `!Task.isCancelled`, and it is checked immediately after awaiting the material task, before publication. Therefore the existing cancellation neighbor must be executed before changing that guard; no cancellation fix is justified by source inspection alone. A cancelled read's ready identity stays invalidated, so the next route entry creates a fresh generation. A superseded caller cannot clear or publish a newer read because publication also checks generation and subject identity.

The follow-up implementation removes only the answer-checking guard from route return. It leaves the answer-check task running and preserves its captured answer/owner; the forced material read invalidates and cancels the obsolete read, marks readiness pending, and reads current material under a new generation. When the old answer retry resumes, it cannot publish the obsolete result. It may grade only if the same answer/owner now has authoritative ready material; otherwise it returns without grading. This avoids a second deferred-refresh state machine for an already asynchronous read seam. Save, submission and persistence-recovery guards remain unchanged and are not claimed as general deferred handling. No cancellation code changed because the existing caller-context guard already checks cancellation. Both review follow-up commits remain source-only here; root owns RED/GREEN and manual verification.
