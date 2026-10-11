# Community 041: Edit sheet observation and New Topic title Next

Source inspected at `community-composer-integrated-20261011` HEAD `5e2226e43db8872072c42d9d76d01fc93984956d`; references below are pinned to that commit. Root began its own working-tree changes during this diagnosis; those changes are not reviewed here. This is a source diagnosis and root-owned implementation proposal, not native or manual acceptance. No product edits, executable checks, UI, network, build, or commits were performed by this worker.

## Technical Analysis

### Problem: visible Post Edit does not present its sheet

Root observed Reply/Cancel working, but repeated visible Post Edit activation produced no sheet. The source has a concrete missing observation edge:

- `CommunityHubView.swift:1458` declares legacy `CommunityHubViewModel: ObservableObject`; `:1741` holds immutable `let editing: CommunityEditingViewModel`.
- `:2094` `presentPostEditor` checks raw content and delegates to `await editing.present(...)`. `presentTopicEditor` at `:2106` follows the same path. Neither changes a published Hub property.
- `CommunityEditingViewModel.swift:37` owns `@Published private(set) var isPresented`; its admitted `present` branches publish true (normal path `:223`). Rejected capability/subject paths remain false. Its async `dismiss` at `:254` retains pending-state protection and draft persistence.
- Sheet-owning `CommunityTopicDetailView` at `CommunityHubView.swift:8325` observes only Hub. Its editor sheet at `:8389` reads `viewModel.editing.isPresented`, without observing that child. Hub contains no child `objectWillChange` forwarding; the sole explicit send at `:3098` belongs to navigation-filter updates.
- `CommunityEditingView` observes the child after sheet creation; that cannot invalidate a presenter whose sheet is absent.
- Reply instead reads Hub's own `@Published isReplyComposerPresented` (`:1693`, sheet getter `:8381`). Creation's `CommunityTopicCreationEntryView` directly observes its creation view model (`CommunityTopicCreationView.swift:6`) and binds its own `isPresented` (`:38`). These analogous paths explain why their presentation can update without another Hub change.

The structural observation defect is confirmed. The worker did not sample runtime presentation values, so it does not claim every reported failed tap reached the admitted `present` branch or that this alone proves the rendered failure's cause.

### Solution proposal: observe the existing child at the presenter

Root owns `CommunityHubView.swift`. Smallest direct-observation hookup, retaining the same child identity and all storage/permission behavior:

1. At the existing navigation destination construction (`:6005`), pass `editing: viewModel.editing` alongside destination and Hub.
2. Add `@ObservedObject var editing: CommunityEditingViewModel` to `CommunityTopicDetailView`. Use this observed instance for the existing editor sheet's getter, its `await editing.dismiss()` setter, and `CommunityEditingView(viewModel: editing)` content. Keep the asynchronous setter; `isPresented` has a private setter, so do not replace the binding with a writable projected published property.

No model migration, duplicate presentation Boolean, force-notify call, broad event forwarding, observer/timer, repository, store, permission, or write-admission changes are needed for this hypothesis.

Existing ownership caveat: every retained topic destination uses the same Hub/editing child, and the existing editor binding has no visible-leaf guard. Direct child observation also invalidates any retained ancestor presenter. Do not assume hidden NavigationStack ancestors cannot compete. A nested-topic replay must prove only the current leaf presents. If explicit scoping is needed, root should gate the editor getter by `viewModel.navigationPath.last == .topic(destination)` and prevent a non-leaf dismissal callback from clearing the shared editor; this is presentation-owner scoping, not evidence of the original tap failure. Keep navigation/persistence semantics unchanged.

### Problem: software Next inserts a title newline

Root observed New Topic opening, typed title `Fixture spoiler topic`, then actual software Next inserted a newline into the title rather than moving to the body (retained `COMMUNITY-041-12` capture).

`CommunityTopicCreationView.swift:148` deliberately creates `TextField("Title", text: titleBinding, axis: .vertical)`, with `lineLimit(1...3)` at `:150`. The keyboard label is `.next` at `:152`; the only transfer callback is `onSubmit` (`:154`), setting the title FocusState to nil and body intent true. A multiline field can accept a line break; a keyboard label is not an input-policy change. The actual failure is consistent with the newline being handled by this multiline control rather than invoking the intended submit callback. No runtime callback trace was collected by this worker.

Editing's topic title is not configured the same way: `CommunityEditingView.swift:159` uses an ordinary `TextField`, with neither vertical axis nor Next/onSubmit. Its post body remains the separate multiline editor. Do not apply a hypothetical multiline-title fix to Editing.

### Solution proposal: single-line creation title, unchanged body

Root owns `CommunityTopicCreationView.swift`. Remove only the creation title's `axis: .vertical` and `lineLimit(1...3)`, retain `.submitLabel(.next)` and the existing `onSubmit` focus transfer. This changes long-title editing from wrapping to horizontal single-line editing. Do not trim, rewrite, or erase already saved multiline titles; preserve the title binding, view-model guards, saved draft, category, body editor, and locked-state behavior. Do not filter newline characters from the setter or reinterpret body Return.

## Root verification gates

1. In the admitted owned fixture, actual visible Post Edit opens the expected original/draft without another filter/feed/scroll event. Cancel and reopen retain the existing draft. No Save is implied by this gate.
2. Topic metadata Edit opens its correct title/category editor; rejected/read-only permissions remain unavailable. Nested-topic leaf presentation must not create multiple sheets or allow a covered ancestor's dismissal to clear the active editor. Reply and New Topic presentation remain intact.
3. In New Topic, actual software Next transfers caret/input to body without appending a title newline. Type an actual body character, then native Done dismisses the body keyboard; tapping title relinquishes body focus. Repeat both appearances and larger text, including the hardware-hidden/accessory case as applicable.
4. Cancel/reopen preserves title/body/category exactly, including a pre-existing saved title with a newline. Locked/pending controls cannot mutate the draft. Do not exercise production writers.

Existing editing/creation view-model tests can protect admission, draft, and dismiss behavior but do not prove SwiftUI child observation, keyboard Next dispatch, or rendered sheet ownership. A model-only `isPresented == true` test would miss this presentation gap. No static/source-text test is recommended. Native compile/focused neighbors and matching manual replay remain root-owned and pending.

## Preservation

The isolated worker's untracked seven-method `CommunityTopicCategoryRestorationTests.swift` remains untouched, hash-object `0a712f6b12546d407142bb684e14e1bb87d8665b`. This note is ignored under `.local/project-ops/`. No source or registry acceptance claim is made.
