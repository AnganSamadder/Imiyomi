# Persisted fixture study-profile admission

Date: 2026-10-06. Test source base: `5e7ca1062ab7880e6e43beb16a3cb8ea5c403162`.
Status: expected-red contract source; not compiled or executed. No product wiring,
project registration, Simulator, website, or network activity in this change.

Requirements in scope: LESSON-026, LESSON-029, REVIEW-021, REVIEW-023,
PROGRESS-012, PROGRESS-013. These tests address fixture clock interpretation;
they do not verify those requirements as a whole.

## Expected root-owned API

- Internal app value `UITestFixtureStudyProfile(accountKind: String, studyDate: Date)`.
- Its `calendar` uses fixed Gregorian UTC, independent of the host settings.
- `UITestFixtureAccountProjectionStore(runID:seed:studyProfile:)` accepts an
  optional profile defaulting to nil. Existing calls retain legacy behavior.
- `snapshot()` persists a fresh admitted profile or throws
  `UITestFixtureAccountProjectionStore.StoreError.studyProfileMismatch` before
  any write if the preserved account lacks or conflicts with the requested profile.
- No inspection getter or private-envelope decoding is added for these tests.

## Two focused contracts

`newProfileRefusesPreservedStateWithoutRewritingAnyBytes` has five cases:
an old projection envelope without a profile; an existing Lesson snapshot without
an envelope; pending Review answer-state data without an envelope; a persisted
different account kind; and a persisted different study date. Every case preserves
the complete set of stored keys and every Data value byte-for-byte, including an
unrelated fixture value. The exact typed admission error is required, not any error.

`freshProfileRestoresItsFixedStudyDayAndLegacyNilProfileStillLoads` checks the UTC
day boundary, fresh profile admission, same-profile reconstruction with unchanged
persisted bytes, and one old-envelope/default-nil compatibility case. Different
date/kind refusal in the first method proves reconstruction cannot ignore the
persisted descriptor. The seed uses two local subjects and assignments, with no
production factories, clients, credentials, singletons, or new test harness.

Root must also inspect its shared legacy-state refusal branch for
`LessonSession.seedDayAnchor`, `ReviewSession.pending`, and
`ReviewSession.activeQueue`. These are deliberately not expanded into a parser or
per-key test suite. The Lesson snapshot and pending Review answer-state cases cover
the two meaningful interrupted-session families.

## Integration and evidence gate

Root owns implementation, project registration and the exclusive test/UI lane.
Run the focused suite to establish its expected failure before adding profile
admission, then run the same suite after the implementation. Record actual output;
this source-only commit does not claim a red or green execution result. Any direct
Calendar/API naming adjustment must preserve the refusal and byte-preservation
contract. Do not weaken it to accept a fresh default over an old account.

The admission error must leave old namespaces available for inspection. Fresh
manual runs use a new namespace; they must not erase, reinterpret, or silently
migrate an old real-time Lesson anchor to a fixed study clock. Root must validate
the final committed app manually across interruption/relaunch and progress-day
boundaries before these requirement rows can advance.

## Technical Analysis

Problem: a new fixed fixture clock could reinterpret persisted Lesson/Review
state and change progress dates without an explicit account-profile boundary.

Proposed solution: persist the profile at first admission and refuse incompatible
or pre-profile state without writes. Keep legacy nil-profile calls unchanged.
