# Empty returning account — manual evidence

October 6, 2026. **Partial:** zero current queues retain future work, assignments, SRS counts and history through refresh and reconstruction. **FAIL:** level passed totals contradict tiles labelled “Guru’d.” This packet does not close any whole inventory ID or claim full parity. The approved [plan](plan.md) remains the pre-execution record.

## Product, safety and provenance

- Executed app: `52a1238f44e4ce27b255b495620c7e4f89539247`, not later documentation/test packaging commits.
- Built and independently verified installed `WaniKani.debug.dylib` SHA256: `75426adf5e063f9b5f0d7efe8b59353d21eb136a078935449482d591b8f93324`.
- Device: `6477733E-EFE8-47A0-B003-E122FE2F4E22`, WaniKani Review Count QA 20261006, iPhone 17, iOS 26.0.1 (23A8464), portrait. Screenshots are original 1206×2622 fixture pixels; all 22 were reopened before commit.
- Fresh namespace: `empty-returning-account-manual-20261006`, ordinary `emptyQueues`. No diagnostic selector, clock override, reset, namespace deletion or direct persistence edit.
- Prior owned PID 28588 was terminated only for the authorized install. Root preserved the prior 7160 binary before installation. All prior namespaces were left untouched.
- No Lesson, Review or Extra Study answer was entered; no material editor, setting, token, subscription or Community write was performed. Only read-only local refresh/navigation was exercised. No owner browser tab was selected; no owner-account screenshot was captured.

Actual process argv and only the three allowlisted fixture environment guards were inspected before input after every launch:

| Guard check UTC | PID | Appearance / text argument |
| --- | --- | --- |
| 21:25:59 | 34724 | Light, `UICTContentSizeCategoryL` |
| 21:34:48 | 37965 | Dark, `UICTContentSizeCategoryL` |
| 21:35:27 | 38171 | Dark, `UICTContentSizeCategoryAccessibilityM` |

Each argv contained `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario emptyQueues -UIPreferredContentSizeCategoryName` followed by the table's category. Each actual process had `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, and `WANIKANI_UI_TEST_RUN_ID=empty-returning-account-manual-20261006`. No complete environment dump was retained.

Fixture clock is January 15, 2025 at 16:00 UTC, not the October wall clock in the status bar. New York display time is 11:00 AM; full sync is 15:55 UTC / 10:55 AM. Relative “Today” and “in 1 hour” refer to that admitted fixture clock. Future Fixture subjects are synthetic, not official WaniKani content.

## Manual test log

All rows use the product/device/namespace above. Times are UTC on October 6. P-links are the durable captures below; screenshots supplement these interaction steps, not replace them. W1–W3 are rendered public references in the plan and final comparisons below. “Pass” here means the stated bounded fixture check only.

