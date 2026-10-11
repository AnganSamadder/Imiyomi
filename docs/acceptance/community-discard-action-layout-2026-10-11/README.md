# COMMUNITY-032 confirmation actions in landscape

Current bounded result: both warnings and both buttons fit in portrait and landscape in Light/Default, Dark/Default, Light/Accessibility Medium and Dark/Accessibility Medium. Direct Keep and Discard taps, open-sheet rotation, exposed accessibility Cancel, and same-namespace keep/clear restoration were manually exercised on the committed product. See [manual-test-log.md](manual-test-log.md) and [comparison.md](comparison.md). Spoken VoiceOver, swipe dismissal, pressed feedback, and overflow scrolling remain unverified; this is not whole COMMUNITY-032 acceptance.

Acceptance written before implementation. Base `699467c35219a9409bb5057beb206c67652d0124`; previous product source `3732f2ec`. Read the complete contrast packet and inspected its original `simulator/COMMUNITY-032-04-confirmation-landscape-axm-before-scroll.png`: warnings and Keep Draft render, but Discard Draft is below the visible area. Root's wheel/coordinate-scroll/drag attempts did not change offset. That establishes failed reachability verification, not the cause of the unsuccessful scrolling.

## Five acceptance checks

1. On the owned supported iPhone, open confirmation in landscape Light/Accessibility Medium. Both Keep Draft and Discard Draft must be fully visible and directly tappable without scrolling the warning. Repeat Dark/Accessibility Medium and default text in both appearances. Preserve the existing minimum-44-point button surface and measured high-contrast styles.
2. Read both complete warning paragraphs, including the reconciliation clause, in portrait and landscape. If warning content exceeds its viewport, manually scroll it in both directions. No truncation, hidden clause, or text-size cap is acceptable. This action-layout change does not itself prove scrolling works.
3. Rotate portrait → landscape → portrait while confirmation is open. Labels, action roles/identifiers, full warning content, and draft/destination remain intact. Portrait retains vertically arranged actions; compact-height layout may place them side by side to preserve warning space.
4. Tap Keep Draft and separately dismiss the sheet without discarding. Exact local draft and post destination must remain through same-namespace relaunch. Explicit Discard Draft must still invoke only the existing guarded local operation; reopening and relaunch must show the cleared draft. Do not submit any reply or mutate a live account.
5. Check VoiceOver order and reachability from warning to both actions, plus focus and pressed feedback. Source layout and AX-tree presence are not spoken VoiceOver proof. Recheck rendered default contrast if pixels change; prior style evidence does not certify new layout interaction.

## Implemented bounded change and invariants

Moved only the existing action group to a bottom safe-area inset outside the warning ScrollView. `AnyLayout` uses side-by-side actions in compact height, stacked actions otherwise. This makes action placement independent of warning scroll position and is intended to leave more warning space in landscape. Button styles, IDs, closures, draft/submission guards, warning strings, sheet detent, and all persistence/admission/network behavior remain unchanged. No extra controls or test hooks.

Root retains the sole build, Simulator, and read-only Helium lane. Worker owns only this note and the reply confirmation layout within `CommunityHubView.swift`. No project/index/shared/root edits or live writes; deny-all fixture boundaries remain unchanged.

## Historical worker verification before root manual replay

Baseline and changed-source `xcrun swiftc -frontend -parse apps/ios/WaniKani/FeaturesApp/Community/Views/CommunityHubView.swift` passed with exit 0. `git diff --check` passed. Full diff inspection confirms only the reply composer's vertical-size-class dependency and confirmation action placement changed. Parse is not typecheck or a build.

No static-label/private-property tests were added for this layout-only change. Worker ran no Xcode build, Simulator, Helium, or network action. Root must build and exercise the five checks above; no whole COMMUNITY-032 promotion follows from source checks. Remaining risk: safe-area allocation and compact-height propagation must be observed in the actual nested sheet; warning scrolling, rotation and spoken VoiceOver remain unverified for this revision.

The paragraph above records the worker handoff, not the current result. Root subsequently built and manually exercised the bounded layout, rotation and draft transitions in the linked manual log. One independent artifact review inspected all 15 new originals: full warnings/actions visible, no privacy mismatch, and default rendered contrast passes (Keep Light 17.4975:1/Dark 13.2314:1; Discard Light 6.8496:1/Dark 7.7315:1). Current remaining limits are stated at the top and in the manual log; no spoken VoiceOver or swipe pass is granted.

## Technical Analysis

- Problem: placing confirmation actions after the warning makes the destructive action depend on scroll reachability in landscape Accessibility Medium.
- Solution: reserve a separate adaptive action area and leave the complete warning in its own ScrollView. The native reason for prior no-offset gestures remains undiagnosed; full warning scrolling is still a manual gate.
