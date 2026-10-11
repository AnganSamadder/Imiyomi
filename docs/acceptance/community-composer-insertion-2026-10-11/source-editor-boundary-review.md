# Community 041: bounded Edit/title correction review

Verdict: scoped source/spec CLEAR — no actionable defect found in the new material delta. Native compile and matching rendered replay remain pending and root-owned; this is not editor, keyboard, or whole Community acceptance.

Reviewed immutable range `5e2226e43db8872072c42d9d76d01fc93984956d..091b71bea75a1ef62a776fb7ef2cebe0e098c67e`, comprising `3f0c2c794c17b80d95d8f66943a540fa667280a7` and `091b71bea75a1ef62a776fb7ef2cebe0e098c67e`, in `community-composer-integrated-20261011`. Unchanged insertion/bridge/focus implementation was not re-reviewed. No product edits, jobs, tests, UI, network, or commits were performed by this reviewer.

## Technical Analysis

Problem: the original sheet presenter did not observe the editing child publishing its presentation flag; the New Topic title accepted multiline input despite its intended Next action.

Solution: the destination receives the existing child as `@ObservedObject`, and its editor binding/result labels read that observed child. The binding is scoped to the topic navigation leaf. Only the creation title's vertical axis and multiline line limit are removed; its existing Next/onSubmit transition remains.

## Standards and safety

Safety facts: the presenter must reuse the exact existing editing instance without creating a second draft/transaction owner; covered topic presenters must neither open nor dismiss the shared editor.

- `CommunityHubView.swift:6005` injects `viewModel.editing`; `:8332` declares the injected `@ObservedObject editingViewModel`. No new model instance, lifecycle owner, copied Boolean, timer, or broad child-event forwarding is introduced.
- At `:8396`, the getter combines `navigationPath.last == .topic(destination)` with the observed child's published flag. At `:8400`, a covered destination's setter returns before scheduling `editingViewModel.dismiss()`. The existing async dismiss/pending/draft-persistence contract remains in the model. The editor content receives that same observed instance.
- Topic and post result labels now observe `editingViewModel.state`, retaining their exact target checks. This prevents a successful child's result publication from depending on an unrelated Hub update.
- The only product files changed are `CommunityHubView.swift` and `CommunityTopicCreationView.swift`. No changes to view models, repositories, draft/transaction stores, Core models, runtime admission, root navigation, project registration, tests, or schema occurred in this range. Permission decisions and update-title locked setters are unchanged.
- Creation title now uses ordinary single-line `TextField` (`CommunityTopicCreationView.swift:148`), preserving the existing binding and `.next`/`onSubmit` (`:151`/`:153`). No newline filtering, draft normalization, body Return reinterpretation, save, or migration is added. Long titles now edit horizontally instead of wrapping; persisted text is not rewritten by this delta.

## Specification

The implementation matches the requested bounded correction: actual child observation at the sheet-owning view, shared-child leaf gating in both binding directions, and creation-only single-line title submission. It does not broaden writer access, modify the Editing title, or claim the prior model tests prove native presentation.

The new retained failure note identifies the original compiled candidate and screenshots, keeps the failures explicit, describes the change as source-informed rather than a runtime trace, and requires fresh rendered replay. No pass is inferred from the earlier 14 model tests.

## Verification performed and remaining gaps

Performed: immutable commit-range name/stat/full source diff; pinned surrounding destination construction, binding, result labels and creation focus/binding code; failure-note read; `git diff --check 5e2226e4..091b71be` (clean); unchanged category-test hash and worker status checks.

Not performed: Swift typecheck, native tests, image QA, Simulator, CUA, or manual replay.

Root gates before acceptance:

1. Direct actual Edit Post and Edit Topic present the correct draft; Cancel/swipe close and reopening retains exact draft. Rejected or locked sessions remain blocked.
2. Nested topic routes present only the visible leaf editor and a covered ancestor cannot dismiss it. Include a repeated-topic path if the fixture permits it: equality with the last destination is a value-level ownership guard, not a demonstrated guarantee of distinct retained view-instance ownership.
3. Actual software Next enters the body without appending a title newline; body typing, native Done, title re-selection, larger text and both appearances work. Long titles and a saved pre-existing multiline title remain intact across Cancel/reopen.
4. Reply/New Topic neighbors, pending controls, route restoration, and no accidental submission remain unchanged.

These are rendered and lifecycle gates, not a request for static-label tests or broad model-test churn. The remaining platform behavior is unproved, not a source defect established by this review.

## Preservation and skills

Worker tracked diff remains empty. Its untracked seven-method `CommunityTopicCategoryRestorationTests.swift` remains hash-object `0a712f6b12546d407142bb684e14e1bb87d8665b`. This report is ignored under `.local/project-ops/`.

Used code-review, swiftui-expert-skill, and change-safety. Their observation/ownership checks shaped this bounded review; no additional reviewers were spawned.
