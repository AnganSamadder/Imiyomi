# COMMUNITY-041 — single-presenter candidate replay

Computer Use interactions, not XCUITest. Full COMMUNITY-041 remains **partial**.
All times below are UTC on 2026-10-11; screenshot times are filesystem timestamps.
Device: iPhone17, iOS26.0.1 (23A8464), owned Simulator
`67109B9F-D2FE-42FD-83E0-92AAE86306DD`, upright portrait. Default text is `large`;
larger text is `accessibility-medium`. No live write, Save or Discard occurred.

## Committed product and admission

App build08 compiled committed `e75d0329d87ca1218856a75b9760571a2bb35934` on
`feat/community-composer-integrated-20261011`, including the single Hub presenter
and narrow writable1003 Top Replies fixture. App-only build exit0; complete output
is [native-build08-complete.log](automated/native-build08-complete.log), SHA256
`cde42c80e1858d8e4ae19548e06e5f871b1cc7b5a6e361fe8ff4e822198393f5`.
Built and installed debug dylib both hash
`9a2637a55f56731cd33f36ff22c47b3c7be3dd7006030032a9fc2d941ed250d9`.
The AppIntents metadata warning is retained; no test execution is claimed.
Initial free space5.66GiB,4.37GiB after this incremental build; this does not
establish full-build/test capacity. No artifact cleanup was performed.

Owned app was normally terminated/installed, not uninstalled or erased.
Simulator relocated data container34FB1CBC to33F68CC9 while retaining the existing
namespace, navigation file and exact drafts. Guarded launch arguments:
`-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario communityLoaded`.
Each launch supplies `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1` and the
recorded run ID; PID58610's three named environment values were checked.
Strict fixture admission/deny-all remain enabled; fresh18-test contracts pending.

First namespace is the retained `community041-20261011-repeated-topic-before-01`.
New namespace is `community041-20261011-repeated-topic-after-01`, PIDs57713→58610.
Its run hash is `7c4b7426cad9439a39d4c2e38e5fd3014f9aa8841c3a16fbafe7515e88fba5b5`;
scope hash is `314ee2bc6062bb4e95eaf49be2deaea1c90dc2fe7c790a9341ce5c96964ecee1`.
Root confirmed the new scoped navigation file was absent, then added exactly
[this existing-schema seed](fixtures/repeated-topic-after-navigation.json).
No old file, account selector, schema or saved draft was overwritten.

Seeded `[1003 Top Replies,1003 All]` is controlled host input, not evidence that
the UI constructed a cycle or that seeding itself proves app persistence.
The actual Back/pop and subsequent same-namespace relaunch below exercise saving
and restoration. Topic1003 has no default related cycle. Ranking here is a
declared deterministic fixture projection, not observed live ranking.

## Manual state entries

Inventory ID for every row: COMMUNITY-041. Product SHA/device above apply to all.
Screenshot names are under `simulator/`, each begins `COMMUNITY-041-`.
Website reference: [recorded official observations](website-observation.md).
Fresh post-candidate Helium comparison remains pending at this checkpoint.

