# COMMUNITY-041 — editing footer collision

## Technical Analysis

- Problem: actual e75 Post Edit Computer Use replay at Accessibility Medium
  shows Discard Draft glyphs overlapping the insertion guidance in both Dark
  and Light appearances. Captures57/58 are direct failing-before pixels; the
  older New Topic capture23 did not establish this collision.
- Solution: keep the existing safe-area footer, conditions, button, confirmation
  and draft transaction behavior; give its inset full width, symmetric8-point
  vertical spacing and an opaque existing screen-background color. This removes
  overlapping text behind the persistent action without shrinking body text.

Safety facts: `canDiscardDraft` still governs visibility, and the same action
only opens the same confirmation. No model, mutation payload, pending lock,
navigation/schema, focus ownership or external transport changes. Editor serves
post and topic editing, so both need native layout/control replay. Neighbor Reply
and New Topic footers are not changed or declared fixed by this patch.

Syntax parse and whitespace checks pass. One exact-delta source review is
[source-editing-footer-review.md](source-editing-footer-review.md), scoped CLEAR
for blob `ad1122200e48402a10dcfa4e6d927a9ecdb81284`. Native rebuild and
post-fix rendered/manual comparison are pending. Opaque separation does not prove
scroll reachability; no extra model/static-label test is warranted for this
visual-only delta. Keep the failed pixels and unavailable gestures explicit.
