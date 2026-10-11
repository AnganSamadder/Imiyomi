# Restored Community topic category metadata

Scoped requirements: COMMUNITY-006/033/037, not whole-route certification.
Latest result: product094f45b8 GREEN06 actual18/18, zero fail/skip, exit0;
12:29:19.602→12:30:40.683UTC. Same preserved namespace now manually restores
Japanese Language in saved Top Replies and All Posts, including Dark/Accessibility
Medium and Light/default reconstruction, filter changes, safe-link Back and
Done/reopen. Eleven new originals05–15 and exact steps/limits in
final-manual-comparison.md. Bounded category fix passes; whole IDs remain partial.
Earlier candidate failures below are retained, not relabeled as passing.

Current candidate: ordinary hub startup joins an existing category publication
rather than replacing the visible leaf's read. Seventh regression90136725 executed
and failed on the preceding product: categories empty, state idle, two reads rather
than one. RED05 exit65, one failed method, zero passes/skips,
12:22:16.341→12:23:17.748UTC. Complete output/summary/tree are under
automated/metadata-first-red05-*. GREEN and actual preserved-route validation are
pending; earlier manual failures remain below and are not converted into passes.

Current result: candidate9c88469e GREEN17/17 passes, but the actual preserved
Top Replies relaunch still lacks category. Native Back shows the covered hub's
Community Content Unavailable state. Second-fix-manual-failure.md and originals03–04
retain this failure. The category fix is not accepted; ordering diagnosis pending.

Previous checkpoint: cancelled-visible-leaf test b953177e fails on product274e.
RED03 executed one method, zero passes/skips, exit65, 12:02:28.499→12:03:19.782UTC.
The path/posts remain intact; category is empty/idle rather than hydrated/loaded.
Exact complete log/summary/tree are preserved under automated/cancelled-leaf-red03-*.
The next product candidate uses a feature-local metadata Task with a visible-leaf
guard, independent of transient loader cancellation; synchronous topic admission
and existing Retry/publication behavior are unchanged. GREEN/manual gates pending.
This executable cancellation failure supports the diagnosis; it is not a trace
proving why SwiftUI cancels the actual restored route.

Previous result: source217d852e/274e7971 GREEN16 methods pass, zero fail/skip,
11:51:30.978→11:52:52.692UTC, exit0. Full log/summary/tree under automated/.
ONE source-review.md scoped clear. Manual first-fix-manual-failure.md still fails
restored category in both all-post and Top Replies routes; fix is not accepted.
The earlier pending statements below retain their original checkpoint meaning.

Failure observed manually on source d7a6cb3a, namespace
`community040-20261011-static-manual-01`, iPhone17/iOS26.0.1/23A8464:
Japanese Language appeared before process48118→51819 reconstruction, but disappeared
from restored topic1003. Two posts, topic ID and concealed spoilers survived.
Unchanged originals00 and17 and exact steps are in the sibling spoiler packet.

## Acceptance criteria written before passing-after verification

1. Restore the saved topic/filter and resolve its category without loading/resetting
   the feed or replacing posts, navigation or permissions.
2. Catalog failure cannot prevent the discussion from loading. Existing Categories
   Retry remains available; rate-limit/cancellation state stays truthful.
3. A successful empty catalog is initialized metadata, not a reason to refetch on
   every filter/navigation task. No invented category name or persisted schema change.
4. Metadata-only callers join a held catalog publication; hidden ancestors perform
   no reads and late topic responses cannot overwrite the leaf. Explicit user Retry
   still supersedes older requests; its cancellation behavior must not change.
5. Manually reconstruct the retained static namespace, inspect category/two posts/
   concealment, then exercise Top Replies/All, safe link/Back, Done/reopen and layout
   in Light/default, Dark/default and Accessibility Medium. No reset/reseed or writes.

## Official read-only comparison

Helium incognito official public topic76043 on 2026-10-11 approximately11:46–11:48 UTC,
same full URL in the sibling website-observation.md. Before reload the sticky topic
header displayed Japanese Language and Book Clubs below the title. Actual Cmd+R
initiated a read-only reload; the first observation was still loading, not a completed
reload pass. Subsequent rendered observation showed the loaded top header with both
category links retained and title/author/post/timeline intact. No category link,
login, reaction, reply or poll choice was activated. Public desktop Light only.
No durable Helium screenshot-export API; dated structure/actions are retained instead.
Native flat fixture category is an information-preserving adaptation within this
healthy single-category boundary, not proof of full hierarchical catalog parity.

## Focused failing-before result

Committed tests94b853b3, unchanged product loader. StrictFixtureAudit native run
`community-category-red-20261011-1150`, red-01: exit65, four XCTest methods executed
and failed, zero passes/skips. Full result tree confirms intended missing catalog:
nil Japanese Language, zero category reads, idle rather than empty/offline, and
the concurrency test's explicit hydration preflight failure. No held-read hang.
Start11:46:21.064→finish11:47:34.927 UTC. Exact logs/summary/test tree preserved.
This is a failing behavior run, not a compiler/infrastructure failure.

Product fix274e7971 uses existing MainActor metadata lifecycle. One structured child
hydrates categories alongside the unchanged synchronous topic admission path.
Metadata waiters finish at latest-generation publication, not transport completion.
An already-successful empty catalog is retained; a joined cancelled initial hub load
can be replaced once by the still-visible leaf. No automatic failure retry loop,
feed reset, category hardcoding, authentication/storage/mutation/schema change.
Passing-after, source QA and manual reconstruction remain pending at this checkpoint.

## Technical Analysis

- Problem: restored-detail loading omitted the in-memory catalog required to render
  its category name.
- Solution: bounded visible-topic metadata hydration, shared publication waiting,
  and unchanged explicit category request supersession/recovery.
