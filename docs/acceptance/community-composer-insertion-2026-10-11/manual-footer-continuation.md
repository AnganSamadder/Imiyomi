# COMMUNITY-041 — opaque-footer replay and contrast failure

Computer Use interactions, not XCUITest. Full COMMUNITY-041 remains **partial**.
All times are UTC on 2026-10-11. Device: owned iPhone17 Simulator
`67109B9F-D2FE-42FD-83E0-92AAE86306DD`, iOS26.0.1 (23A8464), upright portrait.
Default text is `large`; larger text is `accessibility-medium`.
Website reference: [official rendered observations](website-observation.md).

## Installed committed product

Build09 compiled committed `55fdba75298b39a27c006ac4531854ab6a375545` on
`feat/community-composer-integrated-20261011`, including the opaque editing footer.
The incremental app-only StrictFixtureAudit build exited0. Its complete quiet
output is [native-build09-complete.log](automated/native-build09-complete.log):
zero bytes, SHA256
`e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`.
An empty log alone is not a pass; the completed build process supplied exit0.
Built and installed debug dylib both hash
`8b6070f639cd7ef553afc1ae93e0c9398c2f90384cd9fa7c5317a110c7989451`.
No automated tests ran in this build. Focused18 registration is committed in
`3b315610`; execution remains pending.

