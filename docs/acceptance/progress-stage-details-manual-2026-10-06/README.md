# Stage details and confirmed subject reader — manual audit

October 6, 2026. **Partial; final verification blocked by the Mac lock.** The repaired reader shows the two previously accepted subjects correctly, all eight stage sheets were manually opened in each of two fixtures, and the sampled table/graph/sheet layouts work in Light/Default, Dark/Default and Dark/Accessibility Medium. No additional lesson or review was accepted.

At approximately **18:16–18:17 UTC**, Computer Use returned: “The Mac is locked and automatic unlock could not unlock it. Ask the user to unlock the Mac manually before continuing.” UI work stopped. Final Progress re-entry, post-native Helium comparison and the requested public Beggar subject observation remain blocked. This packet does not close any inventory verdict.

## Product and process provenance

- Product commit: `185aa4876b4a969b16189ab685b50f6dbab6349d`.
- Installed dylib SHA-256 independently verified: `50337981833774d06604cb79270622d4f9a18d93d73d24cfeb9a4087800e0b16`.
- Supplied app: integration-runtime `.local/project-ops/runtime-integration/DerivedData/Build/Products/Debug-iphonesimulator/WaniKani.app`. Installed bundle container: `730DB5D8-FA86-40C7-BCC8-D5C6CA994977`.
- Device: `6477733E-EFE8-47A0-B003-E122FE2F4E22`, WaniKani Review Count QA 20261006, iPhone 17 / iOS 26.0.1 (23A8464). No other device used by QA.
- Primary namespace: `confirmed-account-projection-manual-20261006`, `highWorkload`; retains only accepted lesson 8000 and review 1000 from the preceding packet. Review 1001 remains ungraded and was not re-entered here.
- Mixed namespace: `confirmed-account-projection-active-manual-20261006`, `activeMidLevel`; read-only throughout.
- Before every post-launch interaction, actual PID arguments and the three allowlisted environment values were checked: `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, exact `WANIKANI_UI_TEST_RUN_ID`. Arguments included `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario` and explicit `-UIPreferredContentSizeCategoryName`.

| PID | Fixture | Text category | Appearance used |
| --- | --- | --- | --- |
|64009|Primary highWorkload|`UICTContentSizeCategoryL`|Light, then Dark|
|66324|Primary highWorkload|`UICTContentSizeCategoryAccessibilityM`|Dark|
|67418|Mixed activeMidLevel|`UICTContentSizeCategoryAccessibilityM`|Dark|
|68676|Mixed activeMidLevel|`UICTContentSizeCategoryL`|Dark, then Light; last process at lock|

Existing processes were terminated only for the authorized installation/relaunches. No namespace, device or persistence reset; no old legacy workload launch; no production token, live write, note/synonym edit, override or push. Root reported a committed Debug build exit 0 with the complete empty quiet log read, and reader checks passing 5 methods / 6 executions. These are root-attributed supporting results, not QA-run tests. This agent ran no build or automated XCTest/XCUITest.

## Website observation and comparison boundary

**W1, approximately 18:01 UTC:** selected the existing public Helium Incognito tab at <https://knowledge.wanikani.com/widgets/item-spread/>. Owner Dashboard and subject tabs were not selected. Clicked the Graph View heading and Page Down; the actual rendered white article showed the stacked graph → Details illustration. Blue Radicals, pink Kanji and purple Vocabulary were visible; the detail table showed individual Apprentice I–IV and Guru V rows, with explicit type counts and totals. The rendered graph used I–VIII stage positions. Article text distinguishes individual graph stages from five aggregate table categories, exposes type breakdown through Details, describes compact table row access, and omits Burned from Graph.

The screenshot was displayed inline, but documented native Computer Use provides no durable export. No undocumented capture workaround was used; URL/time and written observations are preserved instead. This was a public instructional illustration, not an authenticated widget or actual responsive viewport test.

Sequential comparison against W1 supports the repaired native stacked type colors, visible type labels, totals and per-stage Details sheets. A native sheet per stage replaces the website's global Details table/hover totals. Native category-substage labels **Guru I/II correspond to stage IDs 5/6**, while the guide illustration uses **Guru V/VI**; exact terminology parity remains unresolved, not silently passed. Native graph bars are horizontal rows rather than the website's vertical columns. Numeric totals remain explicit, including zeros; Burned remains table-only.

**W2 not performed:** the post-native rendered-site comparison was still pending when the Mac locked. The requested public <https://www.wanikani.com/radicals/beggar> was not opened in this slice. Therefore this packet makes no new official subject-detail/Your Progression comparison claim. W1 does not prove official assignment states for synthetic subjects 8000/1000. No live mutation was performed or claimed as live-verified.

## Manual interaction log

All times below are UTC October 6. Shared product/device/guard provenance above applies to every entry. IDs are supporting scope, not promotions. Captures are linked in the manifest.

| Time / IDs | Exact controls and observed result | Bounded result |
| --- | --- | --- |
|18:01 — SUBJECT-013/034/042|Primary Light/Default launch restored full 1000 detail. Tap Progress jump. Identity is Fixture 1000, Radical, Level 1; SRS Apprentice 3, Unlocked Jan 13 2025 11 AM, Lessons started Jan 14 2025 11 AM. No fabricated passed or next-review row. Capture S1.|Reader repair passes for retained review; official interval not inferred.|
|18:02 — SUBJECT-006/013/034/042|Back → Search; select existing query, replace with 8000, Search, result, Progress jump. Identity is Fixture 8000, Radical, Level 1; Apprentice 1, Unlocked Jan 15 2025 11 AM, Lessons started Oct 6 2026 1:41 PM. Capture S2. Back → Done leaves Search for Today.|Reader repair passes for retained lesson; no editing.|
|18:02–18:03 — TODAY-001/003/016, PROGRESS-005/013|Read Today 14 recommended / 79 Advanced / 199 due. Refresh, then View item spread details. Table shows 241 Apprentice, all other categories 0. Compact AX exposes one complete row for each of five categories, not five duplicates per row.|Counts retained; compact semantic duplication fixed in inspected hierarchy. Spoken focus not inferred.|
|18:03–18:06 — PROGRESS-018, TODAY-027/028|Tap Graph. Open each primary stage Details in order I, II, III, IV, Guru I, Guru II, Master, Enlightened. Read all four numeric rows on each sheet (table below). Done dismisses I; Escape dismisses II; downward swipe from sheet grabber dismisses III; Done dismisses remaining stages. Explicitly swipe to the final graph stage and tap its visible button. Captures S3/S4.|All eight primary stage identities and sums correct. Zero stages say No items in this stage. Different sheets do not retain previous stage data. Graph and scroll context return after dismissal.|
|18:06–18:07 — PROGRESS-018, appearance/orientation|Switch device appearance to Dark. Open Apprentice II, read 239. Installed Info.plist declares portrait, upside-down and both landscapes. Use Simulator Rotate; sheet becomes landscape/full-screen, labels/counts/Done remain readable. Tap Done, inspect graph, cycle rotation back to upright portrait. Capture S5.|Representative Dark/Default landscape sheet/graph passes. Intermediate upside-down position retained a sideways app until continued rotation; no upside-down support pass. No full device/orientation audit.|
|18:07–18:08 — SUBJECT-034, restoration|Terminate/relaunch primary PID 66324 with AXM guards checked. Search sheet reappears with 8000 query although it had previously been dismissed. Tap result → Progress: same Apprentice 1 and actual Oct 6 start. Back, search 1000, result → Progress: same Apprentice 3 and Jan 13/14 history. Capture S6 for 8000; inspect 1000 visually inline.|Both reader states survive process recreation. Reappearing dismissed Search is recorded as a navigation-restoration concern, not a pass for restoring the last Progress screen.|
|18:08–18:10 — TODAY-001/003, PROGRESS-005/018|Back → Done; Today still 14/79/199. View item spread details: AXM Table 241, other categories 0. Tap Graph → Apprentice II Details: full Radicals/Kanji/Vocabulary/Total, intact 239 and reachable Done. Swipe inside sheet, Done, inspect return graph; tap Table. Capture S7.|Table→Graph→Table and sampled AXM sheet pass. No extra acceptance, no digit splitting. Content fit; swipe did not require hidden content to appear.|
|18:10 — representative accessibility|Inspect Simulator Features menu, cancel; inspect I/O menu, cancel. Features lists appearance/text size/contrast/location/Face ID; I/O lists keyboard/audio input/output/volume/external displays. Neither exposes VoiceOver. No audio or host settings changed.|Spoken VoiceOver blocked: no safe documented toggle/audio-observation path established. AX inspection is not spoken proof.|
|18:11–18:14 — PROGRESS-005/018, TODAY-027/028|Launch preserved mixed namespace PID 67418 Dark/AXM with guards checked. Today still says 4 Apprentice priority reviews due. View item spread details shows Apprentice total 3, Guru 9, Master 2, Enlightened 2, Burned 1. Tap Graph; manually open all eight Details in order, read every type/total, dismiss each via Done. Scroll lower graph, then back toward Guru. Captures S8/S9.|All eight mixed stage sheets and sums pass; all three colors visible in Guru I stacked bar. Known Today 4 due versus Progress 3 total remains an independent fixture failure.|
|18:14–18:16 — PROGRESS-005/018, appearance/relaunch|Terminate/relaunch mixed PID 68676 Dark/Default with guards checked. Today → View item spread details. Inspect compact table: one AX row per category, correct 3/9/2/2/1 visible totals. Graph → Guru I sheet 1/4/2=7. Switch Light while sheet open, inspect same data and Done, then dismiss. Captures S10/S11.|Compact and sheet families sampled in both default appearances. No full cross-product of every stage.|
|18:16–18:17 — PROGRESS-018, navigation|Tap Today tab; observe 3 lessons / 12 reviews and View item spread details. Click that action, then request updated AX/screenshot. Computer Use reports Mac locked; resulting native route not observed.|Final re-entry result blocked, not passed. No further UI, screenshot or unlock attempt.|

### Every opened stage sheet

All entries below were independently opened through native controls and read, not inferred solely from graph AX. R/K/V denotes Radicals/Kanji/Vocabulary. Primary sequence: Light/Default 18:03–18:06. Mixed sequence: Dark/AXM 18:11–18:14. Additional representative sheet appearances are logged above.

| Native stage / stage ID | Primary R/K/V = total | Mixed R/K/V = total | Result |
| --- | --- | --- | --- |
|Apprentice I / 1|1/0/0 = 1|0/0/0 = 0|Pass; mixed empty explanation visible|
|Apprentice II / 2|239/0/0 = 239|1/0/0 = 1|Pass|
|Apprentice III / 3|1/0/0 = 1|1/0/0 = 1|Pass|
|Apprentice IV / 4|0/0/0 = 0|0/1/0 = 1|Pass; primary empty explanation visible|
|Guru I / 5|0/0/0 = 0|1/4/2 = 7|Pass for counts; naming difference remains|
|Guru II / 6|0/0/0 = 0|1/1/0 = 2|Pass for counts; naming difference remains|
|Master / 7|0/0/0 = 0|1/1/0 = 2|Pass|
|Enlightened / 8|0/0/0 = 0|1/1/0 = 2|Pass|

## Open checks and limitations

- **Blocked-verification:** Mac lock prevents final Progress re-entry result, final post-native Helium comparison and fresh public Beggar observation. Resume only after user unlock and a new lane lease; no repeated grading is needed.
- **Blocked-verification:** spoken VoiceOver. Fresh menus inspected; no supported audio-observation path. One semantic table row is verified in AX only.
- **Partial:** native Guru I/II versus official Guru V/VI terminology; no exact-label parity claim. Public guide interaction/viewport transient states remain unobserved.
- **Partial:** known mixed persona has 4 Apprentice due but only 3 Apprentice in Progress. Not fixed by this product and not treated as display verification of account truth.
- **Partial:** primary relaunch reopened previously dismissed Search rather than the last Progress screen. Data restoration passed, navigation restoration did not establish the expected contract. Parent must assess this separately.
- **Unverified:** full appearance/device/orientation cross-product, quantitative contrast, exact measured 44-point hit areas, upside-down behavior, modal double-presentation races. Visible buttons were large and reachable in sampled states, but that is not a measured target audit.
- The fixture's displayed clock remains January 15, 2025, while the retained lesson start is October 6, 2026. Missing fabricated next/passed rows is a repair, not proof of a production scheduling interval. This slice performs no new mutation-result test.

## Screenshot manifest

All 11 files are fixture-only, explicit-device captures in this directory. Each was reopened and visually inspected from disk before commit. Capture times are UTC from filesystem metadata. Files retain raw 1206×2622 Simulator pixels; S5 records landscape content sideways in that raw pixel buffer without editing. Computer Use showed its actual landscape window upright.

| Ref | File | UTC | Fixture / appearance / state |
| --- | --- | --- | --- |
|S1|[SUBJECT-034-1000-repaired-light-default.png](SUBJECT-034-1000-repaired-light-default.png)|18:01:45|Primary Light/Default, review subject Apprentice 3|
|S2|[SUBJECT-034-8000-repaired-light-default.png](SUBJECT-034-8000-repaired-light-default.png)|18:02:11|Primary Light/Default, lesson subject Apprentice 1|
|S3|[PROGRESS-018-primary-apprentice1-light-default.png](PROGRESS-018-primary-apprentice1-light-default.png)|18:03:31|Primary Light/Default, stage I sheet|
|S4|[PROGRESS-018-primary-zero-light-default.png](PROGRESS-018-primary-zero-light-default.png)|18:06:00|Primary Light/Default, empty Enlightened sheet|
|S5|[PROGRESS-018-stage239-dark-default-landscape.png](PROGRESS-018-stage239-dark-default-landscape.png)|18:06:24|Primary Dark/Default landscape, stage II sheet|
|S6|[SUBJECT-034-restored8000-dark-axm.png](SUBJECT-034-restored8000-dark-axm.png)|18:08:00|Primary Dark/AXM, restored lesson progression|
|S7|[PROGRESS-018-stage239-dark-axm.png](PROGRESS-018-stage239-dark-axm.png)|18:09:26|Primary Dark/AXM, intact 239 sheet|
|S8|[PROGRESS-018-mixed-guru1-dark-axm.png](PROGRESS-018-mixed-guru1-dark-axm.png)|18:13:09|Mixed Dark/AXM, R/K/V 1/4/2 sheet|
|S9|[PROGRESS-018-mixed-stacked-graph-dark-axm.png](PROGRESS-018-mixed-stacked-graph-dark-axm.png)|18:14:34|Mixed Dark/AXM, visible three-color stacked bars|
|S10|[PROGRESS-005-single-ax-row-dark-default.png](PROGRESS-005-single-ax-row-dark-default.png)|18:15:20|Mixed Dark/Default, compact table; AX observation in log|
|S11|[PROGRESS-018-mixed-guru1-light-default.png](PROGRESS-018-mixed-guru1-light-default.png)|18:15:52|Mixed Light/Default, R/K/V 1/4/2 sheet|

## Technical Analysis

- **Problem:** Prior evidence exposed a static subject-progression reader, invisible per-stage type details and duplicated compact table AX labels. The new product repairs those seams, but the final website/navigation gate was interrupted by a host lock.
- **Solution:** This evidence-only packet records the retained subject states, sixteen manually opened stage sheets, type sums, dismissal/layout/AX checks and eleven captures, while keeping the post-comparison and accessibility blockers explicit. No source change or global inventory promotion is included.

Exclusive UI/Simulator/Helium lane released at approximately **18:17 UTC**. Last PID 68676, mixed namespace, Light/Default, upright portrait. Last confirmed native screen was Today; the subsequent View item spread details action was attempted but not observed. Helium was last observed on the public Item Spread graph/detail illustration before native testing. Both namespaces and all earlier evidence remain preserved. Nothing was pushed; no owner-account mutation or credential capture occurred.
