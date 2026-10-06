# Passed-credit manual retest

The fresh empty-account passed counts now agree with the visible Guru'd tiles. Assigned Think 14 shows the expected synthetic passed date, and both counts and date survive process reconstruction. This verifies the repaired count/date boundary only. No whole inventory item is promoted.

The earlier [52a failure](../empty-returning-account-manual-2026-10-06/README.md) remains unchanged. Its old namespace was preserved and never opened on this product. The [approved plan](plan.md) remains the pre-execution record.

## Product, isolation and launches

- Product `17124a1ef33050e31eb83c206b269681ea4e602a`. Root supplied a committed Debug build with exit 0 and an empty complete output. QA did not build or run automated tests.
- Independently checked installed `WaniKani.debug.dylib` SHA256 `5e1dfc31e6eafe9c68ed5f85ffa3f1c158209616ea347b1d364a77759fab6278`.
- QA device `6477733E-EFE8-47A0-B003-E122FE2F4E22`, iPhone 17, iOS 26.0.1 build `23A8464`, portrait. Screenshots are original 1206×2622 fixture-only PNGs.
- Fresh run ID `initial-passed-credit-manual-20261006`, ordinary `emptyQueues` revision 2. The fixture clock is January 15, 2025 16:00 UTC, not the October 6 observation date. Displayed fixture times use New York time.
- Installation at approximately 22:03 UTC terminated only the authorized prior app process. No old namespace, device, snapshot or evidence was cleared. No accepted study/material/settings write occurred.

