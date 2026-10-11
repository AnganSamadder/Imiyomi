# Community edit footer delta QA

Result: scoped source CLEAR; no actionable defect found in the four-line footer diff. This is not post-fix visual or interaction acceptance.

Reviewed root community-composer-integrated-20261011 HEAD `3b315610793b80772c6f8d0fb222d1e9b005cd93` plus its uncommitted CommunityEditingView.swift footer delta. Exact candidate Git blob: `ad1122200e48402a10dcfa4e6d927a9ecdb81284`; file SHA256: `c2a99285adeadf3f8f628bf50164f6a23d946442972dd46abed35442f893aa88`. Parent source file SHA256: `31c18f503a4d2d66f979f9d8427fed1ae69e477089792cbeaac3bebf261a0eac`.

Inspected both requested original PNGs with view_image at original resolution, not historical triage23:

- COMMUNITY-041-57-e75-dark-axm-discard-overlaps-guidance.png — SHA256 `54cf76e7ea0d4645cae13db5c9d79c9371a939002211e7d42e3bdb7cf534ef91`
- COMMUNITY-041-58-e75-light-axm-discard-overlaps-guidance.png — SHA256 `32e91519c6aaa1b16e596ff82af15f7cf600c1ed9400874bacea35b1ff03cf3a`

Both originals visibly show the red Discard Draft glyphs crossing the final gray insertion-guidance line, over a translucent bordered button. The original fixture post and tagged local draft are visible; no credentials or personal account data were observed. These are defect witnesses from the earlier e75 installed app, not renders of the candidate source.

## Standards and specification

The delta keeps the bottom safe-area inset and replaces bottom-only8 padding with a full-width frame, vertical8 padding, and an opaque appearance-adaptive screen background. AppTheme forwards to CoreTheme's solid RGB colors, so this is an opaque footer panel rather than another translucent material. This directly separates the footer paint from underlying scrolling content. Ordinary layout is relative to available width; no new screen-size assumption or fixed footer height was added.

The existing bordered destructive Button, minHeight44 frame, horizontal padding, community-edit-discard identifier, canDiscardDraft visibility gate and confirmation-state assignment are unchanged. The initial tap still opens confirmation rather than deleting a draft. Confirm/Keep Editing actions and confirmation message remain unchanged. No draft/model, frozen attempt, pending-state gate, dismissal ownership, transport, or persistence behavior changed. Source inspection retains the existing44-point minimum layout constraint; it does not prove the actual tappable area.

Skills used: code-review and swiftui-expert-skill. The SwiftUI layout/accessibility guidance informed the relative-width, native Button and minimum-size checks; no broader UI refactor was suggested or performed.

## Limits and next evidence

No build/test, UI/Simulator/Xcode/Helium/network, source/shared edits, commits or push were performed. This ignored report is the only review-owned write. Native compilation and post-fix manual rendering remain unverified by this review. Root must inspect both Light/Dark Accessibility Medium after rebuilding, confirm the entire guidance remains readable or reachable by scrolling rather than merely hidden by the new opaque panel, and exercise actual Discard→confirmation→Keep Editing without unintended draft removal. Actual touch target, keyboard interaction, other text sizes/orientation, spoken VoiceOver and full editor/parity acceptance are not credited.

## Technical Analysis

Problem: the current AXM witnesses show insertion guidance visible beneath a translucent destructive footer button, causing text collision.

Solution: the candidate gives that safe-area footer an opaque, full-width, padded background without changing action/state ownership. Source is clear; rebuilt pixels and actual controls must establish closure of the visual defect.
