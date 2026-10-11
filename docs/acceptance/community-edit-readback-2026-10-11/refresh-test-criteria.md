# Community accepted-edit readback lifecycle test criteria — 2026-10-11

Tests-only preparation on base `18eee457`. Root owns the uncommitted Hub initializer/readback-refresh implementation, project registration and native execution. No source copy, stub implementation or generated project is included.

## Observable acceptance written before test implementation

1. Load topic1003/post1 from the exact synthetic original, then hold a second read **after** the real readback projector captures the pre-acceptance body. Accept one edit through the real editing view model/recorder, dismiss it, and invoke `refreshAcceptedEditingReadback(presentationPath:)`. A distinct accepted read must publish the accepted raw/cooked body; releasing the canceled old read afterward must not revert it. Neighbor post/topic/order stay intact and edit dispatch count stays one.
2. Hold the accepted reload, change the visible navigation leaf to topic1004 and load it, then release the former topic1003 response. Topic1004 and its exact navigation path remain current; accepted receipt persists and no extra edit is dispatched.
3. Fail the accepted reload with `DiscourseError.transport`. The existing reader must honestly report `.offline`, not an accepted-body success. The editing receipt and one atomic accepted ledger record remain unchanged; read failure causes no edit redispatch/reconciliation.

## Seams and deterministic ordering

New suite: `CommunityEditingReadbackRefreshTests`, Swift Testing, explicitly MainActor for UI-owned models. Each method has a one-minute test cancellation limit. A small actor repository applies the **real** `CommunityEditingFixtureReadback` before exposing held reads, then resumes explicit checked continuations. It deliberately permits a canceled read to finish late to exercise generation rejection. No sleeps, polling, native UI or live transports.

Each test uses the real `CommunityHubViewModel.editing`, `CommunityFixtureEditingRecorder`, in-memory editing draft/transaction stores, and exact readback admission for communityLoaded/topic1003/post1. Captured read snapshots and start observers control ordering, rather than model Boolean timing. Outstanding tasks/read/start continuations are released and awaited on success or thrown setup/assertion failure; canceled observer waits unwind through cancellation handling.

Source dependency: root's optional `editingReadbackAdmission:` initializer and public `refreshAcceptedEditingReadback(presentationPath:)` on the sibling Hub delta. Base18eee does not contain that API. A missing-symbol compile would be an integration/setup failure, **not** intended RED. No fake VM/stub or copied implementation is allowed.

## Verification and registration limits

No RED/GREEN/native/typecheck result is credited. Root must commit its source first, cherry-pick the tests-only commit, register this file in WaniKaniIntegrationTests and this suite in the strict whitelist, generate, and execute all three actual methods. Performed: "/usr/bin/swiftc -frontend -parse" on the new source (PASS), staged diff-check (PASS), and a narrow staged-file scan with no diagnostic print/sleep/live transport/credential matches. These checks do not prove macro expansion/module compatibility/behavior.

Planned exact selectors (Swift Testing parentheses retained):

- `WaniKaniIntegrationTests/CommunityEditingReadbackRefreshTests/test_refreshAcceptedEditingReadback_whenOldReadFinishesLate_preservesAcceptedBody()`
- `WaniKaniIntegrationTests/CommunityEditingReadbackRefreshTests/test_refreshAcceptedEditingReadback_whenNavigationLeafChanges_rejectsLateResponse()`
- `WaniKaniIntegrationTests/CommunityEditingReadbackRefreshTests/test_refreshAcceptedEditingReadback_whenReadTransportFails_preservesReceiptWithoutRedispatch()`

These model contracts do not establish rendered sheet-dismissal delivery, UIKit focus, an official cooked body, canonical-account parity or production mutation support. Root retains manual receipt → actual Done → reader → explicit re-edit-original gates.

## Technical Analysis

Problem: an accepted local edit receipt alone does not establish current reader content; late pre-acceptance reads, navigation changes and read transport failures can invalidate that inference.

Solution: three bounded public-seam lifecycle contracts, using real edit acceptance/readback and continuation-controlled local reads. Product repair/integration and native/manual evidence remain root-owned.
