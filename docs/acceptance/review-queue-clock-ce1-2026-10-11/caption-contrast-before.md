# Review failed-queue caption: bounded pixel review

Reviewed October 12, 2026. Read-only source and original-image inspection only;
no Simulator, Helium, build, test, live request or source modification.

## Actionable finding

**Light Default status caption fails normal-text contrast.**
`ReviewSessionView.swift:242–244` renders the active recovery explanation using
`.font(.subheadline)` and `.foregroundStyle(.secondary)`. The original capture
paints “Rate limit window cleared. Retry now.” at **3.438877:1** against its card.
WCAG 2.x SC 1.4.3 uses **4.5:1** for normal text; this regular Default subheadline
is not large text. The message is meaningful status information, not an inactive
control or decorative text, so a disabled-control exception does not apply.

Smallest correction direction: give only this failed-queue message an adaptive
foreground that reaches 4.5:1 on both actual card backgrounds, then check fresh
Light/Dark paint. Do not change the message, timer, retry admission or hierarchy.
Dark Default already passes. No fix was made by this reviewer.

## Exact source and images

Root source tree:
`/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/review-queue-clock-main-20261011`

- Inspected HEAD: `f7e9f38eeb70f34e8c25ea2316f5ca7916919cbc`.
- Source: `apps/ios/WaniKani/FeaturesApp/Reviews/Views/ReviewSessionView.swift`.
- Source blob: `15163254267e7319496921b8c723da1679715b54`; no working diff in that file.
- `.failed`: lines 237–253; status text 242–244; Retry/load guards 245–252.
- Shared `AppCard` is a padded vertical stack with 10-point spacing and adaptive
  card background (`SharedApp/AppComponents.swift:173–196`).

Original PNGs under root
`docs/acceptance/review-queue-clock-ce1-2026-10-11/simulator/`:

| Capture | SHA256 |
| --- | --- |
| `REVIEW-030-12-expired-cooldown-light-default.png` | `8c51876f92786ce6c456b49e11c80ad17bc89384a370b480cb84be440b43bb21` |
| `REVIEW-030-13-expired-cooldown-dark-default.png` | `79219f911021ee2372d39bf411f5b16afca0c492e37a01a6b6e123d238737a51` |

Both originals are 1206×2622 and include an sRGB chunk. Root supplied their current
source identity; this review did not independently inspect the installed binary.
Images were neither edited nor re-encoded. Measurements use original pixels,
not the tool's reduced display preview.

## Measurements

Coordinates are zero-based original-image pixels, origin top left. Each listed
sample is the center of a uniform 3×3 patch, excluding antialiased glyph edges.
The caption region `(90,890)–(920,945)` contains 4,584 exact interior foreground
pixels in each image, not merely one isolated sample.

| Paint | Foreground / sample | Background / sample | Ratio | Normal-text result |
| --- | --- | --- | --- | --- |
| Light status | `#8A8A8E`, (206,902) | `#FFFFFF`, (91,891) | 3.438877:1 | Fail |
| Dark status | `#9C9CA5`, (206,902) | `#26262E`, (91,891) | 5.512283:1 | Pass |
| Retry, both | `#000000`, (545,1032) | `#FF00AB`, (111,981) | 5.840055:1 | Pass |
| Light failure heading | `#000000`, (542,812) | `#FFFFFF`, (91,801) | 21:1 | Pass |
| Dark failure heading | `#FFFFFF`, (542,812) | `#26262E`, (91,801) | 15.009537:1 | Pass |

Method: Pillow read-only RGB inspection and exact-color frequency counts.
For each normalized sRGB channel c, use c/12.92 if c≤0.04045, otherwise
((c+0.055)/1.055)^2.4. Relative luminance is 0.2126R+0.7152G+0.0722B;
contrast is (lighter+0.05)/(darker+0.05). No screenshot color enhancement,
resizing, cropping export or inferred source-token color was used.

## Recovery hierarchy and retained reference

Both provided states visibly present the Reviews/Session header, then a single
card with “Unable to start reviews”, the elapsed-cooldown status, and a large
explicit Retry action. All three are fully painted, separated, and unclipped in
these two portrait Default captures. Tabs remain separate below. This is a
bounded visual observation, not proof of touch delivery or actual Retry behavior.

The retained official publisher image
`docs/acceptance/review-queue-main-integration-2026-10-10/website/REVIEW-026-official-radical-empty.jpg`
was visually inspected. It shows an active radical quiz: glyph, Radical Name,
Your Response/submit arrow, lower tools. It contains no failed-queue or cooldown
state; it cannot establish recovery-layout equivalence or an official error-copy
requirement. Its retained comparison records read-only official rate-limit API
documentation, which is a request contract, not observed transient website UI.
The current packet's fresh guide attempt remained blank, per `comparison.md`;
this review does not convert the older illustration into a fresh observation.

## Limits / Technical Analysis

Problem: Light Default's active failed-queue caption has insufficient rendered
contrast. Solution proposed: a narrowly scoped, adaptive foreground correction;
no implementation or acceptance promotion here. No additional recovery hierarchy
defect is visible in these two captures. Accessibility Medium, spoken VoiceOver,
touch targets, countdown-disabled paint, live/provider error behavior and full
Review parity remain outside this pixel review. Parent-reported native passes
and manual journeys are not independent manual credit for this reviewer.