Every launch used `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario emptyQueues`. Before input, actual process argv and only these three environment fields were read: `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, `WANIKANI_UI_TEST_RUN_ID=initial-passed-credit-manual-20261006`.

| Guard-check UTC on October 6 | PID | Actual text argument and result |
| --- | --- | --- |
| 22:03:46 | 46687 | `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryL`; Light/Default initially. Dark was an appearance switch at 22:10, not a relaunch. |
| 22:11:54 | 49617 | Erroneous `-ContentSizeAccessibilityM`; text remained default. Today → level details retained 8/17 and 3/8, but this attempt earns no Accessibility Medium credit. |
| 22:12:43 | 49817 | Correct `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityM`; visibly enlarged native text. |
| 22:15:28 | 50437 | `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryL`; actual Dark/Default reconstruction, separate from the earlier appearance switch. |

## Official comparison through Helium

W2 URL: <https://knowledge.wanikani.com/widgets/level-progress/>. Public Knowledge page, no authentication prerequisite. Fresh pre-observation occurred approximately 22:02–22:03 UTC; post-observation occurred 22:16–22:19 UTC. The selected Incognito Knowledge tab stayed public. Owner Dashboard/Part tabs were not selected; no live account control was used.

The rendered guide has a cyan header and white article. Its level summary illustration groups Radicals, Kanji and Vocabulary horizontally with colored bars, passed/total counts, See All actions and a separate next-level requirement. The initial illustration shows 9/27, 3/45 and 0/134. Item Breakdown shows colored subject boxes and full or segmented bars, with Lessons and Locked distinctions explained below. Later illustrations distinguish completed and incomplete previous levels. The final paragraph explicitly retains level-progress Guru credit after an item falls back to Apprentice.

The post-native reading revisited that permanent-credit paragraph, the completed/incomplete banner illustrations and Item Breakdown. A native-coordinate browser action returned `noWindowsAvailable`; rebinding the same public Helium window and clicking article text through AX followed by Page Up worked. No browser configuration changed.

Native comparison is sequential, not pixel-identical. Native category counts are stacked; the level strip and picker replace desktop arrows; an expandable mixed-type grid replaces the website's category-specific breakdown. Native tiles add meanings and explicit Guru'd/Apprentice labels, with two columns at Accessibility Medium. The incomplete previous-level banner preserves the official meaning. The repaired category counts now agree with those labels. Website full/segmented green bars and native pink continuous bars still differ; this packet does not certify every category-filter action or exact visual equivalence.

Browser images were inspected inline. The available Computer Use path did not provide a documented durable screenshot export, so no website PNG was committed. These written observations are the durable reference. The guide does not show this synthetic account or Think 14's dates. No live regression, historical assignment date or authenticated composite was observed.

## Manual interaction log

All rows use the product, device and fresh fixture above. Times are UTC on October 6, 2026. P links are durable screenshots. W2 is the comparison reference for level semantics; it is not a live subject-detail reference.

| Evidence/time | IDs and route/control steps | Expected and observed result |
| --- | --- | --- |
| [P1](simulator/PROGRESS-002-current-counts-light-default.png), 22:04:55 | TODAY-009, PROGRESS-002/005. Fresh Today → View level details; scroll before any Refresh, Light/Default. | Current Level 4 R8/17, K3/8, V0/0. SRS 10/12/3/1/0. Counts agree with committed facts. |
| [P2](simulator/PROGRESS-002-current-tiles-light-default.png), 22:05:34 | PROGRESS-002, TODAY-022. Expand Level 4 breakdown, scroll. | Assigned Think 14/Give 15/Torture 16 are Guru'd; Copy 13 Apprentice 2; locked catalog duplicates remain distinct. Radicals 24/25/26/28/29 show Guru'd. |
| [P3](simulator/SUBJECT-034-think-passed-light-default.png), 22:07:21 | SUBJECT-034, TODAY-021. Tap assigned `progress-subject-14`, then Progress jump. | Think, Kanji, Level 4; Guru 1; unlocked Jan 13 11AM; started Jan 14 11AM; passed Jan 15 10AM; next review Jan 15 1PM. Not locked duplicate 317. |
| [P4](simulator/PROGRESS-002-last-radicals-light-default.png), 22:08:32 | PROGRESS-002. Back, scroll remaining Level 4 rows. | Guru'd radicals 32/33/35 visible; 27/30/31/34 remain Apprentice. Eight passed radicals agree with 8/17. |
| [P5](simulator/PROGRESS-002-previous-counts-light-default.png), 22:09:16 | PROGRESS-002. Select Level 1 and scroll up. | R0/6, K3/13, V0/4. Passed-level banner says items remain. |
| [P6](simulator/PROGRESS-002-previous-tiles-light-default.png), 22:09:55 | PROGRESS-002. Scroll expanded Level 1 tiles. | Two 17/Above 18/Below 19 are Guru'd; Part 10/Roof 11/Metropolis 12 Apprentice 2; Ground 100 locked. Matches three passed kanji. |
| [P7](simulator/TODAY-007-retained-forecast-light-default.png), 22:10:42 | TODAY-006/007/016. Return current level, explicit Progress Refresh, Today tab, explicit Today Refresh. | Level 4 counts unchanged. Current queues 0/0 and next 1 hour remain. Hourly new 3/12/2/3, cumulative 3/15/17/20, priority 2/4/0/1;24h total 20. |
| [P8](simulator/PROGRESS-002-current-counts-dark-default.png), 22:11:13 | PROGRESS-002. Switch Simulator appearance Dark, Progress tab, scroll up. Same 46687 process. | R8/17,K3/8,V0/0 readable. Full sync remains Jan 15 10:55AM. This is appearance evidence, not reconstruction. |
| [P9](simulator/SUBJECT-034-think-passed-dark-default.png), 22:11:39 | SUBJECT-034. Reopen assigned Think 14 and Progress jump. | Same Guru 1, passed 10AM and next 1PM; labels/date fields readable. |
| [P10](simulator/PROGRESS-002-restored-counts-dark-AXM.png), 22:13:14 | TODAY-009, PROGRESS-002. After corrected 49817 guarded launch, Today → View level details. | R8/17,K3/8,V0/0 survive reconstruction. Larger text wraps without losing these counts. |
| [P11](simulator/PROGRESS-002-restored-tiles-dark-AXM.png), 22:13:51 | PROGRESS-002. Expand and scroll two-column breakdown. | Assigned Think/Give/Torture remain Guru'd beside distinct locked duplicates and Apprentice Copy. |
| [P12](simulator/SUBJECT-034-restored-think-dark-AXM.png), 22:14:13 | SUBJECT-034. Open assigned Think 14 → Progress jump. | All four dates and Guru 1 remain readable with wrapping; passed 10AM and next 1PM retained. Back returns to Progress. |
| [P13](simulator/PROGRESS-002-previous-counts-dark-AXM.png), 22:15:23 | PROGRESS-002. Select Level 1, scroll to summary. | R0/6,K3/13,V0/4 and incomplete-level banner remain readable. |
| [P14](simulator/PROGRESS-002-restored-counts-dark-default.png), 22:16:09 | PROGRESS-002. Guarded 50437 relaunch → Today → View level details. Saved Level 1 selection restored; select Level 4. | Previous 0/6,3/13,0/4 then current 8/17,3/8,0/0. All five SRS totals 10/12/3/1/0 unchanged. |
| [P15](simulator/SUBJECT-034-restored-think-dark-default.png), 22:16:41 | SUBJECT-034. Expand Level 4 → assigned Think 14 → Progress jump → Back. | Reconstructed detail retains Guru 1, passed 10AM and next 1PM; Back works. |
| Text/inline image only, 22:18–22:19 | PROGRESS-007/013, TODAY-033, EXTRA-001/002/003/004/005. Today → View review activity, then Settings → Extra Study. No mode tapped. | History visibly 18/14 and 91%/95%, Days 2. Extra hub visibly 10 of 10 Recent Lessons, 3 Recent Mistakes, disabled 0 of 0 Burned. No practice started. |

Five-day values were read through the actual native AX tree after Today entry and Refresh: new 20/0/4/0/2, cumulative 20/20/24/24/26, priority 7/0/2/0/1. This is an AX read, not a new five-day screenshot or full visual re-audit. Today availability 0/0 was also read after every reconstruction. Neither empty Lesson/Review entry nor a full active-account persona was retested here.

## Appearance, accessibility and remaining limits

Light/Default has current/prior counts and tiles, assigned detail, SRS table and 24h forecast captures. Dark/Default has current counts/detail both before and after reconstruction; prior counts were visually read on restored selection. Dark/Accessibility Medium has current counts/representative tiles/detail and prior counts/banner. It does not have every radical row, prior tile row, forecast or Extra screen in every appearance.

Counts and progression dates were readable in these samples. Tile rows can sit behind the translucent tab bar while scrolling; subsequent scrolling exposed the relevant rows. Horizontal level cards extend beyond the viewport. No native-scale contrast or touch-target measurement was made. The observed AX labels separate assigned IDs, current stages and passed counts; successful taps are not spoken accessibility evidence. No keyboard was opened because this slice has no text-entry action.

Spoken iOS VoiceOver remains blocked-verification without a physical device for the installed Xcode 26.0.1 workflow. See Apple's [accessibility testing guidance](https://developer.apple.com/documentation/accessibility/performing-accessibility-testing-for-your-app). No host VoiceOver substitute was used. Regression-to-Apprentice permanence, old-revision refusal, restored-date preservation and migration were not manually exercised. Live mutation was intentionally not performed.

## Technical Analysis

The prior defect joined two incompatible fixture interpretations: zero permanent passed dates in the summary and Guru-stage labels in tiles. This fresh revision supplies the permanent marker, and this manual audit demonstrates agreement across current/prior summaries, assigned detail, Refresh and process reconstruction. Current SRS and availability remain separate: an empty due queue retains 10 Apprentice and 12 Guru items, future reviews and past activity.

Root's separate integration evidence reports 18 methods/28 executions passed with no failures, skips or expected failures at 21:55:25.520–21:56:22.345 UTC. See [integration](../fixture-initial-passed-credit-2026-10-06/integration.md) and [build](../fixture-initial-passed-credit-2026-10-06/build.md). This is attributed automated evidence, not QA execution and not manual proof. No automated XCUITest is counted in this packet.

All 15 saved PNGs were reopened after releasing the lane and checked against the interaction log. They contain fixture content only; no credentials, owner email, subscription details or personal notes were captured. No owner page was opened in this slice, no live account mutation occurred and nothing was pushed. The evidence-only change leaves app source, project, inventory verdicts and prior packets untouched.

The UI lane was explicitly released at approximately 22:19 UTC before report writing. Device 647 remains booted with PID 50437, this fresh namespace, Dark/Default, Settings → Extra Study hub. Helium remains on the public Level Progress Item Breakdown section. The broader IDs remain partial pending their other requirements.

Integrator correction after initial packaging: the inventory defines TODAY-021 as level-progress item drill-down and TODAY-022 as item states. They now attach to P3/P2 instead of the final history-only row. Original packaging remains in Git history; pixels, times and interaction facts are unchanged. Only the recorded Kanji drill-down is supported here, not every radical/vocabulary/category action.
