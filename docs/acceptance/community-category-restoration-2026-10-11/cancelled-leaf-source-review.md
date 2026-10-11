# Category metadata cancellation ownership — source QA

Scoped source verdict: CLEAR for `217d852e` → `9c88469e`. No actionable defect found in this material delta. This is not native acceptance of the second fix. The previous source review and failed first-fix manual record remain intact.

## Scope

Read the complete new product hunk and 33-line canceled-visible-destination regression, the first-fix manual failure note, and complete canceled-leaf-red03 log/summary/test-tree exports. Did not repeat unchanged category loader, parser, adapter or historical image QA. Rechecked generated/project Swift settings: Swift 5.0; no explicit strict-concurrency/default-isolation/approachable-concurrency switches found. Root's strict invocation remains the native gate.

## Correctness and specification

- The metadata wrapper is now an unstructured feature-local Task. It does not inherit cancellation from the transient destination loader; awaiting its value does not cancel it when that caller is canceled. This directly addresses the new tested contract: category publication may finish while the same leaf remains visible.
- The wrapper inherits MainActor isolation, and its synchronous prefix reads actor-owned navigationPath. Keeping MainActor entry is therefore appropriate. Its inside guard and the existing helper admission guard deny a leaf that became hidden before metadata admission. The topic call remains synchronous `await loadTopic`; no delayed topic child is introduced.
- The wrapper strongly retains the model while the finite metadata operation runs, but is not stored by the model and introduces no new model-to-wrapper retain cycle. It has no loop, timer or infinite sequence. Awaited shared transports still depend on their existing completion/cancellation behavior; this review does not claim runtime deallocation or timeout verification.
- Already-admitted category metadata is feature-wide. A later route change does not make its successful catalog publication a cross-topic projection overwrite. Joined waiters still recheck current leaf before starting a replacement. Existing latest-generation publication, metadata coalescing, successful-empty-catalog handling and rate-limit admission remain unchanged.
- Explicit Categories Retry continues to own transport supersession and cancellation through the existing loader. This delta does not remove its cancellation handler or change retry admission/state restoration. Caller cancellation is decoupled only for the visible-destination metadata wrapper.
- No fixture escape, feed/path/filter reset, persistence schema, credential, mutation, source overlay or transport capability is added.

## Evidence and limits

First-fix manual failure is explicitly retained: matching `217d852e`/product `274e7971` library `5b173cf...`, preserved static namespace, category missing on initial restored topic and on the second reconstruction; actual Show Top Replies hydrated it. The proposed cancellation explanation remains an inference, not a runtime trace.

The new native RED result executed one regression and failed for two intended category assertions: catalog stayed empty and categoryState stayed idle, while retained path/topic/posts assertions passed. UTC start 12:02:28.499; finish 12:03:19.782. No pass, skip or expected failure was reported. This is a behavior failure, not a compiler/infrastructure failure.

The regression primes discussion through the public topic loader without metadata, holds the real category read in an actor mock, cancels the destination caller while retaining the leaf, releases the held response, and checks category publication plus unchanged discussion/path and zero feed reads. It meaningfully distinguishes structured caller-owned cancellation from the new feature-owned metadata behavior; it does not reproduce the complete SwiftUI startup schedule.

Root reported GREEN04 running with 17 intended methods; no outcome was inspected or claimed here. Root must still manually reconstruct the same preserved namespace and confirm category retention before accepting the second fix. No app/UI jobs, native compilation, tests, network, fixture operations, commits or pushes were performed by this reviewer. Only this ignored report was created.

## Technical Analysis

- Problem: cancellation of the transient destination loader could cancel its structured metadata child while the restored leaf remained visible.
- Solution reviewed: independently owned metadata Task with a fresh visible-leaf guard, retaining synchronous topic admission and existing category request ownership.

Code-review and Swift Concurrency skills informed this review.
