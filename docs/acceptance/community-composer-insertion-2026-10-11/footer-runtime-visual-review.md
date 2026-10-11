# COMMUNITY-041 footer runtime visual QA — captures 59–70

Scope: twelve new original native PNGs in root-owned `community-composer-integrated-20261011/docs/acceptance/community-composer-insertion-2026-10-11/simulator`, attributed by root to commit `55fdba75298b39a27c006ac4531854ab6a375545`. Every original was viewed individually at original resolution (1206 × 2622). This is image-only review, not a repeat source review or an independent build/install/action witness. Captures 57/58 remain prior failing evidence; they were not re-reviewed. Captures 71/72 are outside this review.

Verdict: the depicted Light/Dark Accessibility Medium guidance/footer collision is resolved in 59/61, but current rendered controls have two actionable contrast findings. Bounded visual acceptance remains pending correction and runtime recheck. No whole-feature/parity verdict.

## Findings

1. **P2 — Discard foreground is too close to its filled background.** In `COMMUNITY-041-59-55fd-light-axm-guidance-footer-separated.png`, Light Discard solid glyph RGB `(255,56,60)` against control fill `(225,225,228)` measures **2.735:1**, below even the 3:1 large-text threshold. Default-size Light captures 64/65 show the same pair and ratio; Dark Default 66 uses glyph `(255,66,69)` against fill `(52,52,58)`, **3.602:1**, below 4.5:1 normal-text contrast. Dark AXM 61 has the same Dark pair (3.602:1). The full-width opaque footer separates guidance correctly, but does not make its label sufficiently readable. Smallest direction: local accessible semantic foreground colors while retaining destructive role, confirmation, hit area and state ownership.

2. **P2 — Enabled Reconcile recovery text is below normal-text contrast.** In `COMMUNITY-041-69-55fd-pending-relaunch-frozen-reconcile.png`, solid white Reconcile Edit Result text `(255,255,255)` against blue fill `(0,145,255)` measures **3.234:1** at Default text size. This is an enabled recovery control, not the dimmed/disabled Save or pending Cancel controls; those disabled controls are not findings. Smallest direction: a darker local recovery fill with explicit readable foreground, without changing retry/reconcile action semantics.

### Pixel method and proposed colors

The originals explicitly identify sRGB. Read-only Pillow sampling used the most frequent solid glyph and solid control-fill colors within the controls, excluding antialiased edge shades. Footer sample rectangle: `(350,2370,855,2460)`; recovery sample rectangle: `(100,2270,646,2390)`. Solid glyph/fill pixel counts: 59 and 61 each 7,299/35,376; 64 and 65 each 2,479/26,589; 66 2,479/26,583; 69 3,834/52,919. WCAG-style relative luminance uses sRGB linearization, weights 0.2126/0.7152/0.0722, and `(Llighter+0.05)/(Ldarker+0.05)`.

Root's proposed Light foreground `(0.70,0.10,0.08)` calculates to **5.261:1** against the measured Light gray fill. Proposed Dark `(1,0.65,0.63)` calculates to **6.595:1** against the measured Dark gray fill. Proposed recovery fill `(0,0.32,0.72)` with white text calculates to **7.282:1**, versus current 3.234:1. These are numerical predictions, not a runtime pass: SwiftUI foreground/tint rendering, opacity and actual fill must be remeasured in newly built pixels. Retry shares the proposed recovery-family correction but its rendered contrast was not sampled in this packet.

## What the originals establish

