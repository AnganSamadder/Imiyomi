# Community 041: title Next → native body responder

Bounded source diagnosis at `bea05c47789ef4a3e56e0adbc65c3d34f6060d93`. No source changes, probes, native tests, build, UI, network, or commits by this worker. Root owns implementation and actual replay.

## Technical Analysis

Problem: root's matching installed-candidate replay now shows no title newline, but actual software Next dismisses the keyboard without a visible body caret or native Done. An actual hardware `?` without refocus changes neither field. Root retained failure14 at 2026-10-11 13:28:05Z. This is stronger failure evidence than the 14 passing model tests or a focus-intent Boolean. Direct body tapping/typing worked on prior `5e2226e4`; it is not proof of this candidate's Next path.

Solution proposal: one creation-only native-transfer trial, removing competing explicit SwiftUI dismissal requests. It remains a falsifiable hypothesis, not an accepted correction or confirmed event trace.

## Source path and uncertainty

- `CommunityTopicCreationView.swift:153` `onSubmit` writes `focusedField = nil`, then `isBodyFocused = true`. The former requests SwiftUI title focus dismissal; the latter requests a UIKit body responder through its representable binding.
- The same view's `.onChange(of: isBodyFocused)` also writes `focusedField = nil` when body intent turns true. The title-gained callback writes body intent false. Both frameworks can therefore issue focus work during the same rendering/update cycle.
- `CommunityRawBodyEditor.swift:154` Coordinator `update` synchronizes the representable and, at `:169–170`, invokes `UITextView.becomeFirstResponder()` when intent is true and editing is admitted. It does not inspect that method's result.
- `isSynchronizing` suppresses delegate-to-binding focus writes during this update. Outside synchronization, `textViewDidBeginEditing` (`:178`) reports true and `textViewDidEndEditing` (`:183`) reports false. A native end event can therefore extinguish body intent after an unsuccessful or subsequently revoked transfer. The source does not tell us whether this happened in failure14.
- The body has its own native Done accessory (`:149`) and text changes pass through the existing authoritative draft binding. Nothing in these seams equates `isBodyFocused == true` with `isFirstResponder == true`.
- Both creation title/body model setters reject corrupt or locked drafts. No confirmed evidence here suggests a write-admission failure; keep those guards untouched.

Ranked hypothesis: an explicit SwiftUI focus-clear operation overlaps or follows UIKit's body acquisition, leaving no responder. Alternative: the body acquisition itself fails (for example native responder readiness), or the submit callback does not run as assumed. The worker has no trace of callback order, `becomeFirstResponder()` success, responder lifetime, or actual body intent in this replay. Do not label any of those alternatives established.

## Smallest root-owned falsifier

Only `CommunityTopicCreationView.swift`:

1. In title `onSubmit`, request `isBodyFocused = true` only; remove the explicit `focusedField = nil` there.
2. Remove the creation view's body-true→`focusedField = nil` onChange block, which would otherwise recreate the explicit dismissal request.
3. Retain title-gained→body=false, existing native body coordinator, single-line title, Next label, default initial title focus, and Done clearing both.

Intended event contract: let the existing body's `becomeFirstResponder()` perform the native transfer from the title instead of separately dismissing the title and then asking another framework to focus the body. The title's FocusState must subsequently reflect its actual loss of focus; this reflection is a runtime gate, not assumed source proof. Do not invert write order and keep both operations, add an unassociated body FocusState case, or make a Bool latch pretend to report native ownership.

This trial needs no Task.yield, scheduling delay, retry, observer, forced autofocus, new focus flag, bridge mutation, schema change, or draft normalization. Creation-only scope avoids changing Reply/Editing's independently exercised body paths.

## Actual replay and falsifier

On the same admitted saved draft, type/select title, use actual software Next once, then without another tap require visible body caret/native Done and an actual `?` entering body only. Title must stay unchanged, with no trailing newline. This is the primary gate; a true model Boolean is not acceptance.

Then require native Done to dismiss, actual title re-selection to move input away from body, direct body tap to work, Cancel/reopen to preserve exact title/body/category, and locked-state denial. Repeat both appearances and larger text/software-keyboard and hardware-hidden accessory conditions as root's lane allows. No Create/Save is authorized by these focus gates.

If removing those two explicit dismissal requests still fails, the hypothesis is insufficient. Preserve the result and stop this trial chain rather than adding repeated focus writes. A fully native title→body responder handoff would require a separately scoped UIKit title control/delegate connected to the real body responder, with admitted-edit checks and focus/end reporting. That is a larger feature-local bridge change and is not authorized or implemented by this note. A forwarding API on the existing body controller alone would still leave SwiftUI title teardown ordering unresolved; do not call it a guaranteed architectural fix.

No cheap model-only regression can prove this cross-framework transfer. Native responder-hosted checks, if root has an existing usable seam, must assert the actual first responder and real text target; otherwise matching rendered replay is the minimum gate.

## Preservation and skills

The worker's unrelated untracked `CommunityTopicCategoryRestorationTests.swift` remains untouched. Used systematic-debugging, swiftui-expert-skill, and change-safety to separate observed failure from event-order hypotheses and limit the candidate to one feature. This note is ignored under `.local/project-ops/`.