| Time / inventory IDs | Exact interaction and expectation | Observed result / evidence |
| --- | --- | --- |
| 21:26, TODAY-001/003/005/006 | Fresh launch → inspect Today before any refresh. Expect zero availability but future timing. | 0 Lessons / 0 Reviews; 0 recommended / Advanced; Upcoming in 1 hour. Both count cards remain enabled. Pass, [P1](simulator/TODAY-001-003-006-zero-now-light-default.png), W1. |
| 21:26–21:27, TODAY-007/008 | Swipe Today down through both forecast periods; read all incoming and cumulative rows. | Noon 3 new / 2 priority / 3 total; 1 PM 12 / 4 / 15; 2 PM 2 / 0 / 17; 5 PM 3 / 1 / 20. 0 available now; 20 by next 24h. Five days Jan15–19: new 20/0/4/0/2, priority 7/0/2/0/1, total 20/20/24/24/26. Pass, [P2](simulator/TODAY-007-future-hours-light-default.png), [P3](simulator/TODAY-008-five-days-light-default.png), W1. |
| 21:27, TODAY-034 | Tap Jan17 forecast row → inspect sheet → Done. Expect hourly future drill-down and return. | Fri Jan17 sheet: New4 / Priority2 / Total24; 11 AM 4 new / 2 priority / 24 total. Done returned to Today. Pass, [P4](simulator/TODAY-034-future-day-light-default.png), W1. |
| 21:27–21:28, LESSON-001/024 | Today → enabled Lessons0 card → inspect → Return to Today. | “0 lessons • 0 quiz questions”; “No lessons available”; guidance points to future Reviews / Recent Lessons. No gradeable subject. Return worked. Pass, [P5](simulator/LESSON-024-empty-light-default.png). No exact official empty Lesson state observed in W1–W3. |
| 21:28, REVIEW-001/019 | Today → enabled Reviews0 card → inspect → Return to Today. | “No reviews are ready yet.” Guidance points to next review time. Wrap Up disabled; Last Answers labelled no answers in AX. No question/completion. Return worked. Pass, [P6](simulator/REVIEW-019-empty-light-default.png). Exact live empty Review route unobserved. |
| 21:29, TODAY-009/012/021/022, PROGRESS-002/005/007 | Today → View level details → inspect level, SRS table and scroll activity before refresh. | Current level4; sync10:55 AM. Level4 passed counts0/17 radicals,0/8 kanji,0/0 vocabulary. SRS10/12/3/1/0; R/K/V =6/4/0,4/8/0,3/0/0,1/0/0,0/0/0. Completed18 / Previous14, correct91% /95%, Days Studied2. Count retention passes, but level passed semantics fail later below. [P7](simulator/PROGRESS-002-005-retained-light-default.png), [P8](simulator/PROGRESS-007-retained-history-light-default.png), W2/W3. All-time32 was supplied by the handoff, not independently exposed in this manual route. |
| 21:30–21:31, SUBJECT-005/034/038 | Settings → Search → hardware input Ground → Search → confirmed result100 → Progress jump. | Ground is Radical Level1; “This subject is not yet unlocked in your account.” No assignment/SRS/dates or Lesson availability. Synthetic default note/Floor remains, untouched. Pass for locked assignment presentation, [P9](simulator/SUBJECT-005-034-ground-locked-light-default.png). W2 supports locked versus Lesson distinction, not this subject's live state. |
| 21:32, SUBJECT-005/034 | Back → replace query Part → Search → select result ID10, not302/306 → Progress. | Part Kanji Level1; Apprentice2; unlocked Jan13 11 AM, Lessons started Jan14 11 AM, next Jan15 1 PM. Pass for assignment contract, [P10](simulator/SUBJECT-034-part-retained-light-default.png). Existing readings AX still includes literal “None”; no full detail-content parity claim. |
| 21:32, SUBJECT-005/034 | Back → query Future Fixture22 → Search → confirmed result22 → Progress. | Radical Level4, Apprentice3; same unlocked/start dates, next Jan15 noon. Synthetic-content disclaimer visible. Pass for earliest future assignment, [P11](simulator/SUBJECT-034-future-22-light-default.png). |
| 21:33, TODAY-033, EXTRA-001/002/003/004/005 | Back → Search Done → Settings Extra Study. Inspect hub only, then Today tab. | Recent Lessons10 of10; Mistakes3 in last24h; Burned0 of0 disabled. No mode started. Pass for retained hub availability only, [P12](simulator/EXTRA-001-005-retained-light-default.png). No fresh Extra website observation in this slice. |
| 21:33, TODAY-016, PROGRESS-013 | Today Refresh once → read full AX → View level details. | 0/0, in1hour and every forecast bucket unchanged; Extra10/3/0 retained. Progress re-entry retained level4, sync10:55, zero passed counts, SRS10/12/3/1/0, completed18 and Days2. Pass for no-loss projection, not passed-credit semantics. No separate refresh PNG; compare P1–P8 with restored P14/P21/P22. |
| 21:33–21:34, PROGRESS-002, TODAY-009 | Expand Level4 item breakdown and swipe to assigned items, without Refresh first. Expect passed totals and tiles to agree. | **FAIL:** totals0/17 and0/8 coexist with “Guru’d” Think14, Give15, Torture16 and future radicals24/25/26/28 etc. Locked catalog duplicates also appear separately. Preserved [P13](simulator/PROGRESS-002-gurud-tile-contradiction-light-default.png) against P7 and notified integrator. Root authorized finishing only read-only checks. One subsequent Refresh Progress produced no AX change; it did not repair the contradiction. W2 expressly requires permanent Guru credit. |
| 21:34–21:35, TODAY-001/006, LESSON-024, REVIEW-019 | Terminate34724 → relaunch same namespace Dark/Default37965 → inspect Today → Lessons card → Reviews tab. | Today0/0/in1hour restored. Same genuine empty Lessons and Reviews, readable messages and return controls. No grading. Pass for bounded restoration/appearance, [P14](simulator/TODAY-001-006-restored-dark-default.png), [P15](simulator/LESSON-024-empty-dark-default.png), [P16](simulator/REVIEW-019-empty-dark-default.png). |
| 21:35–21:36, TODAY-001/006/007 | Terminate37965 → relaunch same namespace Dark/AXM38171 → inspect Today → swipe to hourly rows. | 0/0/in1hour restored; labels wrap; Refresh scrolls into view. All four hourly rows remain readable, total20. Pass for sampled large-text presentation, [P17](simulator/TODAY-001-006-restored-dark-axm.png), [P18](simulator/TODAY-007-future-hours-dark-axm.png). |
| 21:36, LESSON-024, REVIEW-019 | Lessons tab → inspect; Reviews tab → inspect. | Empty explanations and Return to Today fit and remain readable at AXM, no gradeable item. Pass for appearance/re-entry, [P19](simulator/LESSON-024-empty-dark-axm.png), [P20](simulator/REVIEW-019-empty-dark-axm.png). Return buttons were actually tapped in Light, not retapped in every appearance. |
| 21:36–21:37, PROGRESS-005/007 | Progress tab → inspect freshness → swipe stacked stage rows through Burned → scroll Review Activity → Today tab. | Level4/sync10:55; all five totals10/12/3/1/0 in AX, stacked labels/counts readable through scrolling, Burned0 inspected; completed18/Previous14 retained. Today0/0/in1hour on final return. Pass for bounded retention/AXM sample, [P21](simulator/PROGRESS-005-retained-dark-axm.png), [P22](simulator/PROGRESS-007-history-dark-axm.png). Level-credit failure remains. |