| UTC | Appearance/text; exact navigation and controls | Expected / observed result | Screenshot suffix |
| --- | --- | --- | --- |
| 18:09:37 | Light/default; install then launch retained before namespace; observe Preparing Your Data then saved Topic | Previously failing first Top frame loads, original content/edit permissions available. No Retry tap invented; automatic reload succeeded. No editor auto-presents. **PASS bounded restoration.** | `48-e75-preserved-top-restored-light-default.png` |
| 18:11:19 | Light/default; Edit Topic; focus title, append ` [e75 topic draft]`; tap Cancel; reopen Edit Topic | One visible editor closes; exact `Fixture latest topic 3 [e75 topic draft]` returns. Original title/category unchanged. **PASS bounded presentation/draft.** | `49-e75-topic-cancel-reopen-light-default.png` |
| 18:12:18 | Light/default; Cancel; accessible Edit Post1 | Exact earlier `Deterministic [spoiler]fixture[/spoiler] post.!` draft returns; original `Deterministic fixture post.` unchanged. **PASS old draft preservation.** | `50-e75-post-exact-draft-preserved-light-default.png` |
| 18:14:55 | Light/default; fresh two-frame namespace; Edit Post1 on last All frame; tap body, select `fixture`, Insert spoiler | One visible editor with correct original/draft; exact `Deterministic [spoiler]fixture[/spoiler] post.` and inner selection. No covered ancestor editor visible. **PASS bounded host/insertion.** | `51-e75-equal-frame-post-insert-light-default.png` |
| 18:15:20 | Light/default; Cancel; reopen Edit Post1 | Single editor reopens exact tagged draft; original unchanged. **PASS bounded dismissal/reopen.** | `52-e75-equal-frame-post-cancel-reopen-light-default.png` |
| 18:16:26 | Light/default; Cancel; Edit Topic; append ` [equal leaf]`; Cancel; after settled Topic, reopen | One correct topic editor restores exact draft. Immediate helper lookup during dismissal briefly had no row; root waited for rendered settled state, did not count it as product failure or use a stale index. **PASS settled reopen.** | `53-e75-equal-frame-topic-cancel-reopen-light-default.png` |
| 18:16:53 | Light/default; Cancel; tap visible Back | Earlier frame displays Top Replies, not last All filter. Saved JSON contains one1003 frame/filter topReplies, version1. No editor auto-presents. **PASS independent frame filter/pop.** | `54-e75-equal-frame-pop-first-top-light-default.png` |
| 18:17:22 | Light/default; terminate/relaunch same after namespace; inspect Top; Edit Post1 | Top remains loaded with no automatic editor; explicit Edit restores exact tagged draft. **PASS real interruption/restoration.** | `55-e75-first-top-relaunch-post-draft-light-default.png` |
| 18:19:25 | Dark/default; same editor; tap body, place caret after `post.`, type ` D`; actual native Done; Cancel/reopen | Body becomes `Deterministic [spoiler]fixture[/spoiler] post. D`; Done removes accessory; reopen keeps exact draft. Contrast/labels readable. **PASS bounded Dark controls.** | `56-e75-post-cancel-reopen-dark-default.png` |
| 18:20:45 | Dark/Accessibility Medium; tap body, caret after `post. D`, type ` A`; native Done | Draft exact `...post. D A`; title/Cancel/Save readable. **FAIL visual:** Discard glyphs overlap final guidance line. No complete-mode pass. | `57-e75-dark-axm-discard-overlaps-guidance.png` |
| 18:20:58 | Light/Accessibility Medium; change appearance, inspect same typed/dismissed editor | Same guidance/Discard collision reproduced. **FAIL visual.** No native adaptation excuse. | `58-e75-light-axm-discard-overlaps-guidance.png` |

## Accessibility, gesture and remaining gates

Actual AX controls expose body label/value/hint, Insert spoiler button and
instructions. Original/Draft are separate groups. Title/body typing, selected
text insertion, native Done and visible Cancel/Back were exercised. AX activation
can bring the relevant row into view; this is not proof of every finger scroll.
Two wheel/outer-drag attempts initially changed no viewport; one downward editor
drag changed no sheet state. Later AX activation brought post rows into view.
Do not credit successful finger scrolling or swipe dismissal from these attempts.
Representative spoken VoiceOver remains blocked by the previously recorded
Simulator availability limit; no approved exclusion. Full orientation contract
remains unresolved. Current screenshot inspection is not a spoken audit.

Both larger-text collision captures are retained as failing-before evidence.
Follow-up: bounded opaque-footer repair, committed native build, same-store
manual comparison in Light/Dark Default/Accessibility Medium. Pending-dismiss,
Reply/New Topic/link neighbors and final read-only Helium comparison also remain
required for current presenter acceptance. Historical checks21–44 remain pinned
to2f715f0c; they are not silently recertified for e75.
