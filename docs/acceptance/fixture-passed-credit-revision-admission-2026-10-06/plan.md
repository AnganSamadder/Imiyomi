# Passed-credit seed revision admission

October 6, 2026. Exact source base `6f52a52a0e656f17a3317b6cfc3e234cae62c080`,
new isolated branch `test/passed-credit-revision-admission`. Earlier branches,
including initial-credit contract `6983dc97`, and all worktrees are preserved.

## Contract

One parameterized method covers ordinary `.activeMidLevel` and `.emptyQueues`.
Each execution constructs the actual current root in a fresh UUID namespace with
deny-all flags and a production-construction trap, then loads its real store.
Explicit test-only wire setup assigns the known legacy seed revision: absent for
active, 1 for empty. No date, account, receipt, profile or review-state value is
invented or changed. Root owns the future required revision and admission design.

The setup parses/reencodes JSON only to alter `seedRevision`. It requires equality
of every other decoded envelope value. JSON serialization can reorder nested raw
JSON bytes, so no byte-preservation claim spans that setup. The test then captures
the complete synthetic persistent domain and opaque legacy envelope bytes. A
second actual throwing `makeValidatedContainer` must refuse admission before any
constructor writes, preserve the entire key set and `NSDictionary` values, and
retain those exact captured envelope bytes. It checks both fixture isolation
recorders for outbound attempts and Lesson/Review mutations. Cleanup uses root
disposal only for the execution's own UUID namespace.

The test records any thrown reason when executed and references no future error
enum, admission helper or revision constant. An admitted container records failure.
This is one revision-compatibility seam, not corrupt JSON or parser coverage.

## Current source and intended red

`UITestFixtureAccountProjectionStore` currently defaults `requiredSeedRevision` to
nil for active composition. Empty admission requires helper revision 1 and accepts
a matching profile/envelope before the remaining metadata writers. Consequently
both known legacy declarations still admit at this source base. Refusal is the
intended RED, but this new method has not been compiled or executed.

Changing initial passed-credit values must not silently change stored accounts.
The proposed empty seed becomes revision 2 and requires a fresh namespace; old
revision 1 must fail before writes. Ordinary active also needs explicit revision
admission or an honestly unresolved restoration boundary. This test does not
authorize a migration or repaired dates in decoded state. Matching future-revision
restore behavior remains root's separate integration responsibility.

## Verification and integration

Only source inspection, editing, static diff review and local commit occurred.
No test/build, Xcode, Simulator, browser, network or live account action ran. No
shared source, existing test, project or inventory changes, and no push.

Root must register the new `FixturePassedCreditRevisionAdmissionTests.swift` in
the explicit integration source list and strict selected suite, then schedule its
two executions in the owned lane. This worker claims neither a runtime failure
nor a passing preservation result. No manual or parity verdict follows from this
test. Preserve root's complete future output, including actual rejection reasons.

## Technical Analysis

Problem: a changed fresh seed could be combined with old account semantics if
revision admission remains permissive. Solution in this slice: a real-constructor
contract requires rejection and exact post-setup persistent preservation for the
two known legacy declarations. Root owns implementation and execution.