## Capture timestamps

| Capture | UTC | Capture | UTC |
| --- | --- | --- | --- |
| P1 | 21:26:22 | P12 | 21:33:11 |
| P2 | 21:26:42 | P13 | 21:34:16 |
| P3 | 21:27:17 | P14 | 21:34:58 |
| P4 | 21:27:39 | P15 | 21:35:11 |
| P5 | 21:27:58 | P16 | 21:35:22 |
| P6 | 21:28:21 | P17 | 21:35:42 |
| P7 | 21:29:00 | P18 | 21:36:13 |
| P8 | 21:29:34 | P19 | 21:36:23 |
| P9 | 21:31:52 | P20 | 21:36:33 |
| P10 | 21:32:17 | P21 | 21:37:04 |
| P11 | 21:32:45 | P22 | 21:37:34 |

## Final rendered website comparison

The same public Helium Incognito guide tab was used after native interaction. No owner Part/Dashboard tab was selected. Browser screenshots were viewed inline; this native Computer Use interface supplies no documented durable export. The written references here and in the plan are the retained website evidence.

| Reference / final UTC | Actual rendered observation and sequential native comparison | Verdict / limitation |
| --- | --- | --- |
| W3, 21:37 | [Reviews Completed](https://knowledge.wanikani.com/widgets/reviews-completed/) remained at Today: large11 Reviews Completed / Today with artwork, divider and Yesterday30; current-day period explanation above, Past7Days below. Compared with native18/14, prominent totals, current/previous labels and scrollable large text. | Native preserves current-versus-prior history distinction, uses fixture values and combines correctness in the same card. Exact zero-due/history composite is not shown by the guide. No other period acceptance. |
| W2, 21:38 | [Level Progress](https://knowledge.wanikani.com/widgets/level-progress/) reopened and paged through rendered category card9/27,3/45,0/134, green level-up requirement, passed complete/incomplete banners and final permanent-Guru paragraph. Compared with native vertical category bars/expandable grid and zero counts versus Guru’d labels. | Native stacking is an iPhone adaptation; **passed-credit semantics do not match**, not an adaptation. Synthetic locked duplicates and actual assigned tiles must not conceal the contradiction. No live regression/account mutation was performed. |
| W1, 21:38–21:39 | [Review Forecast](https://knowledge.wanikani.com/getting-started/widgets/review-forecast/) reopened and paged to green incoming-day bars with cumulative totals, zero-addition day retaining269, hourly drill-down, then all-empty illustration and period configuration illustration. Compared with native explicit new/total/priority rows, green bars and Jan17 modal. | Semantic distinction between incoming and cumulative workload matches the fixture check. Native modal with Done replaces webpage drill-down; larger text stacks priority labels. Guide's entirely empty forecast prompt is different from this returning persona with future reviews. No live composite, loading/error transition or mobile website viewport was verified. |

One address-bar `typeText` lost its first character and briefly navigated to a Google search/CAPTCHA page. No CAPTCHA was interacted with. Pasting the exact already-observed official URL recovered navigation. That transient browser AX exposed network diagnostic metadata; none is reproduced in this repository packet. Therefore the report does not make an unqualified claim that no sensitive diagnostic data ever appeared in tool output. No credentials or owner-account content were observed or committed.

## Appearance, accessibility and remaining limits

| Screen family | Light / Default | Dark / Default | Dark / Accessibility Medium |
| --- | --- | --- | --- |
| Today zero availability / next review | Inspected and captured | Inspected and captured after relaunch | Inspected and captured after relaunch |
| Hourly forecast | Inspected and captured | AX present; no separate visual pass | Scrolled, inspected and captured |
| Five-day forecast / day sheet | Inspected, Jan17 opened/Done, captured | Not visually re-exercised | Not visually re-exercised |
| Empty Lessons / Reviews | Both inspected/captured; returns tapped | Both inspected/captured | Both inspected/captured |
| Progress level / item tiles | Inspected/captured; semantic FAIL | Not visually re-exercised | Header/level read; tiles not expanded |
| SRS table / review history | Inspected/captured | Not visually re-exercised | Stacked rows/history inspected/captured |
| Assigned/locked subject detail | Three details inspected/captured, Back/Progress jump | Unverified | Unverified |
| Extra mode hub | Inspected/captured, no practice | Unverified | Unverified |

Manual taps, swipes, Search hardware input, Back, Done, Return to Today, tabs and refresh worked for the logged routes. No software-keyboard interaction was claimed. No exact touch-target, contrast-ratio or whitespace measurement was performed. Native AX labels exposed state/counts and disabled controls, but this is not spoken VoiceOver evidence. Portrait only was exercised; other device/orientation combinations remain unverified. Scroll-edge occlusion behind the floating tab bar is visible in captures; content was reached by scrolling, not assumed readable beneath the bar. Days Studied's literal “Since 2023 M12 12” formatting remains an observed presentation concern, not a passed formatting check.

Spoken iOS VoiceOver remains **blocked-verification**: no physical device was available, and Apple's [accessibility testing guidance](https://developer.apple.com/documentation/accessibility/performing-accessibility-testing-for-your-app) directs VoiceOver testing to a physical device because Simulator does not support it in this installed workflow (Xcode26.0.1/17A400). No host VoiceOver substitute or infrastructure campaign was attempted.

## Technical Analysis and handoff

This audit separates current availability from future assignments, SRS, historical activity and permanent passed credit. The first four projections survive this fixture's empty due queue. The passed-credit projection is internally inconsistent: the root reported that seeded `passedAt` is nil while tile state also recognizes current SRS≥Guru; manual P7/P13 demonstrates the resulting contradiction. Fix and repeat that boundary before any related parity promotion. P10's existing “None” reading AX and P8's date formatting receive no cleanup or pass from this slice.

Evidence types: **Website observed through Computer Use** W1–W3 before/after; **Simulator manually exercised** rows above; **Automated XCUITest** none by QA; **Unit/integration test** root-attributed 12 methods / 17 executions passed in run 89364, not independently rerun; **Static/code inspection** root's seed diagnosis, distinct from the manual failure. No app source changed here. Loading/error/rate-limit diagnostics, live owner mutations, exact live composite, full per-family appearance matrix and comprehensive accessibility remain outside this packet.

Exclusive UI/Simulator/Helium lease released at approximately 21:39 UTC before report writing. Exit state: installed 52a product/hash unchanged, PID 38171, same namespace, Dark/AXM, Today 0/0 and in 1 hour, device booted. Helium selected the public Review Forecast guide near its all-empty/configuration illustrations. No push; no live account mutation; no prior evidence/namespace removed. Follow-up: repair passed-credit seed/reader consistency and manually repeat the failed level boundary on a separately committed build.
