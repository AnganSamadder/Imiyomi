# COMMUNITY-041 — committed color correction replay

Computer Use interactions, not XCUITest. Full COMMUNITY-041 remains **partial**.
Times are screenshot-file mtimes UTC on 2026-10-11, not action-event timestamps.
Device: owned iPhone17 Simulator `67109B9F-D2FE-42FD-83E0-92AAE86306DD`,
iOS26.0.1 (23A8464), upright. Text: `large` or `accessibility-medium`.
References: [official rendered guidance](website-observation.md),
[independent correction review](color-correction-runtime-review.md).

## Committed build and admission

Product `5d1fca06e4993e943e9507fce6b898cdefafca21`, branch
`feat/community-composer-integrated-20261011`. App-only build10 exited0;
complete quiet output [native-build10-complete.log](automated/native-build10-complete.log)
is zero bytes, SHA256
`e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`.
The completed process exit, not the empty file alone, establishes build success.
Built and installed debug dylib both hash
`73b6c03a5575e5c6317c0ffa26ed7db48b7683c84073f4c2cdc9d44c798e9f82`.
No automated test result is claimed by build10.

Normal install moved data4464811E toB29D650B, preserving scoped files/drafts.
No erase/uninstall/reset/cleanup. Ordinary run `community041-20261011-repeated-topic-after-01`,
PIDs66087 and67894. Pending run `community041-20261011-presenter-pending-after-01`,
PID66626 with `-FixtureCommunityEditHoldFirstRequest`, then67330 without that hold
override. Every launch used `-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario communityLoaded`; named process guards were verified:
`WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, exact run ID.
Hold admission is diagnostic, not ordinary canonical admission. Removing hold
does not remove fixture/network guards or reset data. Save/Retry/Reconcile reach
isolated local recorders only; no live write.

## Manual entries

Inventory ID for every row: COMMUNITY-041; product/device above apply.
Screenshots under `simulator/`, prefix `COMMUNITY-041-`. Results are bounded.

| UTC | Appearance/text; actual navigation and controls | Expected / observed result | Screenshot suffix |
| --- | --- | --- | --- |
| 18:45:12 | Dark/default; ordinary Topic1003 → Post1 Edit; Discard once; dismiss popup outside without confirming | Exact tagged `...post. D A` stays. Footer readable. System confirmation contrast remains a separate audit. **PASS footer/confirmation boundary only.** | `73-5d1-dark-default-discard-contrast.png` |
| 18:45:35 | Light/default; focus body, select `D A`, Insert; native Cmd+Z; Done | One Undo removes only new wrapper; earlier fixture wrapper/raw whitespace remain. Done dismisses accessory. **PASS insertion/Undo/Done.** | `74-5d1-light-default-insert-undo-done.png` |
| 18:45:50 | Light/AXM; activate guidance AX row | Full guidance above opaque footer, label readable. **PASS separation/contrast; AX reachability only.** | `75-5d1-light-axm-guidance-contrast.png` |
| 18:46:17 | Dark/AXM; inspect after appearance change | Same full guidance/clear footer. **PASS separation/contrast.** | `76-5d1-dark-axm-guidance-contrast.png` |
| 18:46:46 | Dark/default; actual relaunch pending namespace with hold; explicit Post1 Edit | Exact frozen `Deterministic fixture post.!`, no automatic submit; corrected Reconcile, disabled Save/Insert. **PASS restoration/default contrast.** | `77-5d1-dark-default-reconcile-contrast.png` |
| 18:46:55 | Light/default; inspect same ambiguity state | Complete message/Reconcile readable. **PASS measured default contrast.** | `78-5d1-light-default-reconcile-contrast.png` |
| 18:47:42 | Light/AXM; actual Reconcile; wheel scroll on recovery card and upward touch drag | Local lookup returns not accepted; exact frozen draft retained. Retry in AX but label below viewport; neither gesture changes viewport. **PASS transition; UNVERIFIED large-text touch reachability/contrast.** | `79-5d1-light-axm-retry-below-viewport.png` |
| 18:47:56 | Dark/AXM; inspect same retry state | Full status readable; Retry still below viewport. **UNVERIFIED full recovery reachability/contrast.** | `80-5d1-dark-axm-retry-below-viewport.png` |
| 18:48:08 | Dark/default; reduce text size, inspect | Complete Retry visible, frozen draft/Discard retained. **PASS default measured recovery contrast.** | `81-5d1-dark-default-frozen-retry-contrast.png` |
| 18:48:29 | Dark/default; actual Retry | Held pending again, not success: hold-first applies to each new recorder/process. Controls frozen. **PASS held transition; no completion credited.** | `82-5d1-local-retry-held-again.png` |
| 18:49:17 | Dark/default; terminate/relaunch same namespace, omit hold only; Edit1 → Reconcile → Retry | Local not-accepted lookup then exact retry reaches fixture acceptance. Draft clears, Done enabled/Save disabled. **PASS local completion, not live/server acceptance.** | `83-5d1-local-reconcile-retry-accepted.png` |
| 18:49:37 | Dark/default; Done → Topic | Local saved receipt. Reader still shows original `Deterministic fixture post.`. **PASS local receipt; edited-content readback remains partial.** | `84-5d1-local-edit-receipt-original-retained.png` |
| 18:51:20 | Dark/default; ordinary namespace relaunch; explicit Edit Topic | Exact `Fixture latest topic 3 [equal leaf] A L`, unchanged original/category, one editor. **PASS preserved draft/footer.** | `85-5d1-topic-draft-dark-default.png` |
| 18:51:56 | Dark/default; Cancel edit → Topic Done → Today → Settings tab → Community | Topic restores, no automatic editor. No setting/live preference changed. **PASS non-topic departure/reentry.** | `86-5d1-settings-return-no-auto-editor.png` |
| 18:52:10 | Dark/default; explicit Edit Topic after reentry | Correct exact title/category returns in one editor. **PASS explicit ownership.** | `87-5d1-settings-return-explicit-draft.png` |

Recorder source confirms requestCount starts0 per instance and hold precedes
acceptance/persistence. Retry being held in a new process is the configured
diagnostic behavior, not successful submission. Exact request identities/counts
require focused contracts, not screenshots.

## Comparison and remaining audit

Post-correction Helium Computer Use re-read public topic76043 around18:50UTC:
Log In, expanded spoiler instructions, distinct cog options Hide Details/Blur
Spoiler, replaceable hidden text/summary, collapsed Example and blurred sample.
Native73–76 use direct selection wrapping and an adjacent Insert spoiler instead
of cog/placeholder replacement. Concealment semantics match; authenticated editor
selection/Undo/IME and mobile layout remain unobserved. Done is a keyboard action,
not submission. Opaque footer preserves information/action priority. Transient
failure/reconcile/held states are fixture-verified only.

Measured current pairs: Discard Light5.249:1/Dark6.607:1; default Reconcile both
appearances and Dark Retry7.244:1. Old overlap/contrast failures remain retained.
No pass for popup/system destructive-red contrast, larger-text recovery touch
reachability, spoken VoiceOver, swipe dismissal, complete orientation,
edited-content readback, full formatting/details or authenticated integration.
No approved exclusion/whole-ID promotion. Focused18 native contracts started
after this manual replay with a fresh test-only namespace; result recorded
separately, never inferred here.

## Technical Analysis

- Problem: destructive/recovery colors failed actual contrast after overlap repair.
- Solution: local foreground/tint now render measured passing pairs without
  changing state/actions; remaining manual/live-comparison limits stay explicit.
