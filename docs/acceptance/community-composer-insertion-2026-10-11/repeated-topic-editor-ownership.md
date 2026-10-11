# Repeated-topic editor ownership

Source pinned to `2f715f0cf9c6a4af242ef147d6b2498f1ec7b8d5` in `community-composer-integrated-20261011`. Read-only product investigation; no source/test edits, jobs, UI, network, commits, or push. Root owns any implementation and rendered replay.

## Technical Analysis

Problem: `CommunityTopicDetailView.editingPresentationBinding` (`CommunityHubView.swift:8344`) uses `navigationPath.last == .topic(destination)` for both opening and allowing dismissal. This identifies a destination value, not a retained navigation frame. Repeated equal frames are legal and persisted, so it cannot always reject covered ancestors.

Solution proposal: retain existing navigation values/persistence and existing editor instance, but attach the editor sheet exactly once at the stable Community Hub navigation surface instead of once per topic destination. This is a bounded source proposal, not an implemented or verified fix.

## Reachability, with limits

1. `CommunityLinkContracts.swift:13–25` explicitly defines topic destination equality/hash using only topic ID and requested post number. Title, slug, counts, and other refreshed metadata do not distinguish two frames.
2. `CommunityNavigationPersistence.updatePath` (`:225`) appends one saved frame per topic path entry, with no deduplication. Restoring maps every saved frame back into the path (`:221`). Repetition is intentional, not malformed state.
3. Existing public test `CommunityRepositoryTests.test_navigationPersistence_whenRepeatedTopicAndProfileBranches_preservesFrameFiltersAndTopicPrefix` (`:1811`) constructs `[.topic(A), .topic(A)]`, recreates the store reader, and asserts both frames survive. It also asserts last-frame `.all` versus first-frame `.topReplies` after pop. The destination equality test at `:1966` explicitly asserts refreshed metadata remains equal for the same ID/post number.
4. For this admitted path, the visible frame's destination and covered frame's destination both equal `path.last`. If the shared editor publishes true, both getters return true; both false setters are authorized by their value guard. This is a concrete, source-demonstrated exclusivity failure of the predicate. It does not establish duplicate UIKit presentation, wrong-host selection, or an actual covered dismissal callback; those are platform outcomes requiring native replay.
5. Related-topic links (`CommunityHubView.swift:8211`) push values without checking ancestry, so a server-provided cycle is not blocked. However, the existing default writable topic1003 fixture has no related-topic cycle (`RootAppRuntime.swift:2909–2978`). The parity9001 payload has related links but is read-only and does not by itself prove a writable return cycle. Do not claim the current manual packet already reproduced this risk.

Do not change destination equality, deduplicate navigation, or add frame IDs to the saved schema as a small editor fix: those would alter the demonstrated repeated-frame/filter contract and old snapshot compatibility. A count/lastIndex lookup cannot identify which equal retained view instance is asking.

## Minimal root-owned repair boundary

All product hunks can stay in `CommunityHubView.swift`:

- Hub already receives its view model through an explicit initializer (`:5958`). Observe the exact existing `viewModel.editing` there as an injected `@ObservedObject`; do not instantiate another editing model or copy its presentation state.
- Move the editing sheet and its async dismissal binding from `CommunityTopicDetailView` to the single Hub navigation surface around the existing destination/other presentation modifier chain. Keep the existing model's admitted presentation flag, pending-dismiss guard, draft persistence, and `CommunityEditingView` content. If retaining the topic-route gate, the sole presenter can check that the current leaf is a topic; no frame-value matching is needed to choose between multiple sheet owners. Preserve existing non-topic/route-leave behavior deliberately; do not silently clear a pending draft or add an auto-present fallback.
- Remove only the per-topic editor binding/sheet. Keep each topic's observed editing child for target-specific result labels. Edit buttons continue calling the same Hub methods and permissions; Reply/creation/link sheets are out of this fix's scope.

