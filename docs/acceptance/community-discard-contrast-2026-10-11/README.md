# COMMUNITY-032 confirmation button contrast

Root current evidence: committed3732f2ec strict build/install match; default native
pixel ratios pass4.5:1 and portrait warning/action layout fits all four modes.
Direct touches, accessibility Cancel, preservation/relaunch and local discard/
empty relaunch pass within the synthetic boundary. Landscape Discard reachability,
actual gesture dismissal and spoken VoiceOver remain unverified. See
[manual-test-log.md](manual-test-log.md) and [comparison.md](comparison.md).
Worker intent/checks below are historical source-only results, not current passes.

Acceptance written before implementation. Base `fe07639785f46d31a3560331c84bd11e6d5026ff`; this is a separate follow-up to the manually exercised scrollable confirmation, not an amendment of that work.

## Failure and scope

Root's original screenshot pixel QA reports the current normal-size button text pairs in native sRGB:

| Control | Appearance | Foreground / background RGB | Measured ratio |
| --- | --- | --- | --- |
| Keep Draft | Dark | (0,145,255) / (57,57,61) | 3.5553 |
| Discard Draft | Dark | white / (255,66,69) | 3.4329 |
| Keep Draft | Light | (0,136,255) / (233,233,235) | 2.9033 |
| Discard Draft | Light | white / (255,56,60) | 3.5697 |

These are root-reported measurements, not a new worker pixel audit. All fall below the 4.5:1 normal-text target. The already exercised warnings, Keep Draft, sheet dismissal, same-namespace draft restoration, confirmed local discard, and cleared-draft relaunch must not change. Only the two reply-confirmation button styles are in scope; other Community composers, runtime, admission, navigation, project, and registry are not.

## Acceptance

1. Re-measure native rendered button-label interiors and backgrounds in Light/Default and Dark/Default; both controls must reach at least 4.5:1. Source color calculations alone are not runtime acceptance.
2. Inspect Light/Dark Accessibility Medium with full labels and warnings reachable, without a type-size cap. Each button's visible label surface must be a useful full-width target at least 44 points high.
3. Keep Draft and interactive dismissal preserve exact draft/destination. Explicit Discard Draft alone calls the unchanged guarded local-discard operation; a subsequent same-namespace relaunch remains empty. No submission or live account mutation.
4. Confirm button roles, labels, identifiers, logical VoiceOver order, focus and pressed feedback remain usable. Do not infer spoken VoiceOver results from source inspection.

## Intended palette and cheap check

Keep Draft uses existing `AppTheme.primaryText` on opaque `AppTheme.cardBackground`. Discard Draft uses white text on opaque deep red, light (0.70,0.10,0.08) and dark (0.64,0.10,0.12). A local `ButtonStyle` owns text/fill explicitly rather than relying on system tint transformation, and preserves native Button actions/roles.

WCAG sRGB transfer function and relative-luminance calculation for the intended source pairs yields Keep Light 17.4223, Keep Dark 13.1641, Discard Light 6.8659, Discard Dark 7.7085. These computed ratios are design inputs, not native screenshot measurements. Pressed feedback must not reduce label opacity or alter these text/fill pairs.

Baseline and post-change `xcrun swiftc -frontend -parse apps/ios/WaniKani/FeaturesApp/Community/Views/CommunityHubView.swift` passed with exit 0; `git diff --check` passed. Full diff inspection confirms the only product edits replace the two styles and add their private ButtonStyle. No warning, action, guard, navigation, storage, or admission change. Press feedback changes the outline only, preserving the intended label/fill pair. Labels wrap vertically and the padded label surface, rather than an outside empty frame, supplies the full-width minimum-44-point target.

Root build/manual acceptance remains pending. No static-label/private-property tests were added because they would not exercise this rendered contrast defect. Worker performed no Xcode build, Simulator/Helium interaction, network access, or push. Do not promote COMMUNITY-032 from this source-only result.

## Technical Analysis

- Problem: system-bordered/tinted confirmation buttons render below 4.5:1 normal-text contrast in both appearances.
- Solution: scope an explicit adaptive, opaque button palette to the existing confirmation actions. Preserve warning content, scrolling, guards, persistence, and action semantics. Manual acceptance remains with root.
