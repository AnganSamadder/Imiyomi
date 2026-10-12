# Subject adjacent-subject loading acceptance

Written before implementation on 2026-10-12. Base: `f748ea0fbae8926e917f9685e0b85162956acdc8`. Scope: the loading substate of **SUBJECT-043 / SUBJECT-031**, not whole-item completion.

## Source and safety boundary

The read-only Helium Room/Sale observation is recorded in [the preceding comparison](../subject-adjacent-manual-2026-10-12/website-comparison.md): official Room is <https://www.wanikani.com/vocabulary/%E9%83%A8%E5%B1%8B>, with previous/next navigation and independent Meaning, Reading, Context and Kanji Composition sections. That packet records its actual observation times and account state; this packet does not claim a new observation.

No independently observable official adjacent-loading/error transient was available. Do not induce live failures or change an account to manufacture one. A local labeled progress card is a deliberate native adaptation that explains an outstanding read without replacing primary content. Official transient fidelity remains blocked-verification; root must repeat the safe rendered-site comparison after integration.

Only the Subject detail ViewModel, its view, a dedicated Swift Testing file and this packet belong to this slice. Root owns fixture-root adoption, project registration, builds, Simulator and evidence integration. No production dependency, network call, account write, persistent storage schema or ordinary catalog behavior changes are authorized here.

## Bounded acceptance criteria

1. While the adjacent catalog read is held, primary Room remains loaded; independent content continues to load. An accessible, wrapping “Loading adjacent subjects...” progress card occupies the existing adjacent-navigation position. No fabricated Previous/Next, error or Retry is shown while pending.
2. Releasing a fixture failure removes the progress state and exposes the existing adjacent-only error/Retry card. Room and already-loaded independent sections remain unchanged.
3. Retry immediately removes the error and shows progress again until its read finishes. Success replaces progress with real adjacent navigation. Repeated retry calls while the same read is outstanding must not create competing reads.
4. Cancellation clears only the current loading state without manufacturing a service error or adjacent navigation. If a full retry resets the detail while an older adjacent response is outstanding, that older completion must not clear the newer loading state or publish old adjacency.
5. Root manually exercises held → failure → Retry held → success, Next/Back, interruption/relaunch and unchanged ordinary catalog/Today counts using the guarded root selector `read.subjectDetailAdjacent.initial.heldUntilReleased.fail-once-server-503.noPriorData`, a new isolated namespace and the release control. Same-namespace reconstruction must hold again, then recover without rearming the consumed failure.

## Native/visual checks still required

- Light/Default, Dark/Default, Light/Accessibility Medium and Dark/Accessibility Medium: card position, wrapping, no clipping, primary content and section navigation remain usable, error/Retry replaced correctly.
- Representative manual VoiceOver: progress announces its meaning, traversal reaches the primary content, no inactive Retry/Next is announced while held.
- Manual steps, app SHA, device/OS, fixture namespace, timestamps and screenshots must be preserved by root. Screenshot identifiers: `subject-detail-adjacent-loading`, `subject-detail-adjacent-retry`, `subject-detail-next`; root release: `fixture-release-held-loads`.
- Official public Room comparison must distinguish synthetic fixture Room Level 1/Kitchen from official Room Level 9/Sale. Do not equate their data ordering.

## Verification status

Implementation pending at acceptance authoring. Focused tests will cover injected-catalog state transitions, duplicate retry admission, cancellation and old-response ownership. No root or production dependencies are needed by those tests.

The new published loading API is absent at baseline; compilation against that new API would not be behavioral RED. Native test execution is reserved for root. Swift frontend parsing, if performed, proves syntax only, not type checking, rendering or behavior.

Manual Simulator, new website comparison, four appearance/text combinations and VoiceOver: **unverified**. Whole SUBJECT-043 and SUBJECT-031: **partial**. No exclusion or final inventory promotion is authorized by this packet.

## Source handoff