The repair's safety fact is one editor presenter per Hub navigation hierarchy. Moving an existing sheet to a stable presenter is smaller than a new transient frame-owner token protocol, does not need schema/state flags, and structurally removes the equal-ancestor competition. Native hosting still must prove that this stable surface presents correctly while a topic is pushed. If it does not, stop and report the actual hosting limitation rather than expanding into a navigation redesign.

## Existing-seam fixture and verification

No extra pure predicate test was executed: the existing public repeated-frame test already demonstrates that the ambiguous state is legal, and a test asserting the same inline equality twice would not verify the presenter repair.

Root can construct a focused host fixture from existing seams:

1. Use `InMemoryCommunityNavigationStateStore` and `CommunityNavigationPersistence` to save `[.topic(A), .topic(A)]` for a synthetic topic with one editable post (ID1003 is suitable). Set first frame `.topReplies`, then append the equal last frame `.all`, using the existing test's sequence. Also consider `[A, B, A]` and same-ID/different-post-number as a contrasting case.
2. Recreate `CommunityHubViewModel` with that navigation store/scope, existing filtered repository stub, `editingAccess: .fixture(CommunityFixtureEditingRecorder(...))`, and existing in-memory draft/transaction stores. Its initializer already exposes those dependencies (`CommunityHubView.swift:3008–3039`). Wrap the actual `CommunityHubView(viewModel:)` in the normal bound NavigationStack host. No production transport/token/writer is needed.
3. Require one actual visible-leaf Post Edit/Topic Edit sheet, correct original/draft, Cancel/swipe closing once, and no dismissal/re-presentation from an equal covered ancestor. Pop and check original frame/filter and editor reopening. Do not Save merely to prove presentation.
4. Existing public model tests protect duplicate path restoration, independent frame filters, draft/admission, and pending dismissal, but cannot prove one SwiftUI presenter. A host/UI replay is the meaningful repair gate; do not call a model `isPresented` assertion a rendered regression test.

For an installed manual fixture, root should use a new dedicated namespace with existing scoped navigation-store APIs, not overwrite the retained COMMUNITY-041 namespace or modify baseline fixture payloads. No new launch flag or broad fixture registration is required by this proposal. A host test seam is proposed, not known to be cheap/runnable in this sparse worker tree; no new harness was created.

## Preservation and skills

Worker's unrelated untracked category-restoration test remains hash-object `0a712f6b12546d407142bb684e14e1bb87d8665b`. This note is ignored. Used systematic-debugging, swiftui-expert-skill, and change-safety to distinguish the reachable ownership ambiguity from unobserved platform failure and keep old navigation/draft contracts intact.

## Root candidate checkpoint, 2026-10-11 14:23 UTC

Root applied the proposed one-file single-Hub presenter boundary after the
native07 job stopped. Hub observes the exact existing editing child and presents
it only when the current leaf is a topic. Topic instances retain result-label
observation but no editor sheet. Navigation equality, saved frames, permissions,
drafts, request freezing and child dismissal guards are unchanged. No new factory,
fixture selector, timer or owner flag was introduced.

`swiftc -frontend -parse` and `git diff --check` pass. One exact-delta source review
is `source-single-presenter-review.md`; its reviewed product blob is
`4ff459d9347d8850b5e1e665a88e0a775f32912f`. Neither syntax nor source review proves
Hub hosting. This candidate is temporarily implemented-unverified; native/manual
verification is blocked by storage headroom. Screens21–44 remain evidence of
`2f715f0c`, not this new presenter candidate.

Next acceptance sequence remains the written host fixture above: actual visible
Edit Post/Topic, Cancel/swipe/reopen; admitted repeated path with one sheet;
pop/filter preservation; non-topic leave/return; pending Cancel/typing refusal;
Reply/New Topic/link neighbors; appearances and official read-only comparison.
Do not ship or mark this repair accepted before those controls are exercised.
