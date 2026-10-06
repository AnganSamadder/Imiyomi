# Empty current queues: initial account seed

October 6, 2026. Source base `3aebe3d9`. This slice adds a pure value transform and
two authored tests only. Neither has been compiled or executed. Root owns
AppContainer, admission, persistence, project registration and job scheduling.

## Evidence and intended behavior

Root's [actual-root baseline](../ground-empty-root-regressions-2026-10-06/README.md)
records four failing comparisons across load, refresh and reconstruction. The
assignment forecast reports 12 due Reviews while Summary and Reviews report zero.
That is executed automated evidence; it is not website or manual Simulator proof.

The supplied initial canonical active seed becomes a returning account with no
currently due work. Preserve its explicit current level, catalog content, full
sync date, 26 started assignments and 32 linked history events. Move only visible,
non-Burned, stage-1...8 started assignments already due at the supplied study time
to that time plus two hours. Preserve all already-future dates, identity, stages
and other assignment fields. Remove unstarted assignments and explicitly lock
all catalog subjects without a retained assignment. No fake Lesson completion,
history clearing or count-label override is involved.

## API and safety boundary

`HermeticEmptyQueueAccountSeed.InitialActiveSeed` accepts declared initial raw
values through `init(declaredInitialCurrentLevel:subjects:assignments:reviews:
lastFullSyncDate:) throws`. It validates identities with the existing account
projection. `make(fromInitial:studyDate:) throws` returns a newly validated
`HermeticFixtureAccountProjection`; `revision` is 1.

The input wrapper is not Codable and has no initializer taking a restored account.
This makes initial-only intent explicit, but cannot prove caller provenance.
Root must construct it from fresh seed values before admission. Never apply it
to persisted or published accounts, or use it to repair stored queues. The output
does not preserve publication receipts because those do not belong to an initial
seed. Invalid retained-history identity throws instead of silently dropping events.

The transform has no store, authentication, network, clock lookup or root factory.
Its two-hour date is synthetic, not a WaniKani scheduling claim. Fixed studyDate
and UTC study-calendar admission remain root responsibilities. Root must persist
the distinct seed revision/profile, restore matching accounts unchanged, and
protect old or ambiguous namespaces rather than silently reinterpreting them.
Legacy diagnostic selectors and embedded Extra Study practice queues stay outside
this transform.

## Focused contracts and integration prerequisites

1. `test_make_initialActiveAccount_preservesIdentitiesHistoryAndFutureWork`
   uses a synthetic catalog with canonical-shaped identity/count cohorts. It
   requires all 32 history events and freshness unchanged, all 26 started
   assignment identities/stages preserved, exact future dates, locked unassigned
   subjects, zero Lessons/due Reviews, and 26 incoming future Reviews.
2. `test_make_mixedAvailability_changesOnlyEligibleDueDates` checks an overdue
   Review moves while hidden, Burned, unknown-next-date and already-future
   assignments stay identical. It also checks omitted lesson and browser-only
   catalog examples become locked. These are data contracts, not official content.

Tests were authored before implementation but not run under the root-owned job
restriction. Do not report a red/green cycle or compilation success for this helper.
Core and ordinary unit-test targets use recursive source registration. Root must
register the new test in any explicitly selected integration/strict fixture target,
regenerate the project, and schedule focused execution after the Ground manual gate.
Root must also derive Summary, queues, forecasts, Progress, detail/catalog and
Extra Study from the admitted result. A helper pass alone cannot close the
actual-root regression or grant parity credit. No push or live account access.

## Technical Analysis

Problem: the empty-queue diagnostic currently clears selected readers while
retaining due active assignments. Solution in this slice: a declared initial-only
transform supplies a coherent returning-account value for later root admission.
No reader or persistence behavior changes until root wires and verifies it.