The bounded implementation adds `isAdjacentContentLoading` and a same-request ownership check. A current request clears its progress state on completion/cancellation; a replaced request cannot publish adjacency or clear the newer request's progress. Duplicate adjacent retries return while the current read is pending. The view adds one labeled `ProgressView` inside the existing `AppCard` position; the label uses semantic subheadline sizing and vertical wrapping. No other detail section is refactored.

Three new Swift Testing selectors in `SubjectAdjacentLoadingTests`:

- `test_adjacentLoading_heldFailureAndRetry_preservesPrimaryAndIndependentContent()`
- `test_adjacentLoading_cancelledRead_exposesInterruptedRecoveryAfterReappearance()`
- `test_adjacentLoading_fullRetry_ignoresOlderCompletionWhileNewReadIsHeld()`

They use an actor-held injected catalog and immutable primary-content stub. There is no root factory, Keychain, persistence, namespace store or network client. The controller supports a deliberately late response after cancellation, so result suppression is tested independently from repository cancellation cooperation. Five-second monotonic deadlines bound observations; every thrown requirement cancels the owned task, releases pending continuations and drains it. No arbitrary sleeps are used.

Source-only validation on 2026-10-12: `swiftc -frontend -parse` over the two changed product Swift files and new test file returned exit 0; `git diff --check` returned exit 0. These results are not native compilation, test execution or manual evidence. The duplicate/stale-completion regression cases are authored but not behaviorally demonstrated until root executes them. Root must register the new test through the generated project and run these selectors plus neighboring Subject contracts before accepting the change.

Skills used: SwiftUI expert guidance kept state in the existing MainActor ViewModel and used a semantic, wrapping native label; Swift Testing and concurrency guidance shaped deterministic injected dependencies and bounded task cleanup; change-safety kept request ownership local; frontend-design guidance deferred to the existing app hierarchy; test-driven-development kept criteria/tests ahead of implementation without mislabeling syntax checks as RED; commit-work keeps this slice atomic.

## Cancellation recovery correction (before integration)

Review of `45b78966` found that cancelling the view's `.task { await viewModel.load() }` could leave primary state `.loaded`, no adjacent links and no error. Reappearance calls `load()` again, but its idle guard returns, leaving no visible recovery action. The earlier test invoked a retry method without requiring an exposed recovery state. Preserve that original result as a source-only limitation, not successful acceptance.

Revised cancellation criterion: cancellation of the current adjacent request must publish a distinct interrupted state, preserve primary content, suppress late links and service-error messaging, and show a local Retry action. Reappearance must not issue an implicit read or a global reset. Explicit Retry clears interruption, shows pending progress and recovers real adjacency. An older request cannot publish interruption into a replacement request. The new interrupted card must receive the same four-mode and representative VoiceOver review as loading/error cards; none has been performed here.

The cancellation test will require the interrupted affordance state, call the actual reappearance `load()` entry point and confirm no additional read, then exercise the section Retry method and recovery. Swift Testing negative Boolean expectations will use `== false` to retain diagnostic operands. Existing duplicate and stale-generation contracts remain in scope.

Correction implemented: `isAdjacentContentInterrupted` is published only for the current request's cancellation. Reset and explicit Retry clear it. The view shows a wrapping “Adjacent subject loading interrupted” card (`subject-detail-adjacent-interrupted`) and the existing section Retry identifier (`subject-detail-adjacent-retry`), not a service error. No `.task(id:)`, automatic retry or root lifecycle change is introduced. The revised cancellation contract asserts interruption survives the view's existing `load()` entry point without another catalog read, then clears during explicit retry and remains clear after success. The stale-read contract also checks that the replacement is not marked interrupted.

Follow-up source checks: parsing the same three Swift files returned exit 0; whitespace check returned exit 0. These are still syntax-only checks. The earlier `45b78966` commit is retained, with a separate corrective commit; no test execution, manual acceptance, screenshot or new website observation is claimed.
