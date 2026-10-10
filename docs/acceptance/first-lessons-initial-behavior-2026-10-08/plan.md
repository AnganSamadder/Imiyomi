# Fixture-local first-lessons TESTPREP

October 8, 2026. Base `5de0252f`, isolated branch
`feat/first-lessons-initial-behavior-20261008`. Root chose option 2 from the
[provenance plan](../first-lessons-provenance-2026-10-08/plan.md): an explicitly
fixture-local behavior candidate, not official content, initial queue/order
parity, an approved exclusion or requirement acceptance.

## Prepared contract

Public `HermeticFirstLessonsInitialAccountSeed.revision == 1` and
`make(studyDate: Date) throws -> HermeticFixtureAccountProjection` are a pure
initial-only API. There is no restored-account input, storage, transport, account
mutation or root caller. TESTPREP always throws the localized named
`HermeticFirstLessonsInitialAccountSeedError.initialSeedUnavailable`. The future
input error `invalidStudyDate` is declared but not implemented. Root must observe
RED before approving the builder; this worker does not run tests.

Two independent Swift Testing methods declare five intended parameter executions:

```text
WaniKaniTests/HermeticFirstLessonsInitialAccountSeedTests/test_make_finiteStudyDate_declaresOnlyTheLocalInitialLessonCohort
WaniKaniTests/HermeticFirstLessonsInitialAccountSeedTests/test_make_nonfiniteStudyDate_rejectsWithTheNamedInputError
```

The first uses fixed epochs 1736956800 and 1737043200, exactly one day apart.
For each, it requires 25 ordered subjects and matching assignments, level 1,
Radical types, unique IDs, disjoint subject/assignment ID sets, stage 0, visible,
unlocked exactly at the supplied date, unstarted, no passed/burned or Review date,
no Review history and nil full-sync time. Repeating construction must return the
same value. The second requires the exact input error for NaN and both infinities.
With the current stub, finite calls throw unavailable before cohort assertions,
and invalid calls throw the wrong error. Those are expected candidate failures,
not observed RED results or a compile claim.

The test independently lists every local subject ID 930001-930025 and assignment
ID 940001-940025 alongside all 25 literal names/slugs. They follow the fresh
October 8 public Level 1 display order retained at `3615e617`: Barb, Big,
Construction, Cross, Drop, Enter, Fins, Ground, Gun, Lid, Mountain, Mouth, Nine,
Person, Power, Prison, River, Seven, Slide, Stick, Sun, Toe, Tree, Two, Woman.
This is a declared deterministic **fixture display-order policy**, not official
lesson order. These numbers are local identities within this candidate graph,
not official API IDs or a globally reserved range. Optional lessonPosition stays
nil. Root owns the later queue-order projection and actual-factory contract.

Each sole primary/accepted meaning is the observed display name under an
explicit **synthetic answer policy**. This does not reproduce API primary,
accepted-answer, auxiliary-meaning or synonym semantics. No guessed glyph,
mnemonic/hint, image, audio, Examples/relation, reading or context content is
allowed. All corresponding fields are nil/empty. documentURL is nil so local
identity does not imply an official numeric resource or external handoff.
The tests check these omissions rather than inventing study material.

## Ownership and stop boundary

Owned files are only the new Core stub, its new focused test file, and this
short plan. No existing source or tests change. Preserve no-work `newUser`
repair `9393e03c`, seed revision 1, current two reader/admission tests, and all
old namespaces. Its test blob remains `167ed383b307520c93659405fd535909a008284f`.

Root owns the selector, admission/profile/revision, all shared readers and graph,
AppContainer/runtime, project registration and actual-root tests. No root caller
may treat the unavailable stub as usable account data or silently fall back to
`newUser`/production. This Core contract cannot establish routed counts, actual
picker/study/quiz behavior, restore safety or request denial by itself.

Next, root registers/compiles and runs the focused candidate under a granted
lane, retaining exact selector resolution and intended missing-seed failures.
Only after root accepts RED may this worker implement the small checked builder
with the unchanged expectations. Root then owns GREEN/neighbors and later
actual-root/manually rendered acceptance. No builder, job, Simulator, browser,
network, storage operation, production change or push is authorized in TESTPREP.

Primary `LESSON-001` and supporting `002/003/004/007/009/014/015/025/026/034/035`
remain limited to eventual checks. All official numeric/content/order facts and
manual/appearance/spoken VoiceOver gates in the provenance plan remain open.

## Checks and Technical Analysis

Existing public Core model/API source, protected test blob, complete staged
scope and whitespace were reviewed. No compiler, test runner or UI was used.
Runtime RED/GREEN, test counts and selector registration remain pending.

Problem: the fixture-local behavior decision needs an executable contract before
the initial seed is implemented. Roster display names alone cannot establish
official identities, ordering or study content.

Solution: expose an unavailable public stub and independent identity/date/content
contracts, then stop for root's observed RED. No first-lessons builder or parity
acceptance is delivered in this commit.

## Implementation after root RED

Root reported the corrected RED run at source `f7c08993`: run 44224 exited 65
and finished at 03:06:20.638 UTC, with 36.398 seconds of observer time. Six
methods produced nine executions. The two new seed methods failed in all five
executions: two finite inputs threw `initialSeedUnavailable`, and three
nonfinite inputs threw that error instead of `invalidStudyDate`. The new root
reader failed once with `unknownValue`; the unchanged two `newUser` methods and
one strict-root method passed their three executions. An earlier compile attempt
942 failed on a missing inner `try` in the root reader; root corrected that
call site without changing expectations. This worker did not execute either run.

With root's implementation approval, the builder now rejects nonfinite dates
before constructing declarations or snapshots. It declares the 25 literal local
identity/name/slug pairs above, maps them to visible stage-0 Radical assignments
unlocked at the supplied date, and returns a checked level-1 account projection.
The projection derives `inLessons` catalog state. Optional lessonPosition and
unknown content remain nil/empty through the existing snapshot defaults; there
is no Review history or full-sync date. Revision 1 and every test expectation
remain unchanged. The TESTPREP unavailable error case remains a public diagnostic
but is no longer thrown by the builder.

This implementation changes only the Core seed and this appended record. It has
no storage, restore, transport, production or root integration dependency. Local
IDs, display order and the synthetic accepted-name policy remain fixture choices,
not official API/content/initial-queue parity or requirement acceptance.

Static scope, complete diff, whitespace and unchanged test blobs are checked at
commit time. No compiler, test runner, UI, browser or network job is authorized
for this worker. Root owns shared admission/readers, GREEN/neighbors and manual
acceptance; all remain pending for this implementation.

Technical Analysis — Problem: the accepted RED established that the unavailable
stub cannot construct the declared initial account or reject invalid dates with
the required error. Solution: add the finite-date guard and pure literal seed
construction through the existing checked projection, without changing tests or
expanding the provenance claim.
