# COMMUNITY-041 — bounded AXM footer triage

2026-10-11. Product HEAD confirmed `2f715f0cf9c6a4af242ef147d6b2498f1ec7b8d5` in community-composer-integrated-20261011. Inspected the single original PNG `docs/acceptance/community-composer-insertion-2026-10-11/simulator/COMMUNITY-041-23-new-topic-dark-axm-footer-clipping-unverified-scroll.png` at original resolution and relevant composer/editor layout source. No other artifact QA repeated; no edits to product, UI interaction, build/test/probe, network or push.

## Result

No minimal product fix is justified by this evidence alone. Keep footer/status reachability blocked-verification, not passed and not diagnosed as broken scrolling. Root reports one wheel and one drag without observed offset; those attempts do not distinguish an input-delivery/target limitation from a product gesture problem.

Pixels show the full Category heading and No category menu label/chevrons. Discard Draft is fully visible below the menu; its glyphs do not collide with the menu glyphs in this capture. The local-only status begins below the footer and is cut by the bottom viewport. The visible portion therefore does not establish that all status text is readable, but offscreen continuation alone is not internal truncation. The body and insertion explanation fit their card without clipped lines. Only synthetic title/body content is visible; no credential/account exposure found.

## Technical Analysis

- `CommunityTopicCreationView.swift:110–123` uses an outer ScrollView containing title, body, category and creationStatus in a VStack, then `.safeAreaInset(edge: .bottom) { discardControl }`. There is no fixed outer height or `.scrollDisabled` in this path. The footer has no opaque background (`236–249`), so scrolling content can remain visible in/behind the inset region; this explains the visual layering concern, not whether the scroll range is sufficient.
- `CommunityRawBodyEditor.swift:18–32` sets the editor height to `max(minimumHeight, lineHeight * 6)`, with a scaled body line height. New Topic passes minimumHeight 220 (`CommunityTopicCreationView.swift:172–181`). At AXM this intentionally consumes more vertical space, while the outer ScrollView should accommodate the complete form. A large editor is not evidence that the footer is inaccessible.
- The nested UITextView itself has `isScrollEnabled = true` (`CommunityRawBodyEditor.swift:97–103`). A gesture delivered over the editor may be handled differently from a gesture over the outer form; this is a plausible input-target distinction, not a reproduced cause. No assumption is made about where the failed root gestures landed.
- Adding arbitrary bottom padding, shrinking the six-line editor or replacing the safe-area inset would be speculative here. An opaque footer could improve visual separation, but it would not prove or repair reachability and is not proposed as a functional fix from this capture.

The next material evidence must show an actual outer-form scroll or accessibility traversal reaching the complete status and category control clear of the footer, with observed offset/result. Root owns that manual lane; this reviewer did not attempt a workaround. Do not mark scrolling, whole-mode acceptance, spoken VoiceOver or a whole inventory ID passed based on this source inspection.

Applied code-review and SwiftUI focus/layout evidence discipline. Only this ignored triage note was authored.
