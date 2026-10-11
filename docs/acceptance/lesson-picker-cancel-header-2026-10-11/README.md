# Lesson picker Cancel header acceptance intent

Scope: LESSON-002/014/034. Base
`b3eaf739eaff0247b85060fa361bc2d08781bb4b` retains the Ground display supplement
and its synthetic-content notice. These gates were written before implementation;
the root results below supplement that intent, without a whole-ID parity verdict.

## Retained failure and source boundary

The October 10 manual packet
`docs/acceptance/lesson-return-header-go-integration-2026-10-10/manual-test-log.md`
records Cancel at UTC22:29:28, light/default, capture
`simulator/LESSON-002-03-cancel-retained-cursor-cropped-header-light-default.png`.
The original was inspected: Barb remains visible in the study card, while only
the bottom strip of the main hero header remains onscreen. The log retains the
Barb1/5 cursor and labels this CANCEL-CROP, not accepted header restoration.

The picker sheet's `onDismiss` currently returns before issuing its header scroll
request unless a successful Batch recorded an accessibility-focus intent.
Cancel deliberately records no such intent. The correction separates the visual
header request from that Batch-only focus decision: every dismissal back to an
existing study subject requests the header; successful Batch alone still resolves
its existing deferred subject-focus intent. Non-study/nil-subject dismissal does
not issue a header request.

Safety facts: Cancel must not start a batch, advance a subject, grade an answer,
mutate account/allowance/queue data or gain successful-Batch accessibility focus.
Accepted same/different-subject Batch header/focus behavior must stay intact.
The Ground examples and synthetic-content notice are untouched.

## Root-owned manual gates

1. On the committed built candidate, open a first-Lessons study subject, move the
   viewport down enough to hide its header, open Advanced Lesson Picker, then
   tap Cancel. After dismissal settles, the complete main header and study
   subject/progress must be visible; subject and batch cursor must be unchanged.
   Repeat light/dark at default/accessibility-medium text, including a subject
   later than the first item and repeated open/Cancel cycles.
2. Change picker selection and Interleave, then Cancel without Batch. The active
   study queue, cursor and account/allowance counts must not change. Reopening
   the picker must retain its existing selection policy, without an implicit
   successful-start callback. Interactive sheet dismissal should restore the
   header through the same path, where the platform permits it.
3. Recheck accepted same-subject and different-subject Batch, Please flows:
   settled full header and correct new study cursor, with the existing focus
   behavior. Distinguish transient animation frames from the settled result.
4. On Ground, cancel and then navigate to Examples. Glyph/examples and the
   explicit synthetic-content notice must still render. No mnemonic, official
   content parity or lower-study scroll fix is claimed by this patch.

## Validation plan and limits

The defect is the sheet-dismissal-to-rendered-scroll boundary. The existing pure
`LessonStudyAccessibilityFocusIntent` seam correctly returns nil on Cancel and
already tests successful/stale Batch and late callbacks. Changing that policy or
adding a source-text/private-view assertion would not prove header rendering.
No new contract test is added. Behavioral RED/GREEN and fresh build, tests,
screenshots and manual acceptance are not run in this source-only lane.

Useful existing root-owned focused selectors, not run here:

- `LessonSessionPresentationPolicyTests/test_studyAccessibilityFocusIntent_pickerDismissedWithoutDeferredTransition_returnsNil`
- `LessonSessionPresentationPolicyTests/test_studyAccessibilityFocusIntent_successfulPickerCompletionWithSameSubject_defersFocus`
- `LessonSessionPresentationPolicyTests/test_studyAccessibilityFocusIntent_successfulPickerCompletion_defersAndConsumesMatchingSubject`
- `LessonSessionPresentationPolicyTests/test_studyAccessibilityFocusIntent_pickerDismissalWithStaleSubject_clearsIntentWithoutFocus`
- `LessonSessionPresentationPolicyTests/test_studyAccessibilityFocusIntent_lateCompletionAfterDismissalAndReopen_doesNotRefocusOnCancel`
- `LessonSessionViewModelTests/test_loadLessonPicker_whenCancelled_thenReopenedErrorAndRetry_neverStartsUnreadyQueue`

These retain focus/load behavior; they are not rendered Cancel-header proof.
Root owns Xcode, Simulator, shared project/test registration and evidence indexing.
Empty reserved local paths are `.local/DerivedData-lesson-picker-cancel-20261011`
and `.local/results/lesson-picker-cancel-20261011`; no jobs run here.

Swift CLI `swiftc -frontend -parse` passed before and after the source change,
each with a unique temporary module-cache path. This proves syntax only, not
typechecking or behavior. `git diff --check` passed. No shared source, fixture,
existing test, project or index changed; the only source delta is the picker
dismissal callback and its visual scroll request.

## Technical Analysis

October11 root focused01 shell exit0 but result unknown, zero tests. All outputs
are retained in `focused01-zero-tests.log`, `focused01-summary.json`, and
`focused01-tests.json`. No pass or behavioral execution is claimed. The six
selectors were absent from the strict Integration target. One narrow repair
registers the two existing test files, their existing UsagePattern mock and just
those six selectors in project.yml; regenerate rather than edit the project.
Focused02 is the single corrected rerun: exit0,6 methods/6 executions passed,
zero failures/skips,2026-10-11 07:59:54.398–08:00:18.802UTC, owned iPhone17/
iOS26.0.1/23A8464. Complete log and summary/test tree read and retained as
`focused02-passed.log`, `focused02-summary.json`, `focused02-tests.json`.
An existing unused Lesson ViewModel test emits a non-Sendable clock-conversion
warning at line3409; no assertion/product change or suppressed warning.
No new tests, altered assertions,
production dependencies, CI or broad harness work. Rendered header remains a
manual gate even if these neighboring checks pass.

Problem: Cancel has no successful-Batch focus intent, so the old callback returned
before requesting the header. Solution: request the header independently for an
existing study subject, then resolve the unchanged Batch-only focus intent.
Rendered restoration and nearby workflow acceptance are recorded in
[manual-test-log.md](manual-test-log.md). Eighteen current native captures show
repeated settled Cancel headers in Light/Default, Dark/Default,
Light/Accessibility Medium and Dark/Accessibility Medium. Same-subject Barb and
different-subject Ground Batch pass the scoped regression at larger light text;
Ground Examples and same-namespace relaunch remain intact. Cancel does not start
the draft Big batch. Interleave Off persists by the existing preference policy;
picker selection resets to zero on reopening. No quiz or answer was submitted.

Fresh post-fix Helium First Lessons rendering is blocked: URL/title loaded but
the body remained gray after one Reload. No current website-body comparison pass
is claimed. Later-subject Cancel could not be exercised because Advanced was not
exposed on Big2/5. Gestural dismissal, spoken VoiceOver, orientation and visible
Ground notice at larger text remain unverified. The whole inventory IDs remain
partial. This packet is a native bounded acceptance, not full parity or live
mutation verification; source-only claims above retain their historical scope.

Current committed strict app: `ca84b71ddd409d976787356a3823e8ad297f5327`;
installed Debug dylib SHA-256
`2c08677d103a9501342220475b612736c9e84d68dc487e50e1636ee7eb54297a`.
`committed-build.log` is the complete empty quiet output of the exit0 build.
The original declined composite launch and stale Computer Use binding are
explicitly recorded as failed setup/input attempts, not product passes.
