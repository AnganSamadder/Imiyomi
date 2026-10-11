# Community category lifecycle source QA

Verdict: scoped CLEAR for product delta `94b853b3` → `274e7971` plus additive fifth-test commit `217d852e`. No actionable source/spec defect found. This report is an ignored, reviewer-owned file; no product or shared files were changed.

## Reviewed scope

Read the complete 28-insertion/1-deletion delta in CommunityHubView.swift, the four public-seam CommunityTopicCategoryRestorationTests and their continuation-based repository, the new category acceptance README, the original read-only diagnosis, and the retained manual category-loss entries. Read complete native RED log, summary and test tree. Did not repeat COMMUNITY-040 parser or COMMUNITY-041 adapter review.

During this same review, root requested the newly imported 114-line fifth-test delta in `217d852e`; read that complete addition without repeating the unchanged product review.

## Correctness and specification

- CommunityHubViewModel remains MainActor-isolated. The category task check and waiter registration are actor-owned; no new lock, unsafe sendability or detached task is introduced.
- Destination admission remains guarded by the visible leaf. Topic admission still runs through synchronous `await loadTopic`, rather than a delayed `async let` topic child. The metadata child independently rechecks cancellation and current leaf before admitting a category read.
- Metadata callers join the publication boundary. Only the current generation's defer clears categoryTask and drains/resumes the waiter list. An older superseded request cannot wake waiters before the newer request publishes its success, failure or cancellation state.
- Explicit Categories Retry still calls the unchanged loadCategories/beginCategoryRequest path and supersedes the previous transport. Metadata-only callers do not cancel that transport.
- After an initial hub read is canceled, a still-visible, noncanceled waiter can start one replacement only if the catalog is still uninitialized and stable state is idle. The first admitted replacement sets loading before suspension, so other resumed waiters do not launch sibling replacements. There is no retry loop.
- A successful empty catalog sets categorySnapshotFetchedAt; later topic/filter loads do not mistake it for uninitialized metadata. Existing rate-limit admission remains authoritative. A joined failure is not immediately retried by that waiter.
- The delta does not call hub load(), reset the feed/path/filter, hardcode a category, alter the persisted schema, or add fixture-store/mutation/authentication writes. Existing category publication and selected-category reconciliation remain unchanged.
- The fifth public-contract method covers explicit Retry supersession/caller cancellation against both idle and retained-loaded baselines. Per-request held responses return the canceled newer response before the late older response; assertions check stable state/catalog visibility, exact request identities and actual transport cancellation flags. Its bounded start expectations and releaseAll fallback avoid a held-read hang if a future incorrect coalescing change prevents the second explicit request. No source-text assertion, sleep, scheduler yield or unsafe sendability shim is added.

## Executed evidence and limits

The retained StrictFixtureAudit RED exports show four XCTest methods executed and failed, zero passes/skips/expected failures, for absent metadata: nil category name, zero category reads, idle instead of empty/offline, and the concurrency test's explicit hydration preflight failure. UTC start 11:46:21.064; finish 11:47:34.927. This is behavior RED, not a compiler failure.

Passing-after and manual reconstruction were pending when reviewed; root reported its native GREEN job running, not an outcome. The fourth test has not yet proved its held-read assertions on the corrected code, and the fifth test is reviewed source rather than executed evidence. The new canceled-initial-hub replacement branch has no dedicated sixth test. Root still needs those proportionate integration checks and retained-namespace manual confirmation.

No builds, tests, UI/Simulator, network, fixture namespace operations, commits or pushes were performed by this reviewer. Project/generated settings read: Swift language mode 5.0; no explicit strict-concurrency/default-isolation/approachable-concurrency switches found. No migration-sensitive settings change is proposed.

## Technical Analysis

- Problem: restored topic loading omitted the catalog used to resolve its category label.
- Solution reviewed: visible-leaf metadata hydration with actor-owned publication waiting, preserving existing topic admission, category retry supersession and cooldown behavior.

Code-review and Swift Concurrency skills informed this review.