| Capture | Visible evidence / limit |
| --- | --- |
| 59 | Light AXM Post: all insertion-guidance lines are readable above a separate footer; no guidance/Discard collision. |
| 60 | Light AXM confirmation: full warning that original Community content is unchanged and only the local draft will be removed; visible Discard action. Presentation is shown, not a completed discard/keep interaction. |
| 61 | Dark AXM Post: full guidance and separated footer, no collision. |
| 62 | Dark AXM Topic: Japanese Language category is visible; editable title is ellipsized, so the screenshot cannot establish its full value. |
| 63 | Light AXM Topic: same category/title truncation limit; filename does not independently prove Done interaction. |
| 64 | Light Default Topic: complete fixture title and Japanese Language category; footer is visible and clear of content. |
| 65 | Light Default Post: tagged fixture draft and complete guidance are visible; no collision. Insert/undo/Done sequence requires root's action record. |
| 66 | Dark Default Post: tagged fixture draft, complete guidance and footer visible; Cancel/reopen sequence requires root's action record. |
| 67 | Dark Default Topic: complete fixture title/category and clear footer. |
| 68 | Dark Default pending Post: original and frozen-looking draft visible; complete saving status; dimmed Save/Cancel and insertion control; no Discard footer. Pixels do not prove input/cancel denial. Done accessory is visible; no software-key grid is shown. |
| 69 | Dark Default ambiguous/reconciliation Post: complete reconcile-before-retrying message, frozen-looking draft, dimmed Save, no Discard footer, enabled-looking Cancel and Reconcile button. Pixels do not prove relaunch persistence, server acceptance or network behavior. |
| 70 | Dark Default Reply neighbor: fixture topic/post, local reply draft, complete insertion guidance and local-save notice, Discard and Done separated without overlap. Cancel/reopen or clipboard invariance is not established by this image. |

No credential, token or private owner content is visible in the twelve originals; content is synthetic fixture material. Portrait-only images do not establish orientation coverage, gesture behavior, full scroll reachability, spoken VoiceOver, actual hit targets, live submission, clipboard state or interaction success. Root's authored steps are separate evidence, not inferred from filenames. Screenshot labels and root attribution do not independently establish installed-binary identity.

## Original identity ledger

All times below are file modification times in UTC, **not action/capture-event timestamps**. Every filename has prefix `COMMUNITY-041-` and suffix `.png` in the simulator directory stated above.

| Filename stem | UTC mtime on 2026-10-11 | SHA-256 |
| --- | --- | --- |
| 59-55fd-light-axm-guidance-footer-separated | 18:26:22.386627 | 924de82a93bd6536ae4aa89b3cd5bcdf0c27456e44b796dfac38d1931ee20190 |
| 60-55fd-light-axm-discard-confirmation-only | 18:26:35.581070 | 621b1df04110ec8b2ee74ba3736741f65c995ed50e6e731a1d19d02e783d3a1f |
| 61-55fd-dark-axm-guidance-footer-separated | 18:27:28.542825 | 07ac6204ca6086214d7efd20810427ae9e4146f8c78f1d22b42bac1d866c6768 |
| 62-55fd-topic-category-dark-axm | 18:28:37.251822 | be720e15b03eaba698964d234b8be4c7ea9c5a3250e6f11d268087ba77111888 |
| 63-55fd-topic-done-light-axm | 18:29:08.693906 | c37c7ed48bce25228a06503eeca3843622692952e1a4c47009cf30fed2972063 |
| 64-55fd-topic-cancel-reopen-light-default | 18:29:37.643835 | 801d7f5b0c9ea9a732c3ccb750e70f88bd0ff1da23695011686563b18fea8607 |
| 65-55fd-post-insert-undo-done-light-default | 18:30:31.273325 | f129547061897c75b5b9c132a1eb74d461b1b4808a21a2f513ad273560890f62 |
| 66-55fd-post-cancel-reopen-dark-default | 18:31:01.222402 | c4220fabb23376bdf5b04dc0066927c42436cc5452181a80ba8c8766ac548974 |
| 67-55fd-topic-cancel-reopen-dark-default | 18:34:27.781419 | 140a8c55a78b9b7cdde1e97ff14977258b83ba3914a7a419614646aec470cba6 |
| 68-55fd-pending-input-cancel-denied | 18:36:28.071486 | 7747e53c0ae92b5d05ac6257b9e829afaa816879a3861d40662137b41d75deab |
| 69-55fd-pending-relaunch-frozen-reconcile | 18:36:50.514715 | 75a4b33b5f7f87090ac4316fe9fdbcc50edfe0ba47b524df3a0e32889bc36936 |
| 70-55fd-neighbor-reply-cancel-reopen | 18:37:38.966108 | ba9370958e589983c9d0fffd62548074bf932f6f12ba61b184321371b1d925ac |

## Technical Analysis

Problem: the new opaque footer resolves the depicted AXM guidance overlap, but actual Discard and enabled Reconcile colors remain below applicable contrast thresholds.

Solution: root's bounded local foreground/recovery-fill proposals numerically clear these measured pairs. Acceptance still requires rebuilt runtime pixel checks and root's separate interaction evidence. No source, shared files, builds, UI, network, commits or publishing were changed by this review. Skill used: code-review.
