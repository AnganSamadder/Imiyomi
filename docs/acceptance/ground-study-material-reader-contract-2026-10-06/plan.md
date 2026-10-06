# Ground study-material reader contracts

October 6, 2026. Source-only preparation; **uncompiled and unexecuted**. No website
or Simulator work, production source changes, or parity-verdict promotions.

## Scope and source

- Base: `8eaeb04f`, isolated branch `test/fixture-study-material-reader-coherence`.
- Design input read in full: commit `5c0c3c09`,
  `docs/acceptance/subject-fixture-reader-consistency-2026-10-06/plan.md`.
- Inventory: SUBJECT-013/032/033; supporting LESSON-040/042.
- Added only `FixtureStudyMaterialReaderTests.swift` and this plan. Root owns
  source repair, test registration, execution, integration, and manual evidence.
- Queued behind the current Progress verification gate, not new root product work.

## Two executable contracts

1. `test_groundStudyMaterial_ordinaryAccount_readersShareDefault` constructs an
   ordinary authenticated active account through `RootAppRuntime.make`, then
   loads actual Lessons and subject-100 detail factories. Both must expose
   Ground's note, nil reading note, and ordered synonym `Floor`. Only local lesson
   session saves are allowed; no account mutation or external request may occur.
   The current full-detail reader returns nil:
   this is an expected-red contract from source inspection, not a recorded test
   failure. The nonnil requirement intentionally fails rather than treating
   absent full-detail material as an allowed empty state.
2. `test_groundStudyMaterial_acceptedEmpty_remainsEmptyAcrossReadersAndRelaunch`
   saves nil notes and an empty synonym list through full detail's actual
   journaled mutation method. It requires a succeeded attempt and the same
   accepted payload in the existing shared repository seam. Fresh Lesson/detail
   readers must equal that accepted snapshot, including its timestamp. Releasing
   fixture admission and reconstructing the root with the same isolated run ID
   must preserve that accepted result and keep both readers empty. Exactly one
   local study-material mutation is recorded before reconstruction, none on
   reconstructed reads, no external requests, and no account projection change.
   Local lesson-session saves remain allowed when the Lesson reader loads.

The second method deliberately does not depend on the first default-material
assertion: it protects the existing accepted-empty precedence while the default
reader defect is repaired. Neither method completes a lesson or submits a review.
Lesson loading can persist its local session, which is retained for reconstruction.

## Existing interfaces and root integration

The tests use `makeLessonsViewModel()`, `makeSubjectDetailViewModel(subjectID:)`,
their async `load()` methods, public-to-module published state, and
`saveStudyMaterial(meaningNote:readingNote:meaningSynonyms:)`. Accepted storage is
observed through the existing `makeFixtureSubjectStudyMaterialRepository()` /
`acceptedResult(subjectID:)` seam; no test getter or direct defaults write is added.
`RootAppRuntime.prepareFixtureProcessRelaunch(runID:)` preserves fixture data while
allowing same-process root reconstruction; it is not proof of an OS process kill.

Every method uses a unique run ID, deny-all transport, authenticated fixture
admission without dedicated probe selectors, a production-construction trap, and
fixture cleanup. Snapshot assertions cover subject identity as well as material.
The first contract compares visible material fields, not an arbitrary seed time.

Root should register this one file in its owned project definition, run these two
methods before repair, retain the actual failing output, repair the shared initial
seed source without weakening accepted-empty precedence, then rerun both and
relevant study-material neighbors. No executed red/green result is claimed here.

## Manual follow-through still required

In a fresh hermetic namespace, compare Today → Lessons → Ground with Settings →
Search Ground → subject 100 → Notes. Exercise Back/reopen, a local fixture-only
clear, and app relaunch. Preserve manual screenshots and steps for Light/Default,
Dark/Default, Accessibility Medium, and representative accessibility navigation.
Compare official rendered semantics through read-only Helium as safely available;
these synthetic personal notes are fixture content, not official website data.
Do not mutate the live account. School defaults 101/102 and Part's `None` reading
classification remain outside this bounded contract.

## Technical Analysis

Problem: Lessons supplies Ground's initial material in a wrapper, while full
detail's shared repository seeds only Room 301. Both already share accepted
overrides, so centralizing defaults risks resurrecting intentionally cleared data.

Solution: two actual-root contracts distinguish missing initial material from an
accepted empty override and require the latter to survive root reconstruction.
Only source/API inspection and static diff checks were performed; runtime and
manual verification remain with the integrator after the current gate.
