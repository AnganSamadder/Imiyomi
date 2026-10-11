# COMMUNITY-041 editor boundaries — failed candidate retained

Computer Use, 2026-10-11 13:15–13:18 UTC. Committed source
`5e2226e43db8872072c42d9d76d01fc93984956d`, compiled/installed debug library
`bac383e55804d7392b52f8a7aee9ba66d455562afb1e9748429ae9d5a10cf33b`.
Same owned iPhone17 / iOS26.0.1 / 23A8464 / Simulator67109, portrait,
Light/default. PID4713 and argv/deny-all/test/run-ID guards checked before input.
Namespace `community041-20261011-composer-light-default-01`, no reset/reseed,
no optional Community overlay. Synthetic authenticated `communityLoaded` fixture.

## Edit Post / Edit Topic: fail

After Reply Cancel, topic1003 showed its original post1,
`Deterministic fixture post.`. AX Edit post1 first scrolled the real control into
view. A subsequent coordinate tap on the visible Edit did not present an editor.
Screenshot10 at 13:16:04Z retains that failed state. I then tapped Edit Topic
(AX, followed by the visible coordinate control once); no sheet appeared.
Screenshot11 at 13:16:30Z retains this separate failed boundary.

Back briefly returned editor AX fields during the navigation transition, but the
next pixels showed the Community list, not a usable editor. This is not editor
acceptance. No Save, Like, Bookmark or other mutation action was activated.

Source inspection finds the topic view observes the Hub only, while the sheet
getter reads its nested immutable `editing` ObservableObject's published flag.
The child is not forwarded or observed there. Reply uses a Hub-owned published
flag; New Topic has an observed creation presenter and opens successfully.
The bounded correction injects the existing editing child as `@ObservedObject`
into the actual topic view, using it for presentation and result labels. It does
not create another editor, alter access or write state, or change persistence.
Rendered replay is required; this explanation is source-informed, not a trace.

The editor child is shared by retained topic destinations. Its observed sheet
getter and dismissal setter are scoped to the actual navigation leaf, so a
covered ancestor cannot present or dismiss that same editor. This is a source
ownership safeguard; nested-leaf manual verification is still required.

## New Topic title Next: fail

From the visible Community list I tapped New Topic, typed
`Fixture spoiler topic` into its title, and showed the software keyboard using
the observed Simulator shortcut. Actual Next inserted a newline into the title
instead of moving to body. Screenshot12 at 13:17:19Z shows the taller title and
Next still present. The title's native AX value also ended in a newline.
I removed only that test newline with Backspace, retaining the local draft.

The source is a multiline `TextField(axis: .vertical)` with `lineLimit(1...3)`.
The correction makes the topic title single-line while retaining its existing
Next/onSubmit transfer to the multiline body. No draft normalization, schema
change or silent migration is introduced. Editing's title was already single-line.

## Remaining gates

The separate focused native job for this candidate passed 14 distinct tests;
those did not exercise the rendered editor presentation or title Next. These
manual failures take precedence. Replay direct Edit Post, Edit Topic and title
Next after a fresh committed build, then complete appearance, lock, relaunch,
comparison and accessibility checks. Whole COMMUNITY-041 remains partial.
Official read-only guidance and capture limits are in `website-observation.md`.
All screenshots are synthetic; no live Community mutation occurred.

## Compiler gate, 13:22 UTC

The first native compile of `091b71be` (native-focus04, exit65) stopped before
tests with `the compiler is unable to type-check this expression in reasonable
time` at the topic view body. Complete output is retained in
`automated/native-focus04-complete.log`; zero tests or rendered gates are credited.
One targeted repair extracts the unchanged leaf-scoped closure binding into an
explicit `Binding<Bool>` property outside the modifier chain. Native rerun and
manual acceptance remain required. No AnyView erasure or behavior workaround.
