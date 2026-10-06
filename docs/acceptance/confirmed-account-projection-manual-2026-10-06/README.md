# Confirmed account projection — manual audit, October 6, 2026

**Partial.** Confirmed lesson 8000 and review 1000 now update Today and Progress coherently: **79 available lessons, 14 recommended, 199 due reviews, 241 Apprentice** survive Refresh and relaunch. The graph resolves that 241 into Apprentice I: 1, II: 239, III: 1. The repaired Accessibility Medium table keeps 241 intact, and Today correctly says there is no kanji in this loaded radical-only dataset.

**Subject detail remains wrong.** Both accepted subjects, 8000 and 1000, show Guru 1 and identical old January 2025 progression dates, contradicting the newly confirmed Apprentice states. Separate mixed-account and graph/detail gaps below also prevent full-parity acceptance. No inventory row or evidence index was promoted by this QA packet.

## Provenance and safety

- Installed app commit: `c98d425c45e136bfe4447f5a2dc53f375ae2325c`.
- Installed `WaniKani.debug.dylib` SHA-256, independently verified: `dacb03695c32af8c44912fbaa71dc0f685f48cf9f2a90e91ab19616217d3f9d6`.
- Supplied app: integration-runtime worktree `.local/project-ops/runtime-integration/DerivedData/Build/Products/Debug-iphonesimulator/WaniKani.app`; installed bundle container `E743193D-DD4D-4C47-8F91-5604C5D18428`.
- Device: `6477733E-EFE8-47A0-B003-E122FE2F4E22`, WaniKani Review Count QA 20261006, iPhone 17 / iOS 26.0.1 (23A8464), portrait. No other device was used.
- Primary namespace: `confirmed-account-projection-manual-20261006`, scenario `highWorkload`. Only lesson 8000 and review 1000 were accepted. Review 1001 remains ungraded. This is a synthetic level-1 account, not official numeric-radical content.
- Optional independent read-only namespace: `confirmed-account-projection-active-manual-20261006`, scenario `activeMidLevel`. No lesson/review was started or accepted in this namespace.
- Each process used `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario SCENARIO -UIPreferredContentSizeCategoryName CATEGORY`. Actual PID arguments and the three allowlisted guards were verified before any post-launch interaction: `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, exact `WANIKANI_UI_TEST_RUN_ID`.

| PID | Namespace / scenario | Appearance / category | Purpose |
| --- | --- | --- | --- |
|57390|Primary / highWorkload|Light / `UICTContentSizeCategoryL`|Fresh account and selected lesson|
|57952|Primary / highWorkload|Dark / `UICTContentSizeCategoryL`|Unfinished study restored; one lesson and one review confirmed|
|58694|Primary / highWorkload|Dark / `UICTContentSizeCategoryAccessibilityM`|Confirmed counts restored; table/graph and detail checks|
|60333|Independent active / activeMidLevel|Dark / `UICTContentSizeCategoryAccessibilityM`|Mixed-category table and graph, read-only|
|60625|Independent active / activeMidLevel|Light / `UICTContentSizeCategoryL`|Mixed-category compact table, read-only|

Previous workload PID 48483 was terminated for authorized installation, but its namespace bytes and every earlier namespace were retained. The old namespace was **not launched on this new product** because root identified it as a prepublication legacy format that now fails closed. No reset selector, reconciliation override, production token, live account mutation, owner-page screenshot, system-time change or push occurred.

Root reported committed Debug build exit 0 with its complete empty quiet log read, and 21 focused methods / 21 executions passing. These are root-attributed automated results; this QA agent ran no automated test, XCUITest, new build or full suite. Manual interactions used Computer Use and dedicated Simulator taps/swipes. Installation/process checks/captures support evidence but are not counted as manual tests.

## Official website observed through Computer Use

The existing public **Helium Incognito** tab was selected. Owner Dashboard and subject tabs were not selected or modified. Public guide URL: <https://knowledge.wanikani.com/widgets/item-spread/>. No account/session prerequisite; no live controls or writes.

| Reference / UTC | Rendered official evidence |
| --- | --- |
|W1, 17:37–17:38, before native interaction|White instructional article; first desktop illustration has five named categories with totals 16/24/14/78/352 and blue Radical, pink Kanji, purple Vocabulary subcounts. Next illustration has eight individual stages: Apprentice I–IV, Guru V/VI, Master, Enlightened; stacked subject-type colors and Details at top-right; Burned omitted. The article states Table aggregates named categories, while Graph separates individual stages.|
|W2,17:49–17:50, after native checks|Reobserved those illustrations, then clicked Table View heading and paged down. Narrow table rows show category, total and type counts. A compact-layout illustration shows a row opening a Back/detail panel with its three type totals. Graph text explains hover totals, Details type breakdown and omission of Burned. Final native compact table and AXM graph/table were compared sequentially against this rendering.|

Website screenshot output was visible inline, but the documented native Computer Use surface did not expose durable export. This packet therefore preserves URL/time and detailed written observations; no undocumented screenshot workaround. These are guide illustrations, not exercised authenticated widget controls. Actual responsive viewport behavior, official transient states and live mutation results remain unverified. First Lessons/Level Progress guides were not reopened in this slice; the preceding workload packet has those comparisons, which are historical references rather than a new website pass here.

### Visual and semantic comparison

- **Matched:** five named categories in Table; separate eight-stage Graph; Burned in Table but not Graph; totals remain readable, zero stages remain named, and table/graph counts agree within each observed fixture.
- **Native adaptation:** a segmented Table/Graph control; vertical, explicit category labels at AXM instead of hidden compact-row details; always-visible graph totals instead of hover. Those preserve the information actually shown and make large-text reading practical. Default table uses R/K/V abbreviations; AX names the types.
- **Remaining gap:** official graph visibly stacks subject types and provides Details. Native graph colors bars by stage, exposes total bars, and has no visible per-individual-stage type-detail action. AX includes per-stage radical/kanji/vocabulary counts, but switching to Table gives named-category aggregates, not those individual-stage type counts. This is not sufficient to close TODAY-027/028 or PROGRESS-018. Native Guru I/II also differs from the guide illustration's Guru V/VI labels; document/reconcile terminology rather than asserting exact label parity.
- **Accessibility caveat:** default-size Table exposed five repeated combined AX elements per category; AXM exposed one. No spoken output was available to determine actual VoiceOver duplication/focus impact. Quantitative contrast, all orientations/devices and full appearance cross-product remain unverified.

## Manual test log

All times are UTC October 6, 2026. Common commit/device/guards above apply to every row. Screenshot names reference the manifest below. “Pass” is a bounded local-fixture result, not a complete inventory verdict.

| Time / IDs | Exact steps and controls | Expected and observed / result | Evidence |
| --- | --- | --- | --- |
|17:38–17:39 — TODAY-001/003/007/008/009/019/020, PROGRESS-001/003/005, SUBJECT-034|Launch PID 57390; read Today; tap Progress; expand Level 1 item breakdown and swipe into first cards.|Initial 15/80/200; original 40 future and 240 cumulative; displayed Level 1. Progress: 240 Apprentice and 0/320 radicals passed. Card 1000 visibly Apprentice 2, AX stage 2 of 4. Today AX already uses “No kanji in the current-level data.” Baseline pass; authenticated account metadata not separately inspected.|SUBJECT-034-initial-stage2-light-default.png; W1 supports SRS concepts, not this synthetic account|
|17:39–17:40 — LESSON-001/002/004/007/009/025/026/034|Collapse breakdown; Lessons tab → Study 1/5 at 8000 → Advanced Lesson Picker; select 8000 only; Batch, Please. Switch Dark; terminate/relaunch PID 57952; reverify guards; tap Lessons.|Picker changes 0 of 80 → 1 of 80. Restored 8000 Study 1/1 with Fixture 8000 meaning and explicit synthetic-only mnemonic. No decrement before acceptance. Pass for selected-study restoration. No manual audit of all 80 identities.|Manual observation; selected state was not separately captured|
|17:40–17:41 — LESSON-015/016/018/022/023/029|Start Lesson Quiz; focus field; type `Fixture 8000`; Cmd+K shows software keyboard; inspect Submit; tap Submit; read correct feedback; Continue once.|Keyboard leaves input/Submit reachable. Correct feedback remains distinct from final acceptance. Continue completes 1/1. Exactly one lesson accepted; no second answer. Pass.|LESSON-029-keyboard-dark-default.png; LESSON-023-confirmed-dark-default.png|
|17:41 — TODAY-001/010/025/026, PROGRESS-005/018|Tap Today; read 14/79/200; tap View item spread details.|Today recommendation and availability decrement once. Progress now 241 Apprentice, all other stages 0. Days Studied changes 2→3; Today Reviews Completed remains 18. Initial projection pass; activity-date limitation below.|PROGRESS-005-lesson241-dark-default.png; W1/W2|
|17:41–17:42 — REVIEW-001/002/003/010/015/016/023|Reviews tab; verify 1000 / 200 questions left; type `Fixture 1000`; Submit. Open Last Answers before Next; dismiss sheet by downward swipe; tap Next once; observe Saving then ungraded 1001. Reopen Last Answers.|Grading shows Correct / 199 questions left, but history initially says SRS update pending. Next confirms submission and history becomes Apprentice II→III. Exactly one full review accepted. No Undo, Wrap Up or second answer. Wrap Up advertises up to 10 reviews; deliberately not used for a one-review completion claim.|REVIEW-023-confirmed-stage3-dark-default.png|
|17:42–17:43 — REVIEW-013/020/021, TODAY-001/003/007/008/016|Open 1000 history row to review reference; do not edit. Terminate/relaunch PID 58694 with AXM and guards verified. Read Today; Refresh.|14 recommended / 79 Advanced / 199 due restored and stayed stable. Future 40 unchanged, cumulative 239. Review reference showed meaning/mnemonic; no full-session completion claimed. No new forecast time inferred for the newly started/reviewed subjects.|TODAY-001-restored14-79-199-dark-axm.png|
|17:43–17:45 — PROGRESS-005/013/018, TODAY-025/026/027|Today → View item spread details. Inspect AXM Table; tap Graph; inspect all 8 stages; tap Table; Refresh Progress; swipe through lower categories.|241 is intact, with explicit R/K/V/All labels. Graph: Apprentice I: 1, II: 239, III: 1, IV: 0; Guru I/II, Master and Enlightened: 0. Table returns 241, other 4 categories 0; lower Enlightened/Burned rows reachable and readable. Refresh does not increment/revert. Bounded count/layout pass. Per-stage visual type-detail gap remains.|PROGRESS-005-restored241-table-dark-axm.png; PROGRESS-018-eight-stages-dark-axm.png; PROGRESS-005-lower-stages-dark-axm.png; W2|
|17:45 — TODAY-009/019/020|Tap Today; swipe back to level card.|0/320 radicals, 0/0 kanji/vocabulary alongside “No kanji in the current-level data.” No false awaiting-sync claim. Bounded wording/layout pass; official equivalent zero-kanji state not live-observed.|TODAY-009-loaded-zero-kanji-dark-axm.png|
|17:45–17:47 — SUBJECT-006/013/034/042|Settings → Search; type 8000 → Search → result → Progress jump. Back; replace query with 1000 → Search → result → Progress.|Both native details show Guru 1, Unlocked Jan 1 2025 11 AM, Lessons started Jan 3 11 AM, Passed Jan 5 11 AM, Next review Jan 15 3 PM. These contradict 8000 newly Apprentice I and 1000 confirmed Apprentice III. **Fail**, exact reader route reproduced twice. No notes/synonyms altered.|SUBJECT-034-8000-stale-guru1-dark-axm.png; SUBJECT-034-1000-stale-guru1-dark-axm.png|
|17:47–17:48 — LESSON-030/REVIEW-027, representative screen-family accessibility|Inspect Simulator Features menu, dismiss; inspect I/O menu, dismiss, with documented Computer Use actions.|Features offered appearance/text size/contrast/location/Face ID, not VoiceOver. I/O offered keyboard, audio input/output/volume, external displays, not VoiceOver. No safe documented toggle or spoken-audio observation path was established. **Blocked spoken verification**; AX inspection is not spoken proof. No audio/host security settings changed. Escape/menu dismissal also left the app at Settings; no account mutation.|Written menu observation only|
|17:48–17:49 — PROGRESS-005/018, TODAY-027|Terminate primary, retain bytes; launch PID 60333, separate activeMidLevel namespace, Dark AXM; verify guards. Today → View item spread details; inspect Table, tap Graph.|Read-only mixed Table totals 3/9/2/2/1, with R/K/V: 2/1/0; 2/5/2; 1/1/0; 1/1/0; 0/0/1. Graph totals 0/1/1/1/7/2/2/2; zero Apprentice I and omitted Burned explicit. Display pass. **Separate fixture inconsistency:** Today says 4 Apprentice priority reviews due, while Progress total Apprentice is 3. No full active-persona coherence pass.|PROGRESS-018-active-mixed-table-dark-axm.png; PROGRESS-018-active-eight-stages-dark-axm.png; W2|
|17:49 — PROGRESS-005/018|Relaunch same active namespace, PID 60625, Light Default; verify guards; Today → View item spread details.|Compact Table readable with all 5 categories and matching 3/9/2/2/1 totals. Table is default after relaunch; no mode-persistence guarantee tested. No extra accepted mutation.|PROGRESS-018-active-table-light-default.png; W2|

### Clock and unperformed checks

The fixture's displayed reference day is January 15, 2025; audit and local accepted operations occurred October 6, 2026. Today Reviews Completed remained 18, and workload Days Studied increased 2→3 after the lesson. This is consistent with a new distinct activity date outside the fixture's displayed Today period, but **exact new activity timestamp, per-day increment and scheduled interval were not manually verified**. No period/day selector was exercised to reach October 2026. Do not claim Today 19, an official interval, a new forecast bucket, or complete review-history projection.

Plan deviations: no fresh pre-acceptance 8000 detail inspection; no post-acceptance picker revisit; no manual post-acceptance level-breakdown card for 1000; no final re-entry to the ungraded 1001 session after relaunch; no whole Review completion/Wrap Up; no new First Lessons/Level Progress website observation. Subject detail was instead exercised directly via Search and failed. These missing checks remain unverified, not passes inferred from unit tests or counts.

## Appearance and accessibility result

Light/Default: initial workload/card and final mixed Table. Dark/Default: selected-study restoration, lesson keyboard/correct/completion, post-lesson 241 and review submission/history. Dark/AXM: restored Today, workload Table→Graph→Table/Refresh/lower stages, repaired zero-kanji card, both contradictory details and mixed Table/Graph. This is a sample, not every state in every appearance. Portrait only. No quantitative contrast or spoken VoiceOver pass.

The large-text table repair succeeds for the sampled 241 and mixed counts. Today Item Spread tiles still hyphenate Apprentice/Enlightened at AXM; no label is claimed to have been comprehensively redesigned. Default Table AX repetition and graph per-stage visible type details remain open. Live lesson/review behavior is **implemented and fixture-verified for these local accepted operations; live mutation intentionally not performed**.

## Screenshot manifest

All 15 files below are 1206×2622 fixture-only PNGs in this directory, captured with the explicit QA UDID. They were reopened and visually inspected before commit. Filename IDs map to inventory requirements. Times from filesystem metadata are UTC; all share the committed product/device above. `active` filenames use the independent read-only namespace; all others use the primary namespace.

| File | UTC capture | State |
| --- | --- | --- |
|[SUBJECT-034-initial-stage2-light-default.png](SUBJECT-034-initial-stage2-light-default.png)|17:39:28|Initial level breakdown: 1000, stage 2|
|[LESSON-029-keyboard-dark-default.png](LESSON-029-keyboard-dark-default.png)|17:40:56|Typed, ungraded 8000; keyboard visible|
|[LESSON-023-confirmed-dark-default.png](LESSON-023-confirmed-dark-default.png)|17:41:14|One accepted lesson complete|
|[PROGRESS-005-lesson241-dark-default.png](PROGRESS-005-lesson241-dark-default.png)|17:41:42|Post-lesson 241|
|[REVIEW-023-confirmed-stage3-dark-default.png](REVIEW-023-confirmed-stage3-dark-default.png)|17:42:46|1000 confirmed II→III|
|[TODAY-001-restored14-79-199-dark-axm.png](TODAY-001-restored14-79-199-dark-axm.png)|17:43:44|Accepted counts restored/refreshed|
|[PROGRESS-005-restored241-table-dark-axm.png](PROGRESS-005-restored241-table-dark-axm.png)|17:44:00|Readable 241 after relaunch|
|[PROGRESS-018-eight-stages-dark-axm.png](PROGRESS-018-eight-stages-dark-axm.png)|17:44:18|Individual-stage projection|
|[PROGRESS-005-lower-stages-dark-axm.png](PROGRESS-005-lower-stages-dark-axm.png)|17:44:54|Lower zero-valued categories|
|[TODAY-009-loaded-zero-kanji-dark-axm.png](TODAY-009-loaded-zero-kanji-dark-axm.png)|17:45:37|Correct loaded zero-kanji guidance|
|[SUBJECT-034-8000-stale-guru1-dark-axm.png](SUBJECT-034-8000-stale-guru1-dark-axm.png)|17:46:28|New lesson: contradictory detail|
|[SUBJECT-034-1000-stale-guru1-dark-axm.png](SUBJECT-034-1000-stale-guru1-dark-axm.png)|17:47:16|Accepted review: contradictory detail|
|[PROGRESS-018-active-mixed-table-dark-axm.png](PROGRESS-018-active-mixed-table-dark-axm.png)|17:48:47|Mixed typed counts|
|[PROGRESS-018-active-eight-stages-dark-axm.png](PROGRESS-018-active-eight-stages-dark-axm.png)|17:49:18|Mixed individual stages|
|[PROGRESS-018-active-table-light-default.png](PROGRESS-018-active-table-light-default.png)|17:49:54|Compact all-category Table|

## Technical Analysis

- **Problem:** The confirmed operations now propagate to Today/Progress, but the full subject-detail progression reader still returns a static Guru 1/history response. The mixed account also exposes a due Apprentice/total Apprentice mismatch. Graph totals and accessible type data do not fully reproduce visible per-stage type breakdown actions.
- **Solution:** This evidence-only change preserves the successful transition/layout checks, exact failing subject routes, 15 fixture captures, guard/product provenance and rendered Helium comparison. Root was notified; a separate reader fix and committed-product repeat are required. No product fix is claimed here.

UI/Simulator/Helium lane released at **17:50 UTC**. Last PID 60625, separate active namespace, Light/Default, Progress Table visible. Primary namespace and old legacy workload bytes preserved. Helium public Item Spread compact-table illustration selected. No UI actions after release. No owner-account mutation, credential capture or push.
