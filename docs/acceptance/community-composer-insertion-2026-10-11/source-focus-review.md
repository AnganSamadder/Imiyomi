# COMMUNITY-041 focus correction — independent source/spec review

Scoped clear: no actionable source defect found in this correction delta.
Native acceptance remains pending/root-owned; no reviewer job or UI ran.

Reviewed committed diff
`b34de1ff5219495e5c8cf87416b3446ca909673a` →
`5e2226e43db8872072c42d9d76d01fc93984956d` in
community-composer-integrated-20261011, plus
initial-manual-failures.md and enough current four-view/locked-setter context.
The four source files match `5e2226e4` at inspection. Unchanged insertion algorithm,
parser/renderer, model state machines and earlier `9c14` review are not re-reviewed.
Skills used: code-review, change-safety, SwiftUI (focus/state references).

## Standards and correctness

- Reply body intent moves from unassociated FocusState to private State
  (`CommunityHubView.swift:9667`). RawBodyEditor and representable consume
  `@Binding`, and UIKit delegate begin/end editing reports actual responder
  transitions. Coordinator update reads the latest binding; synchronization
  guards prevent update-driven responder changes from feeding back as user
  edits. No extra autofocus or route observer was introduced.
- New Topic and Editing keep actual SwiftUI title FocusState but give body
  its own private State. Only title remains in Field. Title focus clears body
  intent; body focus clears title. New Topic's Next explicitly clears title
  then requests body (`CommunityTopicCreationView.swift:136–157`). Existing
  eligibility and setters still govern whether the body can become editable.
  Editing is post-body OR topic-metadata, not a two-field editor; its handlers
  remain safe for either draft kind (`CommunityEditingView.swift:88–97/143`).
- Raw body attaches one UIKit toolbar in makeUIView
  (`CommunityRawBodyEditor.swift:107/134–151`). Its target is the coordinator
  retained for the representable lifecycle; the coordinator's textView and
  controller coordinator references are weak. Done only clears parent focus
  intent and resigns the native responder. It has no submit/save/discard action
  and no raw text write. Existing dismantling severs delegate/controller links.
  The accessory belongs to its UITextView; it is not a shared root accessory.
- Losing editability now also clears focus intent (`RawBodyEditor:53–57`).
  Coordinator update refuses/resigns editing when !isEditable, and
  textViewShouldBeginEditing rejects locks. Reply updateReplyDraft retains its
  locked/topic/destination guards; Editing/Creation body setters reject both
  frozen drafts and corrupt ledgers. Existing setter-authority readback still
  restores rejected native edits/Undo. No permission bypass or mutation-capable
  dependency was added.
- All changed UI state/coordinator work remains MainActor via SwiftUI/explicit
  raw-editor isolation. This review has not independently typechecked that
  boundary; root's strict native job owns compiler/executable proof.

## Specification versus evidence

The correction addresses the recorded absent keyboard Done and Undo-associated
keyboard disappearance at source level. It intentionally does not weaken the
stale-text/selection guard to make AX setValue appear successful. The retained
manual report correctly treats AX text followed by rejected insertion as a
failure, and the one later native edit/Undo observation as partial evidence.
The diagnosis that unassociated FocusState caused native disappearance remains
an inference, not a delegate trace or proven SDK cause.

Material native gates, not source findings:

1. Reproduce actual native Unicode selection/insertion → Undo → Redo with keys
   shown. Draft updates must retain responder/caret and exact text/selection;
   hardware-hidden/software-keyboard cases must expose a reachable native Done.
2. Actual Done must dismiss without text mutation; real body refocus must work.
   In New Topic, title Next must land in body, then body→title and title→body
   taps must leave one owner. Observe any duplicate SwiftUI/native Done bar or
   defaultFocus returning to title; source inspection cannot prove timing.
3. Use admitted hermetic pending/ambiguous/quarantined/locked states: body does
   not accept edits, insertion, Undo or focus while frozen; final raw draft stays
   exact. Focus loss/unlock must not independently post or reopen editing.
4. Reply, New Topic, Edit Post and Edit Topic remain reachable with usable Done
   in light/dark and larger text; appearance/rotation, Cancel/reopen/relaunch and
   accessible dismissal must retain expected drafts. Do not credit unreachable
   fixture editors, AX-only typing, or a pure test pass as rendered acceptance.

Cheap check performed: source-only `git diff --check b34de1ff 5e2226e4 --
apps/ios/WaniKani/FeaturesApp/Community/Views` is clean. No syntax parse,
typecheck, tests, build, UI, network or changes in the root worktree were made.
Only this ignored worker note changed; unrelated category test preserved.

## Technical Analysis

Problem: the first native candidate had no visible keyboard Done and lost the
keyboard after Undo; runtime cause was not established. Solution reviewed:
separate UIKit body responder intent from SwiftUI title focus and attach native
Done, while preserving locked binding authority. Scoped source/spec review is
clear; native compiler and rendered acceptance remain with root.
