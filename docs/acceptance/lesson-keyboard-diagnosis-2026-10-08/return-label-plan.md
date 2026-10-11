# Distinguish answer submission from keyboard dismissal

Acceptance boundary: `LESSON-016/017`, neighboring shared Review reading and Extra
Study meaning/reading inputs. Current manual Dark/Accessibility Medium fixture
shows a keyboard Done key submitting while the accessory Done is intended to
dismiss. See the separately retained diagnosis; no authenticated live session is
opened to establish this native adaptation.

Change only shared UIKit `returnKeyType` from `.done` to `.go`. Preserve onSubmit,
onDismiss, caller-owned focus, kana conversion, caret behavior and all grading
logic. Review meaning uses a separate SwiftUI field and is unaffected. Independent
read-only source review found no callback/conversion regression.

Required checks before accepting the rendered distinction:

- Run existing focused RomajiTextFieldCompositionTests for atomic edits, caret and
  Return callback behavior. No new test merely for the static key label.
- Build/install committed source; inspect PID/argv and three fixture guards before
  manual input in owned Simulator.
- Manually observe Go on the software keyboard, enter a synthetic draft and verify
  Go submits. Check actual accessory Done dismissal without grading where the
  Computer Use surface exposes it; do not substitute another key or infer a pass.
- Inspect Light/default, Dark/default and Dark/Accessibility Medium and preserve
  distinct failures. Neighboring reading input must show the shared adaptation.
- Keep spoken VoiceOver, unavailable website rendering and remaining layout/error
  states explicitly unverified. No whole requirement promotion.

## Technical Analysis

The callback was already intentional; the displayed label was ambiguous. This
one-line adaptation distinguishes submission from a separate dismissal control
without changing write behavior. Source review is not manual UI evidence. No new
build, test or post-fix Simulator result exists at this commit.
