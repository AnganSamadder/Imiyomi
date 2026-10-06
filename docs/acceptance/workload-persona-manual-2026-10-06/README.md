# Workload persona: manual acceptance, October 6, 2026

**Partial.** One selected fixture lesson completed, reducing Advanced availability **80 → 79** and today's recommendation **15 → 14**. Unfinished study and accepted availability survived relaunch. Progress remained **240 Apprentice** after the lesson was accepted, including after Refresh and relaunch. Accessibility Medium split the table's `240` into `24` and `0`. Today also claimed current-level subjects would appear after synchronization while showing 320 loaded radicals. These are open defects, not accepted adaptations.

This packet proves only the bounded observations below. It does not promote any full inventory requirement. No product code or global inventory changed. The preceding [plan](plan.md) preserves the original acceptance criteria.

## Product and safety boundary

- App commit: `12d9fc78a1e11c41b5991c7bfe829002dfa5c2d7`.
- Installed debug dylib SHA-256, independently checked after installation: `b7c330c073ba1c9dd64c99dd457c1baad73ac2bf98e0e6dd3bfde994cd1612a8`.
- Device: `6477733E-EFE8-47A0-B003-E122FE2F4E22`, WaniKani Review Count QA 20261006, iPhone 17, iOS 26.0.1 (23A8464), portrait.
- Fixture namespace: `workload-persona-manual-20261006`; named scenario `highWorkload`. This is a **synthetic level-1 workload**, not a real mid-level account.
- Arguments: `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario highWorkload -UIPreferredContentSizeCategoryName CATEGORY`.
- Actual process arguments and these three allowlisted environment values were checked after every launch, before interaction: `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, `WANIKANI_UI_TEST_RUN_ID=workload-persona-manual-20261006`.
- PID 45854: fresh Light/Default (`UICTContentSizeCategoryL`); PID 46859: unfinished-study Dark/Default; PID 47859: unfinished-study Dark/Accessibility Medium (`UICTContentSizeCategoryAccessibilityM`); PID 48483: accepted-state Dark/Accessibility Medium restoration.
- No reset, single-radical selector, other namespace, other Simulator, real token, owner-account action, live submission, or push. Exactly one local fixture lesson, subject 8000, was accepted. A later Lessons-tab visit opened the next default study batch at 8001, but no second lesson was answered or accepted.
- Manual controls used Computer Use and dedicated Simulator taps/swipes. Shell installation, process checks, appearance selection, launch/termination and PNG capture supported the journey; they are not counted as manual interactions.

Root supplied an exit-0 committed Debug build and reported 11 focused methods / 12 executions passing. Those are root-attributed automated evidence, not tests executed by this QA agent. No XCUITest or new build ran in this manual slice.

## Rendered official website observations

Computer Use accessed the existing public Helium Incognito tab, read-only. No authenticated lesson/session was opened; no live Start Lessons, answer, setting, or owner-account control was used. Existing owner tabs were left untouched. Observation times below are UTC on October 6, 2026, approximate to the minute.

| Reference | URL / time | Rendered observation and comparison |
| --- | --- | --- |
| W1, before native interaction | https://knowledge.wanikani.com/widgets/level-progress/ — 17:00–17:01 | Cyan site header and white instructional article. Level 5 illustration has navigation arrows, a heading explaining Guru'd items, three horizontal categories: blue Radicals 9/27, pink Kanji 3/45, purple Vocabulary 0/134, each with See All. Green guidance says 38 more kanji are required; prose explains the 90% requirement and item breakdown. Native uses vertically stacked categories, a level picker and a separate detail destination. Ratios and category semantics are comparable, but this fixture has no kanji/vocabulary. |
| W2, pre-native interaction | https://knowledge.wanikani.com/getting-started/first-lessons/ — 17:00–17:01 | Lesson-entry illustration separates Today's Lessons 15, Start Lessons and Advanced from Reviews 87. Article explains Advanced → Lesson Picker → Select All → Start Lessons. Name/Examples study hierarchy and typed quiz answers are described. The native 15/80 distinction preserves recommendation versus full availability; its default batch is independently 5. Native picker action reads “Batch, Please,” unlike this guide's Start Lessons terminology. |
| W3, final quiz comparison | https://knowledge.wanikani.com/getting-started/first-lessons/#the-lesson-quiz — approximately 17:10 | The Lesson Quiz section shows blue Drop radical identity, Radical Name, Your Response input with a chevron action and small auxiliary icons; a second illustration contains the typed answer “drop.” Prose explains submitting and feedback. Native final quiz preserves radical identity → question type → input → submit hierarchy, with an explicit Submit button and reachable keyboard layout. Synthetic 8000 and its mnemonic cannot establish official content parity. |
| W4, final Progress comparison | https://knowledge.wanikani.com/widgets/level-progress/ — approximately 17:10–17:11 | Reopened and scrolled to the Level 5 illustration after native acceptance/restoration. Sequential comparison confirms the same categories and passed/total meaning. It does not justify stale native Apprentice counts or the synchronization message when radicals are already loaded. No authenticated level transition was exercised. |

The native Computer Use API showed website screenshots inline but did not provide a documented durable screenshot export for this surface. Therefore this packet preserves detailed written observations instead of an undocumented capture workaround. These are **public instructional illustrations**, not live account/session validation. Official transient errors, live lesson acceptance, daily quota rollover, authenticated picker behavior and website mobile viewport behavior remain unverified. The Item Spread guide was not reopened in this slice; W1/W4 support level-progress comparison, not a fresh complete SRS-table website audit.

## Manual test log

All entries use the product, device and fixture above. Times are UTC; exact PNG capture times are in the manifest below. “Pass” means only that row's bounded expectation, not full parity.

| Time / inventory IDs | Exact navigation and controls | Expected → observed / result | Evidence / website reference |
| --- | --- | --- | --- |
| 17:01–17:02 — TODAY-001/003/007/008/009, AUTH-013 | Guarded fresh launch; read Today; swipe through forecasts and level progress. | 15 recommended separately from 80 total lessons; 200 due reviews; 40 future arrivals and 240 cumulative; level 1 and 0/320 passed radicals. Observed those values. Future bucket showed 12 PM on the fixed fixture clock. Zero kanji/vocabulary are synthetic, not a real website dataset. Bounded count pass; wording defect below. | TODAY-001-initial-light-default.png; W1/W2 |
| 17:02 — PROGRESS-001/003/005/013 | Tap Progress tab (device coordinate 268,820); read Current Level, choose no new level; tap Refresh Progress; wait for Refreshing to clear; swipe to Item Spread. | Current Level 1, Level 1 current/Level 2 locked; radicals 0/320, kanji/vocabulary 0/0; Apprentice 240 radicals and 240 total, other stages 0. Refresh briefly disabled as Refreshing then retained counts. Freshness displayed Jan 15, 2025 10:55 AM: fixture time, not audit date. Initial count/refresh pass. | PROGRESS-005-initial240-light-default.png; W1; no fresh Item Spread guide comparison |
| 17:02–17:03 — LESSON-001/002/003/034 | Tap Lessons tab (200,820), opening Study 1/5 at 8000. Tap Advanced Lesson Picker. Select only 8000. Scroll to a later segment; tap Batch, Please. | Picker initially 0 of 80, Interleave on, Level 1/Radicals. AX enumerated 8000...8079; visible samples 8000...8003 then approximately 8004...8014 were ordered. Selection became 1 of 80; action opened Study 1/1 at 8000. Pass for single selection and sampled ordering; no claim all 80 subjects were manually examined. Interleave/Select All were observed, not toggled. | LESSON-034-one-of80-picker-light-default.png; W2 |
| 17:03–17:05 — LESSON-004/007/009/014/025/026 | Inspect Name, Fixture 8000 primary meaning and synthetic-only mnemonic; inspect disabled Previous Subject and Start Lesson Quiz. Switch Dark; tap Today, then terminate/relaunch same namespace, verify PID 46859 guards, tap Lessons. Scroll study content. | Leaving study did not decrement 15/80. Relaunch restored 8000 Study 1/1, not the original 5-item batch. Pass for unfinished-study restoration. No Examples section for this synthetic item; no official Examples/content parity inferred. Account metadata itself was not surfaced in these controls. | LESSON-026-study-restored-dark-default.png; W2 |
| 17:05–17:06 — LESSON-015/016/018/022/029/030 | Terminate/relaunch same namespace with Accessibility Medium, verify PID 47859; tap Start Lesson Quiz. Focus field, type `Fixture 8000`, show keyboard with Cmd+K, tap Submit. | Subject 1/1 and Radical Name appeared. Input retained typed answer; Submit remained above keyboard. Correct feedback announced in AX “Correct. Your answer was accepted.” Field disabled and Continue/View Meaning Details became available. Pass for this correct radical-name interaction and keyboard reachability. No spoken VoiceOver result. | LESSON-029-quiz-keyboard-dark-axm.png; W3 |
| 17:06 — LESSON-023 | Tap Continue once after correct feedback. | Lessons 1/1, Lesson session complete, all queued lessons finished. Tabs remained available; no additional destination action was tested on this completion screen. One fixture acceptance only. Bounded pass. | LESSON-023-one-complete-dark-axm.png; W3 |
| 17:06–17:07 — TODAY-001/003/007, PROGRESS-005/013 | Tap Today; inspect recommendation/full availability; Refresh. Tap Progress; Refresh Progress; swipe to Item Spread. | Today became 14 recommended/79 Advanced; Reviews stayed 200, original future40/cumulative240 retained. Progress stayed Apprentice240 rather than reflecting newly started lesson8000 as 241. Refresh retained240. **Fail: cross-feature SRS transition remains static.** At AXM the table's Radical/All values split 240 across two lines. **Fail: number readability.** No additional new-lesson forecast entry was established. | PROGRESS-005-postaccept-static240-wrap-dark-axm.png; W4 for level semantics only |
| 17:08–17:09 — LESSON-001/025/026/034, TODAY-001/003, PROGRESS-005 | Terminate/relaunch same namespace Dark/AXM; verify PID48483; inspect Today. Tap Lessons, Advanced picker; inspect, then Cancel. | Today14/79/200 survived. Lessons opened next default Study1/5 at8001. Picker AX had0 of79, began8001, omitted accepted8000, ended8079. No second answer, acceptance or selection. Progress240 also persisted. Availability restoration pass; SRS coherence still fails. | TODAY-001-relaunch14-79-dark-axm.png; W2/W3 |
| 17:09–17:10 — TODAY-009, PROGRESS-001/003/005 | Tap Today; swipe down through forecast cards to level progress; inspect; tap Progress again. | Today shows Level1, radicals0 of320 passed alongside “Current-level subjects will appear after synchronization.” **Fail: misleading empty/sync wording for a loaded radical-only catalog.** Progress still level1/Apprentice240. Final visible native state Progress; underlying8001 study remains ungraded. | TODAY-009-zero-kanji-wording-dark-axm.png; W4 |

### Metadata and daily allowance distinctions

Displayed Current Level was 1 on Today/Progress and each sampled lesson was Level 1. Static inspection of committed `AppContainer.swift` shows fixture cached/progress display level derived from maximum subject level (lines 2114, 2137, 3875, 3897). This is **not independent verification of authenticated account-level metadata**, which remains unverified in this slice. Do not relabel the scenario as mid-level because of its original name or other fixture auth defaults.

Today's daily recommendation decreased 15→14 when availability decreased 80→79, and both persisted across relaunch. Batch size remained a separate default5; explicit one-item selection overrode it. This demonstrates consumption of one daily recommendation within this fixture day, not daily reset, timezone rollover, preference editing or the complete official quota policy.

## Appearance, accessibility and remaining blockers

| Family | Light/Default | Dark/Default | Dark/Accessibility Medium | Accessibility / verdict |
| --- | --- | --- | --- | --- |
| Today count/forecast/level | Read and scrolled | Count checked during study interruption | Post-acceptance/relaunch and level card inspected | Meaningful count labels/hints in AX; no spoken VoiceOver. Level wording defect. Partial. |
| Progress/table | Initial and Refresh | Not separately audited | Post-acceptance/relaunch and Refresh | AX counts readable but visible number wrapping fails. Partial. |
| Picker | Select one, scroll, start | Not separately audited | Post-acceptance availability inspected, Cancel | Selected count and item labels exposed in AX; no full large-text picker interaction audit. Partial. |
| Study | Initial/default5 and selected1 inspected | Exact selected1 restoration | Restoration before quiz | Name/primary meaning/mnemonic observed. Synthetic-only content; Examples unverified. Partial. |
| Quiz/correct/completion | Not separately audited | Not separately audited | Typed answer, keyboard, Submit, feedback, Continue, completion | Controls reachable; contrast visually inspected, not quantitatively measured; no spoken VoiceOver/focus-order proof. Partial. |

No full light/dark/text-size cross-product, landscape, larger device, spoken VoiceOver, invalid-answer/retry, submission-error, 80-item completion, kanji/vocabulary lesson, or production network isolation regression was executed here. Those requirements remain outside this bounded evidence. Earlier adjacent packets' Simulator menu inspection did not establish a usable audible VoiceOver path; this slice did not retry host/system accessibility changes. Live lesson submission was intentionally prohibited: **implemented and fixture-verified for the exercised local acceptance; live mutation intentionally not performed**.

## Screenshot manifest

All files are 1206×2622 Simulator PNGs in this directory; all were reopened and visually inspected as durable files before commit. No screenshot contains owner account data or credentials. Capture times below come from file metadata. Every file uses the common commit/device/namespace above and maps to its filename's inventory ID.

| File | UTC capture | Appearance / state |
| --- | --- | --- |
| [TODAY-001-initial-light-default.png](TODAY-001-initial-light-default.png) | 17:01:37 | Light/Default, fresh15/80/200 |
| [PROGRESS-005-initial240-light-default.png](PROGRESS-005-initial240-light-default.png) | 17:02:22 | Light/Default, initial240 |
| [LESSON-034-one-of80-picker-light-default.png](LESSON-034-one-of80-picker-light-default.png) | 17:03:04 | Light/Default, selected8000 |
| [LESSON-026-study-restored-dark-default.png](LESSON-026-study-restored-dark-default.png) | 17:04:41 | Dark/Default, selected1 restored |
| [LESSON-029-quiz-keyboard-dark-axm.png](LESSON-029-quiz-keyboard-dark-axm.png) | 17:06:05 | Dark/AXM, typed ungraded answer with keyboard |
| [LESSON-023-one-complete-dark-axm.png](LESSON-023-one-complete-dark-axm.png) | 17:06:27 | Dark/AXM, accepted1 completion |
| [PROGRESS-005-postaccept-static240-wrap-dark-axm.png](PROGRESS-005-postaccept-static240-wrap-dark-axm.png) | 17:07:43 | Dark/AXM, stale240 and wrapped digits |
| [TODAY-001-relaunch14-79-dark-axm.png](TODAY-001-relaunch14-79-dark-axm.png) | 17:08:13 | Dark/AXM, accepted counts restored |
| [TODAY-009-zero-kanji-wording-dark-axm.png](TODAY-009-zero-kanji-wording-dark-axm.png) | 17:09:41 | Dark/AXM, misleading synchronization wording |

## Technical Analysis

- **Problem:** The workload fixture now exposes a useful large, distinct lesson catalog, but accepted lesson state updates Today/picker without updating visible SRS statistics. The large-text table and zero-kanji message independently misrepresent otherwise loaded data.
- **Solution:** This evidence-only change records the reproduction, preserved process/fixture boundary, nine manual captures, pre/post rendered Helium comparisons and explicit limitations. No product fix is claimed. Root was notified of all three defects for a separate implementation/reverification slice.

UI/Simulator/Helium lane released to root at **17:12 UTC**. Last PID48483 remained booted on Progress in Dark/AXM; namespace and every previous namespace retained. Public Helium Level Progress guide remained selected. No UI work occurred after release. Nothing pushed.
