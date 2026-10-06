# Lesson completion study clock

October 6, 2026. Source baseline `cfb832a9`. This bounded change implements the Lesson ViewModel dependency described in [the fixture clock plan](../fixture-clock-coherence-2026-10-06/plan.md). Root profile admission, repository clocks, calendar ownership and acceptance tests remain with the integrator. No clock test, build, website observation or manual Simulator check was executed for this source preparation. Requirement verdicts are unchanged.

## Contract and call sites

`LessonSessionViewModel` accepts optional `studyNow: (@Sendable () -> Date)? = nil` before `now`. Keeping `now` as the final closure parameter preserves existing unlabeled trailing-closure binding to the operational clock. It stores `studyNow ?? now` and calls it only when `saveCompletedAssignment` first creates `pendingCompletionStartedAt`. The closure returns a value on the existing `@MainActor`; no task, actor boundary or observable property is added. The checked project declares Swift language mode 5.0 and no explicit strict-concurrency, default-isolation or upcoming-feature override. This change does not alter those settings.

There are two paths into `saveCompletedAssignment`. `continueAfterCorrectAnswer` creates the first completion intent after the final correct answer. `retryPendingCompletion` enters it only after reconciliation proves `.confirmedNotStarted`. Both retain a non-nil timestamp. An old intent with no timestamp still needs that proof before its first timestamp is created; with an admitted study clock, that new timestamp comes from `studyNow`.

`submitPersistedLessonCompletion` sends the saved date to `repository.completeLesson(assignmentID:startedAt:)`. `currentLessonSessionSnapshot` persists the same date. Both restoration paths, `performLoad` when the pending assignment is missing and `restorePendingCompletionLock` when it is present, copy the stored date unchanged. A new clock cannot rewrite a frozen intent. Existing snapshot formats, clearing after confirmed completion and serialized persistence remain unchanged.

At this baseline, `AppContainer.makeLessonsViewModel` and `makeLessonContentReplayViewModel`, around lines 683 and 694, use the initializer defaults. The corresponding fixture factories, around lines 2231 and 2247, also omit both clocks. `App/AccountRuntime.swift` has two further default-clock callers. The direct test callers are in Lesson ViewModel, retirement and presentation-policy tests; the clock-bearing calls found by source search use the explicit `now:` label. No existing unlabeled trailing-closure call was observed. Keeping the parameter order still protects that initializer calling convention. Content replay does not create completion intents. Runtime compatibility remains subject to the focused checks below.

Queue failure presentation in `performLoad` and eligibility in `retryQueueLoad` continue to use `now`. The session persistence queue is untouched. No calendar, Lesson allowance calculation, receipt projection or network dependency changes in this slice.

## Acceptance criteria

1. Construct the guarded ordinary high-workload root in a fresh namespace with its declared study profile. Through `makeLessonsViewModel`, call `loadLessonPicker`, `toggleLessonSelection(10000)` and `startPickedLessons` to study only subject 8000 / assignment 10000. Start its quiz, submit its accepted meaning and continue. The persisted receipt and accepted Assignment must have `startedAt == profile.studyDate`, even when operational time differs. The test must not invoke `completeLesson` directly to supply its own date.
2. Restore a pending completion with a known timestamp, reconstruct the routed ViewModel, then reconcile and explicitly retry. The stored intent and both attempted submissions must retain the original timestamp. This also applies to a preserved historical timestamp that differs from the new study date. Profile admission must preserve or reject the old namespace explicitly, never rewrite it.
3. A default caller that provides only `now` must still use that clock for its initial timestamp. Existing exact-envelope, relaunch and legacy-missing-timestamp Lesson tests must remain green without changing their assertions.
4. Run the existing diagnostic Lesson queue-rate-limit check on its advancing operational clock. Early retry remains blocked and becomes eligible at the same deadline. A fixed study clock must not change queue-failure dates or retry eligibility.
5. After root wiring and a committed build, manually complete the same Lesson, refresh Today and Progress, then relaunch. The high-workload sequence is 15 recommended / 80 available / 200 reviews to 14 / 79 / 200; today's Lesson activity rises once, Days Studied stays 2 and full-sync freshness stays fixed, provided the declared seed/calendar remains the same. Capture the affected date/count family in Light, Dark and Accessibility Medium. This source patch alone does not prove any of these outcomes.