Normal reinstall relocated data33F68CC9 to4464811E and preserved scoped files and
drafts. No uninstall, reset or artifact cleanup occurred. Ordinary namespace:
`community041-20261011-repeated-topic-after-01`, PIDs60845 then64134.
Arguments: `-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario communityLoaded`. Each owned launch's named guards were
checked: `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, exact run ID.
Only synthetic local drafts were entered. No live account/network write occurred.

## Manual entries

Inventory ID for each row: COMMUNITY-041; committed product/device above apply.
Each screenshot is under `simulator/` with prefix `COMMUNITY-041-`.

| UTC | Appearance/text; actual navigation and controls | Expected / observed result | Screenshot suffix |
| --- | --- | --- | --- |
| 18:26:22 | Light/AXM; reopen retained post; activate guidance AX row; native Done | Complete guidance is readable above the opaque footer. AX activation reached it; this is not finger-scroll proof. **PASS separation; contrast later FAIL.** | `59-55fd-light-axm-guidance-footer-separated.png` |
| 18:26:35 | Light/AXM; tap Discard Draft once; dismiss confirmation without confirming | Confirmation explains original unchanged/local removal; exact draft remains. No discard occurred. **PASS confirmation boundary only.** | `60-55fd-light-axm-discard-confirmation-only.png` |
| 18:27:28 | Dark/AXM; activate full guidance; native Done; inspect footer | Full guidance separated; no overlap. **PASS separation; contrast later FAIL.** | `61-55fd-dark-axm-guidance-footer-separated.png` |
| 18:28:37 | Dark/AXM; Cancel post; Edit Topic; focus title, append ` A`; Done; open category and select unchanged Japanese Language | Exact full title retained; category control remains reachable. Unfocused single-line title clips visually, but focused horizontal editing and AX expose full value. **PASS bounded editing, not all truncation.** | `62-55fd-topic-category-dark-axm.png` |
| 18:29:08 | Light/AXM; focus same title, append ` L`; native Done | Exact `Fixture latest topic 3 [equal leaf] A L`; original/category unchanged. **PASS bounded field/Done.** | `63-55fd-topic-done-light-axm.png` |
| 18:29:37 | Light/default; Cancel then reopen Topic | Full retained title visible, one editor. **PASS ownership/restoration; footer contrast FAIL.** | `64-55fd-topic-cancel-reopen-light-default.png` |
| 18:30:31 | Light/default; Cancel; Edit Post1; focus body, select `D A`, Insert; native Cmd+Z; Done | One Undo removes only new wrapper, retaining `Deterministic [spoiler]fixture[/spoiler] post. D A`. Original unchanged. **PASS insertion/Undo; footer contrast FAIL.** | `65-55fd-post-insert-undo-done-light-default.png` |
| 18:31:01 | Dark/default; Cancel and reopen Post1 | Exact retained draft, one visible editor. **PASS restoration; footer contrast FAIL.** | `66-55fd-post-cancel-reopen-dark-default.png` |
| 18:34:27 | Dark/default; Cancel; explicit Edit Topic; inspect reopened original/draft | Exact full title/category; no ancestor editor visible. **PASS bounded topic ownership.** | `67-55fd-topic-cancel-reopen-dark-default.png` |
| 18:36:28 | Fresh pending namespace; Topic1003 → Edit Post1; focus after `post.`, type `!`; Done; local fixture Save held; attempt body `UNEXPECTED`, Insert and Cancel | Body remains `Deterministic fixture post.!`; Original unchanged. Insert/Cancel/Save disabled; editor stays open. Tapping locked body can show Done accessory but accepts no text. **PASS pending guard.** | `68-55fd-pending-input-cancel-denied.png` |
| 18:36:50 | Actually terminate/relaunch same pending namespace; restored Topic → explicit Edit Post1 | Exact frozen body; Reconcile Edit Result, no automatic editor/submission. Cancel allowed outside active pending state; Save/Insert disabled. **PASS frozen restoration; recovery-button contrast FAIL.** | `69-55fd-pending-relaunch-frozen-reconcile.png` |
| 18:37:38 | Return ordinary namespace; Topic → Reply1; type `Neighbor reply draft`; Done; Cancel/reopen | Exact unsent reply returns; no editing presenter competes. **PASS bounded neighbor.** | `70-55fd-neighbor-reply-cancel-reopen.png` |
| 18:38:12 | Cancel Reply; Copy Topic Link | Explicit local-fixture result says topic link recorded, system clipboard unchanged. No system share or external navigation. **PASS local neighbor, not production clipboard proof.** | `71-55fd-neighbor-link-local-only.png` |
| 18:39:01 | Back to Hub; New Topic; title `Neighbor topic draft`; Return; observe body caret; type `Neighbor body after Next`; Done; Cancel/reopen | Exact title/body retained, one composer, no Create. First same-call typing immediately after Return was not retained; after observing body focus, typing worked without a rescue tap. Do not credit that first attempt or zero-delay input. **PASS settled focus/draft neighbor.** | `72-55fd-neighbor-new-topic-cancel-reopen.png` |

Pending namespace: `community041-20261011-presenter-pending-after-01`, PIDs63593→63844.
Ordinary guards plus `-FixtureCommunityEditHoldFirstRequest`; source recorder
construction was inspected before Save. This is diagnostic hermetic admission,
not ordinary canonical account admission. Save reaches only the held local
recorder. No production dependency/live mutation was permitted. Reconciliation
was not activated, and the frozen edit remains stored. Exact dispatch counts
require contract evidence, not screenshots. Earlier namespaces remain untouched.

## Visual failure and follow-up

Independent review measured the sRGB rendered footer foreground/background:
Light `(255,56,60)/(225,225,228)` ≈2.735:1; Dark `(255,66,69)/(52,52,58)` ≈3.602:1.
Light fails even the large-text3:1 threshold; both fail default-text4.5:1.
Capture69's enabled white Reconcile label on `(0,145,255)` measures≈3.234:1 at
default text. Disabled Cancel/Save are not reported as enabled-control failures.
These checks supersede any informal earlier impression that contrast passed.

Follow-up: explicit accessible semantic-red discard foreground and darker
recovery-button tint; commit, rebuild, then inspect actual pixels in four modes.
Source values alone cannot prove rendered contrast. Existing actions, frozen
draft gates, destructive role and confirmation must stay unchanged.

AX labels/hints/value and disabled states were inspected. Spoken VoiceOver,
successful finger scrolling/swipe dismissal, full orientation contract,
authenticated/mobile official editor and full formatting/details remain open.
No exclusions or whole-ID promotions. These controls and historical checks are
bounded evidence, not full native parity.

## Technical Analysis

- Problem: opaque footer resolves guidance overlap but default destructive text
  and recovery tint still fail measured enabled-control contrast.
- Solution: preserve the failing pixels and actual controls; apply a separate
  local color correction without changing lifecycle or submission semantics.
