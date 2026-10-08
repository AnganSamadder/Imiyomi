# Critical study refusal TESTPREP

Status: prepared, unexecuted. Base `b8615956c363dda2985d7ee7bec1447cad4ea0b6` retains root's earlier read-contract RED. That result is not a failing baseline for this new refusal test. Root owns the planned `StoreError.criticalStudyUnavailable` implementation, project registration and execution. This branch changes neither source nor the existing read/admission tests.

## Acceptance criteria written before the test

One ordinary guarded `.criticalItems` root must expose its read-only study limitation through actual Lessons and Reviews view-model loads. Both must enter `.failed` with the localized unsupported-study reason, not an actionable study or success state. Lesson `queueFailure.message` must preserve that reason and `retryIsUnavailable` must be true. Its `allowsRetry` must return false.

Direct Review start/submission, Lesson completion, and store `publishConfirmedLesson` / `finalizeConfirmedReview` must throw the specific `StoreError.criticalStudyUnavailable` before accepting or publishing synthetic work. The test supplies typed assignment/review models deliberately. It does not run a Review journey, infer official scheduling or lifetime streak transitions, or fabricate an accepted receipt.

Use a fresh UUID namespace, the ordinary selector's three fixture guards, deny-all network policy and a production-construction trap. Seed valid opaque Review recovery bytes through the existing `saveReviewSession(.empty())` API before taking any preservation baseline. Compare the account and raw envelope across view-model loads. Take the complete domain baseline after view-model settings/setup, then require every direct refusal to preserve that domain, the raw envelope, account and recovery bytes. Compare the restored state after same-namespace root reconstruction. No study mutation record or external request may appear.

## Prepared check and limits

New file `apps/ios/WaniKaniTests/FixtureIsolation/FixtureCriticalStudyRefusalTests.swift` contains only:

`FixtureCriticalStudyRefusalTests/criticalStudyRefusesBeforeAcceptanceAndPublication`

The test uses the root-defined read-only critical seed with only Room 301 / assignment 2301 at stage 2, no due work or lesson queue, and other subjects locked. It does not repeat the seed's reader-coherence assertions. Raw persisted data is read as opaque bytes, never decoded into or written through a private envelope. Cleanup disposes only this test's random namespace. Review effects drain before root reconstruction.

The error case does not exist in this committed base. The test therefore awaits root's source repair before compilation; no compile failure is behavioral RED. Root's independent review found that Lesson `QueueFailurePresentation` currently replaces the unsupported-study reason with a generic retryable failure. The new message/retry assertions retain that expected behavioral failure until root runs the contract and repairs presentation. No failure is claimed here. Root must register the test and retain the first actual execution separately. Static diff/ownership review is the only worker verification.

No build, test run, Simulator, Helium, browser, network, clock change, product API or project edit occurred here. View-model state checks do not prove rendered copy, accessibility or manual input behavior. Initial-statistics acceptance and full study-capable critical parity remain partial. Confirmed-result/statistics publication, receipt/replay, injected failure and lifecycle recovery need their own declared contracts before study can be enabled.

## Technical Analysis

- **Problem:** Initial critical statistics cannot honestly certify mutable Lessons/Reviews without a confirmed statistics-result contract. UI-only refusal would leave direct repository/store acceptance paths exposed.
- **Prepared response:** One actual-root test checks the visible limitation and specific pre-write refusal at existing repository/store boundaries while preserving the account and recovery data. Root owns implementation and runtime evidence.