## Proposed focused checks for the integrator

The first regression should exercise criterion 1 through the actual guarded root factory before this dependency is wired. Use a fresh run ID, record the declared study date and assert fixture isolation has no external requests. Call `loadLessonPicker`, require subject ID 8000 / assignment ID 10000, then select only that assignment with `toggleLessonSelection(10000)` and require `startPickedLessons()` to succeed. The default five-item batch cannot enter its quiz at study index zero, so merely calling `load` and `startQuiz` is not this scenario. With the one-item selection, call `startQuiz`, use the subject's accepted meaning to call `submitCurrentAnswer`, require correct feedback, then call `continueAfterCorrectAnswer`. Read the confirmed assignment through the account repository or native subject-detail factory, and read its receipt through the existing fixture receipt inspection. Assert the exact study timestamp rather than a broad day window. Before wiring, the expected failure is wall-clock `startedAt` versus the declared study date, not a missing subject or queue setup error.

After wiring, rerun that same assertion and its Today/Progress projection checks. Keep reader reconstruction in the same namespace to prove the accepted event is not recreated. The expected allowance and activity deltas depend on root also wiring the repository study calendar and original seed dates; passing the ViewModel timestamp assertion does not establish those downstream gates.

For frozen-intent compatibility, reuse these existing tests in `LessonSessionViewModelTests.swift` rather than creating another repository mock:

- `test_retryPendingCompletion_whenStatusConfirmsNotStarted_reusesExactCompletionEnvelope`
- `test_retryPendingCompletion_afterRelaunch_reusesPersistedCompletionTimestamp`
- `test_retryPendingCompletion_whenLegacyIntentHasNoTimestamp_createsAndUsesOneSafeRetryTimestamp`
- `test_retryQueueLoad_validRateLimitWaitsUntilExactDeadlineThenRecoversSameQueueOnce`

An opt-in root recovery profile can extend the same checks to routed reconstruction if the integrator admits it explicitly. Do not silently mix the new ordinary study clock with existing diagnostic selectors. The existing operational rate-limit check supplies the neighboring deadline guard; no additional static-label tests are needed.

## Technical Analysis

Problem: the fixture's routed Lesson ViewModel creates completion dates from wall time while account activity readers use a declared scenario date. Replacing its whole clock would also alter operational retry behavior.

Solution: add one optional study clock, default it to the current clock and read it only when a completion timestamp does not yet exist. This preserves production defaults and frozen completion intent semantics. Integration, focused runtime checks and manual acceptance remain unverified.

## Focused clock contract prepared

`apps/ios/WaniKaniTests/ViewModelTests/LessonStudyClockTests.swift` adds one Swift Testing method, `frozenStudyIntentSurvivesReconstructionWhileOperationalRetryAdvances`, for LESSON-025/026/029. It reuses `MockLessonSessionRepository` and `MockStudyMaterialRepository`. A small lock-protected clock supplies deterministic operational time without sleeping or changing system time.

The method first checks a three-second queue deadline against an operational date one day after the fixed study date. Retry at 2.999 seconds must stay blocked; at three seconds it must load the same radical. The ViewModel then grades that radical and creates a completion intent. A simulated missing response leaves its timestamp frozen at the study date. A reconstructed ViewModel receives both a later operational date and a replacement study date. It must retain the original timestamp, request status without resubmitting, and submit that same timestamp only after explicit fixture-proven non-acceptance. Exact attempt IDs, dates and the single completion distinguish correct recovery from a rewritten intent or duplicate completion.

This fixture simulates an ambiguous failed response followed by confirmed non-acceptance. It does not prove accepted-response-loss reconciliation or root factory wiring. The test is source-prepared and unexecuted; root owns target registration and execution after its current UI lease. No result is claimed for this method, and no requirement verdict changes.
