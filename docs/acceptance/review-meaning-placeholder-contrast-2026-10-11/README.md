# Review meaning-field placeholder contrast

Current bounded evidence: [manual audit](manual-test-log.md) and
[fresh Helium comparison](comparison.md), October 11, 10:45–10:48 UTC. Committed
strict build passed and installed dylib matched. Four appearance/text-size layouts,
blank Submit/Return, unsent editing, Today-card reentry and relaunch were manually
exercised. One independent [contrast/artifact audit](contrast-audit.md) passed:
Light17.4975:1 and Dark12.2856:1 at both text sizes. No whole-ID acceptance.
The worker preparation and historical measurements below remain their original
pre-implementation record, not claims that the current binary is still unbuilt.

Prepared from exact PR148 commit `71d996961511b014e327f3ae48eab287ca125252`.
Scope: REVIEW-026 (Keyboard and focus) and REVIEW-027 (Review accessibility),
verified against that commit's inventory. No whole-ID promotion.

## Acceptance checks written before the correction

1. On root's committed candidate, inspect the blank meaning field in Light/Dark
   at Default (`large`) and Accessibility Medium. The existing prompt text must
   remain readable against the actual field background. Retain original PNGs;
   target at least 4.5:1 from solid glyph/background pixels in each capture.
2. Preserve the prompt string and `review-answer-field` identity. Focus, software
   keyboard, caret, editing and Submit must retain their layout and behavior.
   Blank Submit and software Return must retain the blank subject/remaining count
   without grading or advancing; dismissal/reentry must retain the existing policy.
3. The reading branch is unchanged. Root's reading/conversion/Return neighbors and
   separate Romaji accessory work must still pass; this patch owns neither the
   bridge nor Lesson callers. Account/queue/normalization logic must not change.

No Simulator/UI, compilation, network or production interaction is authorized in
this worker lane. Post-change rendered contrast and behavior remain root-owned
gates, not inferred from semantic color selection.

## Demonstrated before state

Inspected all four original PR148 keyboard PNGs in
`../review-queue-lesson-integration-2026-10-11/simulator/`. The native meaning
`TextField` uses its implicit platform placeholder color, unlike the separate
caption. Read-only Pillow sampling used original 1206×2622 pixels, not resized
tool previews. Rectangles are half-open (left,top,right,bottom), exclude the caret,
and stay within the placeholder line. Dominant solid glyph colors contain 3,531
pixels at Default and 9,146 at Accessibility Medium in each appearance.

| Original | Sample rectangle | Glyph / background RGB | Ratio |
| --- | --- | --- | --- |
| REVIEW-026-03-keyboard-light-default.png | (150,940,700,1020) | (197,197,199) / (255,255,255) | 1.7234:1 |
| REVIEW-026-04-keyboard-dark-default.png | (150,940,700,1020) | (101,101,105) / (44,44,46) | 2.4016:1 |
| REVIEW-026-06-keyboard-light-accessibility-medium.png | (150,1080,900,1190) | (197,197,199) / (255,255,255) | 1.7234:1 |
| REVIEW-026-05-keyboard-dark-accessibility-medium.png | (150,1080,900,1190) | (101,101,105) / (44,44,46) | 2.4016:1 |

Calculation: normalize channels to [0,1]; linearize with c/12.92 when c≤0.04045,
otherwise ((c+0.055)/1.055)^2.4; luminance = 0.2126R+0.7152G+0.0722B;
ratio = (lighter+0.05)/(darker+0.05). These are screenshot-based sRGB estimates,
not a color-profile-aware accessibility certification or post-change measurement.
Both appearances fall below even a conservative 3:1 target; the defect is not
inferred merely because the packet marks contrast unverified.

## Smallest source boundary and remaining proof

Use the native `TextField`'s explicit `prompt` with the existing placeholder
string and adaptive `AppTheme.primaryText(for: colorScheme)`. Preserve its title,
answer binding, capitalization/autocorrection/focus modifiers, font, dimensions,
background and parent submit handler. Do not change the caption, reading field,
answer semantics, normalization, grading, queue, shared theme or registry.

No new unit test is proposed: a private SwiftUI prompt/source assertion would not
prove rendered color. Before evidence is the original four captures and pixel
measurement. Cheap after-checks are scoped diff and whitespace review; native
compilation, four-mode contrast, keyboard/Return and neighboring regression gates
remain pending. Existing PR148 results stay historical evidence for its source.

## Technical Analysis

Problem: the implicit meaning-field placeholder renders at about 1.72:1 in Light
and 2.40:1 in Dark in the retained four-mode captures.
Solution: style only the native meaning prompt with the app's existing adaptive
primary-text role, retaining all input and queue behavior.
