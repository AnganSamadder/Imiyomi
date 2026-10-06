# Initial passed credit across account and Progress readers

October 6, 2026. Exact base `11e3283ee1f920fe9f1470c547b5ed330d6ea2f7`,
new isolated branch `test/fixture-initial-passed-credit`. Prior branches/worktrees
are preserved. This slice adds one parameterized contract and this plan only.

## Evidence and intended red

At this base, `AppContainer.swift:8952` builds current/future assignments with
stages 5 through 8 but nil `passedAt`. Canonical active and empty-account seed
construction retain those markers. `ProgressSnapshot.swift:286` calculates level
completed counts from nonnil `passedAt`, while `learningState(for:)` at line 401
also considers stage 5 or higher passed. A freshly initialized account can
therefore show passed items while its level summary reports no passed credit.

The independent public Helium W2 observation in
[the empty-account manual plan](../empty-returning-account-manual-2026-10-06/plan.md)
records official Level Progress guidance that passed/Guru credit survives a later
drop to Apprentice. That is the observer's rendered-site evidence, not new Computer
Use by this worker. No live regression or owner account change was performed.

`FixtureInitialPassedCreditTests`
`.test_initialAccount_guruCredit_agreesWithProgressTotalsAndPassedItems` has two
executions, ordinary `.activeMidLevel` and `.emptyQueues`, each in its own fresh
synthetic namespace. It constructs the actual root with production-construction
trap and deny-all flags, reads its admitted projection, and requires the nonempty
Guru-or-higher cohort to carry `passedAt`. This is the intended RED assertion;
the missing assignment IDs will appear in failure output.

The actual Progress ViewModel then loads. Its subject/assignment data must match
the account; passed item membership must equal assignment permanent passed credit;
each represented level's Radical/Kanji/Vocabulary completed count must match those
passed items. Expected membership uses `passedAt`, not only the current SRS stage.
The test does not require Apprentice assignments to have nil markers. It neither
creates a regression nor proves the separate regressed-item lifecycle. Read-only
loading must preserve the account with no Lesson/Review mutation or outbound record.

## Repair and restoration boundary

Root owns repair. Any passed markers added here belong only to freshly constructed
initial values. Never synthesize or change a restored account's dates to satisfy
this test. The empty persona currently admits a separately stored seed revision 1;
changing its initial meaning requires a new revision and fresh namespace. An
incompatible stored revision must reject without writes, not silently migrate.

The active store currently defaults `requiredSeedRevision` to nil. Its restoration
path therefore has no equivalent required seed-revision gate. That is an explicit
admission limitation for root to resolve or delimit; this slice does not introduce
a broad migration, change active restoration semantics, or rewrite saved accounts.
Neither case asserts a particular synthetic date, duration, or lifecycle ordering.

## Verification and integration

The method is source-only, uncompiled and unexecuted. No RED or green execution is
claimed. Root must register the new source in the explicit integration target and
strict selected suite, then run the focused baseline and repair verification after
the manual lane releases. No shared source, existing test, project or inventory
file changes. No Xcode/build, test, Simulator, browser, network or push actions.

Supporting inventory scope is level progress and item states, not complete parity.
The manual W2 comparison and the fixture's current SRS totals remain separate from
permanent passed credit. Existing stored namespaces and device state are preserved.

## Technical Analysis

Problem: initial assignment passed markers disagree with the item-state fallback,
so level totals and passed tiles diverge. Solution in this slice: one real-root
contract exposes that disagreement for both ordinary seed consumers. Root owns
the fresh-seed and compatibility repair and all execution evidence.
