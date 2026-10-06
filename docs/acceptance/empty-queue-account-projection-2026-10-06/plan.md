# Returning empty-account readers and restoration

October 6, 2026. Test source base is `56c9f332`, descended from canonical
`5402dddd`. Read root's complete integration design from `4f482156`,
`docs/acceptance/empty-queue-integration-admission-2026-10-06/plan.md`.
This slice adds one actual-root journey, not root implementation or admission.

## Contract and expected baseline

`FixtureEmptyQueueAccountProjectionTests`
`.test_emptyAccount_rootReaders_preserveReturningAccountAcrossRefreshAndRestoration`
uses one fresh synthetic ordinary `.emptyQueues` namespace, then reconstructs the
same root after `prepareFixtureProcessRelaunch`. It supplies deny-all environment
flags and a production-construction trap. It requires a nonnil shared projection
before any downstream assertion. Current source supplies nil, so that requirement
is the intended baseline failure. The test has not been compiled or executed;
none of the later checks is claimed as reached.

After admission exists, the contract checks the declared level-4 returning seed
has 26 started assignments, no Lesson assignments, 32 identity-linked Reviews and
fixed full-sync freshness. It checks subject/type coverage and locked unassigned
catalog content. Whole-account equality across reconstruction retains the value's
receipt state; this read-only journey does not create or prove nonempty receipts.
The study profile must also restore unchanged. Existing projection bytes are
compared opaquely across plain reads and reconstruction, without decoding a private
envelope or referencing a future revision field. Other local metadata is not part
of that byte assertion.

Today and Progress load and refresh through real root ViewModels. The expected
next Review is the minimum eligible assignment date, not an assumed two-hour
offset. Hourly and five-day incoming counts use the admitted dates. Progress
compares identity, categories, level radical counts, activity-day counts, Days
Studied, all-time completed Reviews and freshness against the admitted assignments
and history. These are direct data comparisons, not another copy of the canonical
seed generator or hardcoded activity labels. The actual Lesson ViewModel loads its
empty state. All reads must leave the account/projection bytes unchanged, with no
Lesson/Review mutation record or outbound attempt.

The existing `FixtureEmptyQueuesAgreementTests` separately covers the actual
Review repository and routed Review empty state. This journey does not repeat
those actions or add another parameter matrix. Root's pure seed and preserved-
namespace admission contracts remain distinct checks.

## Inventory scope and integration

Direct supporting IDs are TODAY-005 and TODAY-007 for current/future availability,
TODAY-008 for the assignment-backed five-day forecast, PROGRESS-001/003/005/007/012/
016/017 for the specific returning-account reader assertions above, and LESSON-024
for the actual empty Lesson state. Inventory confirms LESSON-019 is incorrect
answer feedback, so it is not claimed here. REVIEW-019 retains coverage in the
separate existing empty-queue contract. No whole-row or manual parity verdict is
changed by these automated contracts.

Root must register this file in the explicit integration target and strict selected
suite, regenerate, then schedule execution after the Ground manual gate. No Xcode,
Swift build, tests, Simulator, browser, network or push ran in this worker. Static
source/diff review is the only verification performed. Root owns shared source,
admission, project changes and complete runtime evidence.

## Technical Analysis

Problem: zero ready counts alone can hide discarded history or independent reader
seeds. Solution in this slice: one actual-root fresh/restored journey requires a
nonempty returning-account projection and reader agreement without mutations.
Compilation, red/green execution and manual comparison remain pending.
