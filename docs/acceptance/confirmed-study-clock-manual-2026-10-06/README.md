# Confirmed study clock — bounded manual audit

October 6, 2026, 19:03–19:20 UTC. Product `e1c42339d0907682a23007f33d6cc2f1581d20a0`. This is a partial parity audit, not a completion claim. The two guarded accounts retained their confirmed lesson/review counts and fixed-clock dates. Search dismissal survived relaunch. **Progress retained stale pre-study data on reentry until its own Refresh was tapped.**

## Provenance and safety

- Device: `6477733E-EFE8-47A0-B003-E122FE2F4E22`, WaniKani Review Count QA 20261006, iPhone 17, iOS 26.0.1 / build 23A8464, portrait.
- Root supplied a successful committed Debug build (exit 0, complete empty quiet log read by root). QA performed no build or automated test run.
- Installed `WaniKani.debug.dylib` independently checked: `c222e4cf43e6657cd0ac075fc2d6cea945c67764832ced6c3bf6dcc4f5757ef1`.
- Fresh namespaces: **H** = `confirmed-study-clock-high-manual-20261006`, scenario `highWorkload`; **A** = `confirmed-study-clock-active-manual-20261006`, scenario `activeMidLevel`. Old namespaces and the prior 185 product evidence were not reinterpreted or cleared. No device reset, host-clock change, persistence editing or safety override.
- Exactly one lesson and one review accepted per namespace: H subject 8000 and 1000; A lesson assignment 42 / subject 100 Ground and review assignment/subject 10 Part. H successor 1001 and A successor 屋 remained ungraded. No notes, synonyms, settings or other account records edited.
- Every launch had actual process arguments and only the three allowlisted environment values inspected before UI interaction: `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, exact `WANIKANI_UI_TEST_RUN_ID`. No other environment fields were emitted.
- Only public knowledge-guide pages were selected in Helium. No owner tab, live study session, account page or Beggar URL opened in this audit. No live account mutation, token access or credential exposure occurred in these actions. All durable images are local fixture screens.

| PID | Namespace / text argument | Purpose |
| --- | --- | --- |
|89182|H / `UICTContentSizeCategoryL`|Fresh Light/Default baseline|
|89624|H / `UICTContentSizeCategoryL`|Interrupted single-lesson study restoration; two accepted items|
|91246|H / `UICTContentSizeCategoryAccessibilityM`|Dark/Accessibility Medium count, stage and date restoration|
|92010|A / `UICTContentSizeCategoryL`|Fresh Dark/Default baseline, two accepted items, stale Progress and Search Done|
|93526|A / `UICTContentSizeCategoryL`|Done/relaunch; explicit Search reopening, detail Back and swipe dismissal|
|93831|A / `UICTContentSizeCategoryAccessibilityM`|Swipe/relaunch, retained totals, large-text activity and Days Studied|

Common argv: `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario <scenario> -UIPreferredContentSizeCategoryName <category>`. Application ID `com.angansamadder.wanikani`. The fixed study clock is January 15, 2025; audit times and the Simulator status bar remain October 6, 2026. No live timing or official SRS interval is inferred.

## Manual interaction log

The steps below are human-directed Computer Use / dedicated Simulator taps and swipes, not XCUITest. Screenshot references use the manifest below. All rows use the product, device and guards above. Minute ranges are observation times; capture seconds are recorded separately.

| Entry / IDs | UTC / fixture / appearance | Steps and expected behavior | Observed result / evidence |
| --- | --- | --- | --- |
|M1 — TODAY-001/003/007/009/010, PROGRESS-005/013/017|19:04 H Light/Default|Open Today, then View item spread details. Check recommended versus full lesson availability, due/future scope, SRS totals, activity and sync.|15 recommended / 80 Advanced / 200 reviews; 40 future at 12 PM, total 240; level 1, 320 radicals, zero kanji wording correctly says no kanji in current-level data. Progress Apprentice 240, other four categories zero, completed 18, Days Studied 2, sync Jan 15 10:55 AM. P1. Baseline pass within scope.|
|M2 — LESSON-001/002/015/018/023/025/026|19:05–06 H Light/Default|Today’s Lessons → Advanced Lesson Picker → only Fixture 8000 → Batch, Please. Terminate and relaunch, reenter Today’s Lessons. Start Quiz → enter `Fixture 8000` → Submit → inspect feedback → Continue once.|Picker 1 of 80; restored Study 1/1 after relaunch (startup itself returns Today). Correct feedback, then session complete 1/1. Today 14 recommended / 79 Advanced / 200 reviews; Progress Apprentice 241, completed 18 and Days 2. P2. Selection/restoration/one acceptance pass. No manual uniqueness claim for all 80 rows.|
|M3 — REVIEW-001/003/010/015/020/021/023, TODAY-003/010/012/016|19:06–08 H Light/Default|Today → Reviews; confirm 1000 Radical Meaning → `Fixture 1000` → Submit → Next once. Leave 1001 empty. Return Today, tap Refresh.|200 questions became 199; next subject 1001 ungraded. Today 14/79/199, completed 19 versus yesterday 14, 40 future retained with 239 eventual total. Refresh stable. P3. One confirmed review pass; no 200-item completion claim.|
|M4 — PROGRESS-005/018, SUBJECT-013/034, REVIEW-023|19:08–10 H Dark/AX Medium|Relaunch H at AX Medium. Today → Item Spread → Graph. Settings → Search `Fixture 8000` → result → Progress; Back, search `Fixture 1000` → result → Progress.|14/79/199 retained. Apprentice 241; graph I=1, II=239, III=1, remaining stages zero. Core sync still Jan 15 10:55 AM, Days 2. Full 8000 detail: Radical, Apprentice 1, unlocked and lesson-start Jan 15 2025 11 AM. 1000: Radical, Apprentice 3, unlocked Jan 13, lesson-start Jan 14 at 11 AM. P4–P6. Readable wrapped dates. Review action timestamp itself is not exposed here; its old lesson-start date is not the new review date.|
|M5 — TODAY-001/003/007/009/019/020, PROGRESS-001/003/005|19:10–11 A Dark/Default|Fresh A launch, inspect Today then Item Spread before any study.|Level 4, 3 lessons, 12 due, 4 due Apprentice. Forecast +3 at noon (2 Apprentice), +2 at 2 PM, +3 at 5 PM; five-day total 26. SRS 10/12/3/1/0 with R/K/V breakdown 6/4/0, 4/8/0, 3/0/0, 1/0/0, 0/0/0. P7. Due Apprentice and all Apprentice correctly represent different scopes. Hidden 51-subject/29-assignment totals not manually verified.|
|M6 — LESSON-015/018/023, SUBJECT-034, TODAY-001|19:11–12 A Dark/Default|Today’s Lessons → verify Ground → picker → only Ground → Batch → Start Quiz → Ground → Submit → Continue.|Picker lists Ground radical, School kanji and School vocabulary; 1 of 3 selected. Correct feedback and 1/1 completion; Today 2 lessons/12 reviews. No other lesson accepted. Later search identifies Ground as subject 100.|
|M7 — REVIEW-003/004/010/015/020/023|19:12–13 A Dark/Default|Reviews → verify 部 Kanji Meaning → `Part` → Submit → Next → same 部 Kanji Reading → type `bu` → Submit → Next once.|24→23→22 questions. `bu` rendered **ブ**, accepted with Correct feedback (P8); this records fixture kana normalization, not an official input-policy claim. Next 屋 left ungraded. Today 2/11, due Apprentice 3, completed 19.|
|M8 — PROGRESS-005/014, TODAY-016|19:13–14 A Dark/Default|After M7 return Today, tap Today Refresh, then View item spread details. Expect confirmed account values without stale baseline. Capture, then tap Refresh Progress once.|**FAIL on reentry:** Progress still Apprentice 10 / completed 18 from the M5 baseline visit, while Today had 2/11/completed19. P9. Explicit Refresh Progress changes to Apprentice 11 (7R/4K), completed19; other SRS categories 12/3/1/0. P10. Root notified immediately; no further acceptance. Refresh recovery passes; reentry remains partial.|
|M9 — SUBJECT-006/013/034|19:14–15 A Dark/Default|Settings → Search Ground → result100 → Progress; Back → search Part → select result10, not similarly named302/306 → Progress.|Ground Apprentice1 with unlocked/lesson-start Jan15 11 AM; Part Kanji Apprentice3 with Jan13 unlock/Jan14 lesson-start. P11–P12. No fake passed/next-review value inferred. Part readings AX still contains `ぶ, へ, None`; this known defect is not fixed by clock work. Ground lesson showed fixture note/synonym, while full detail offers an empty study-material prompt—reader consistency remains open.|
|M10 — SUBJECT-006/042|19:15–16 A Dark/Default|Back → query `room` → Search → one result → Done. Verify Settings/no sheet, terminate/relaunch identically.|Startup Today, 2/11 retained, **no Search sheet**. P13. Done dismissal persistence passes.|
|M11 — SUBJECT-006/042|19:16–17 A Dark/Default|Settings → explicitly reopen Search → Room result → detail → Back. Swipe sheet from top downward; verify Settings. Terminate/relaunch at Dark/AX Medium.|Explicit reopen retained `room` and one Room result; Back returned to Search (P14). Swipe dismissed; relaunch displayed Today/no sheet, retained 2/11 (P15). Both dismissal mechanisms pass. Root-tab restoration to Settings is not claimed: startup returned Today.|
|M12 — PROGRESS-005/013/014/017, TODAY-003|19:17–19 A Dark/AX Medium|After M11 relaunch open Item Spread; scroll to Days Studied, then manually swipe upward to Review Activity. Inspect Features and I/O menus for supported VoiceOver path, dismiss menus without settings changes.|Apprentice11, completed19, Days2, sync Jan15 10:55 AM survive process reconstruction. P16 shows Days2; activity19 also observed through actual screenshot/AX. Labels/digits readable; Automatic menu label wraps awkwardly. Features/I/O expose no VoiceOver control; no audible observation, so spoken VoiceOver unverified.|

## Website Computer Use and comparison

All observations used the existing **Helium public knowledge tab**, read-only. No browser settings changed. The native Computer Use API supplied inline screenshots but no documented durable screenshot export; the allowed substitute is this URL/time/structure record. No screenshot was downloaded or saved through an unsupported workaround.

| Ref | UTC / URL | Rendered observations and comparison |
| --- | --- | --- |
|W1|19:03 and 19:19, [Item Spread](https://knowledge.wanikani.com/widgets/item-spread/)|Cyan guide header, white article; Table aggregates five named categories and R/K/V totals. Graph shows eight stages as stacked blue radical/pink kanji/purple vocabulary bars, numeric scale, global Details at top right, no Burned. Table illustration shows compact type counts and article explains row disclosure when space is limited. Native preserves totals and category/stage separation; it uses an iPhone segmented control, vertical list of stage bars and per-stage details, with full type names at AX Medium. **Terminology difference remains:** guide graph labels Guru V/VI, native Guru I/II (stage IDs5/6). No exact terminology parity claim.|
|W2|19:03–04 and 19:19, [Reviews widget](https://knowledge.wanikani.com/widgets/reviews/)|White article illustrates Reviews15 and Start Reviews, then Priority Reviews with total15 and Apprentice8 badges. Text distinguishes all available reviews from available Apprentice items. Native Today’s separate lesson/review cards and forecast priority text preserve these two scopes: active baseline12/4 versus all-Apprentice10. Native cards replace the illustrated mascot/button layout; information and action priority compared sequentially, not pixel imitation. This guide does not verify live grading, kana policy, precise assignment dates or simulator timestamp formatting.|
|W3 — website-only next-wave reference|19:20, [Extra Study](https://knowledge.wanikani.com/widgets/extra-study/)|Reached Tutorials/home → Widgets → Extra Study. Actual article and illustrations read by Page Down through all three sections. Combined widget has Recent Lessons5of10, Recent Mistakes30, Burned199of200; separate variants and Recent Mistakes flashcard/item-list/Redo Lessons shown. No native Extra Study session exercised in this slice. Detailed semantics below.|

W3 semantics for the next workstream: Extra Study is optional, uses the quiz interface and mistakes do not change regular Review progress. Closing partway retains unfinished items; finishing a category re-randomizes its items. There is no manual reset in the documented website flow. Recent Lessons/Burned counters track remaining versus total; Recent Mistakes shows the recent-mistake count. Recent Lessons includes learned items not yet Guru, **not a fixed age window**; a new lesson joins, reaching Guru removes it, and it can also be a Recent Mistake. Recent Mistakes covers the last 24 hours, but a correct regular Review removes the item earlier. Burned items no longer appear in regular Reviews; the article says resurrection returns them to Apprentice and removes them from the burned Extra Study queue. Resurrection was only read about, never performed. Changes to queue membership can occur as regular study progresses. These are observed official guidance, not native implementation or live mutation proof.

## Screenshot manifest

All 16 original PNGs are 1206×2622, fixture-only, portrait, reopened with the local image viewer before committing. UTC seconds below are file capture timestamps. P references are used by the manual log.

| Ref | UTC | File |
| --- | --- | --- |
|P1|19:04:38|[PROGRESS-005-high-baseline-light-default.png](simulator/PROGRESS-005-high-baseline-light-default.png)|
|P2|19:06:24|[LESSON-023-high-one-complete-light-default.png](simulator/LESSON-023-high-one-complete-light-default.png)|
|P3|19:08:02|[TODAY-003-high-confirmed-light-default.png](simulator/TODAY-003-high-confirmed-light-default.png)|
|P4|19:08:50|[PROGRESS-005-high-confirmed-dark-axm.png](simulator/PROGRESS-005-high-confirmed-dark-axm.png)|
|P5|19:09:53|[SUBJECT-034-high-8000-fixed-date-dark-axm.png](simulator/SUBJECT-034-high-8000-fixed-date-dark-axm.png)|
|P6|19:10:30|[SUBJECT-034-high-1000-confirmed-dark-axm.png](simulator/SUBJECT-034-high-1000-confirmed-dark-axm.png)|
|P7|19:11:06|[PROGRESS-005-active-baseline-dark-default.png](simulator/PROGRESS-005-active-baseline-dark-default.png)|
|P8|19:12:55|[REVIEW-010-active-reading-feedback-dark-default.png](simulator/REVIEW-010-active-reading-feedback-dark-default.png)|
|P9|19:13:50|[PROGRESS-014-active-stale-reentry-dark-default.png](simulator/PROGRESS-014-active-stale-reentry-dark-default.png)|
|P10|19:14:13|[PROGRESS-014-active-explicit-refresh-dark-default.png](simulator/PROGRESS-014-active-explicit-refresh-dark-default.png)|
|P11|19:15:07|[SUBJECT-034-active-ground-fixed-date-dark-default.png](simulator/SUBJECT-034-active-ground-fixed-date-dark-default.png)|
|P12|19:15:38|[SUBJECT-034-active-part-confirmed-dark-default.png](simulator/SUBJECT-034-active-part-confirmed-dark-default.png)|
|P13|19:16:34|[SUBJECT-042-done-relaunch-no-sheet-dark-default.png](simulator/SUBJECT-042-done-relaunch-no-sheet-dark-default.png)|
|P14|19:17:06|[SUBJECT-042-explicit-reopen-retains-room-dark-default.png](simulator/SUBJECT-042-explicit-reopen-retains-room-dark-default.png)|
|P15|19:17:49|[SUBJECT-042-swipe-relaunch-no-sheet-dark-axm.png](simulator/SUBJECT-042-swipe-relaunch-no-sheet-dark-axm.png)|
|P16|19:18:16|[PROGRESS-017-active-days-two-dark-axm.png](simulator/PROGRESS-017-active-days-two-dark-axm.png)|

## Limits and verdicts

- Bounded confirmed count/date persistence and Search dismissal checks: verified in these local fixture journeys. All parent inventory IDs remain partial; no inventory status changed here.
- Progress reentry freshness: **partial, open defect**. Explicit Refresh and process reconstruction read the confirmed projection; automatic reentry displayed stale baseline values.
- Full account/catalog audit: partial. The three lesson identities, two accepted active subject identities, baseline forecast counts and SRS aggregates were observed. All51 subjects, all29 assignments, every due/future identity and raw history32→33 were not exposed/checked in this journey. History total remains contract-only, not manual evidence.
- Review timestamp: new accepted review contributes to fixture Today19; full detail displays its earlier lesson-start date, not an exposed exact review-action timestamp. No claim that both detail start dates should equal Jan15.
- Appearance: three samples (Light/Default, Dark/Default, Dark/Accessibility Medium), not every state×appearance. Inspected dates and large-text count cards were readable; large-text scrolling and Back/Done/Submit controls worked. **Compact-table separation remains a PROGRESS-005/018 visual gap:** in P7/P9/P10, Vocabulary and All values crowd together as `010`, `011` or `012`, and P7 also crowds the Apprentice label against its radical count. The numeric values remain separately available in AX, but that does not make their visual grouping clear. This correction does not change the observed stale 10/18 → refreshed 11/19 transition. Keyboard input used the connected hardware path; software-keyboard occlusion/focus traversal, full orientation matrix and spoken VoiceOver are unverified. AX descriptions are not spoken VoiceOver proof.
- Known adjacent gaps retained: native GuruI/II versus illustrated GuruV/VI; Part reading `None`; Ground study material differs between lesson and full detail; Days Studied date label uses `2023 M12 12` and the AX-Medium Automatic label wraps across three lines. No product fixes made in this evidence slice.
- No automated tests were run by QA; root’s build/contract evidence is separate. These manual screenshots are not automated XCUITest evidence. No full-suite success or live website mutation verification claimed.

## Technical Analysis

**Problem:** Prior manual accounts mixed a fixed fixture forecast clock with current host mutation dates, and dismissed Search restored as a modal. This installed product repairs those bounded seams, but the already-visited Progress screen still exposes pre-study values until explicitly refreshed.

**Solution:** No product code changed here. This packet preserves fresh guarded namespace interactions, restored fixed-clock dates, repaired Search presentation behavior, the stale/recovered Progress pair and official read-only comparisons. Root owns the subsequent Progress repair and must supply a new committed product for its repeat audit.

UI lane released to root at **19:20:49 UTC**, before report authoring. Final QA device remains booted, PID93831, A/Dark/Accessibility Medium, Progress activity/Days section; no Search sheet. Helium remains on public Extra Study guidance. All namespaces preserved, no push, no live mutation.
