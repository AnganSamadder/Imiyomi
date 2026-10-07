# Retained Progress UI repair, manual acceptance

The local Retry and the two label-layout repairs passed the bounded interactions below on committed product `a638abefd10dcde55b968107864a9fdd685b1761`. These are feature-level samples, not complete Progress parity. Final website illustration comparison remains limited.

## Provenance and safety

- Product and isolated branch base: `a638abefd10dcde55b968107864a9fdd685b1761`.
- Branch: `test/progress-retained-ui-manual-20261007`. This packet changes documentation and fixture screenshots only.
- Root supplied an already-installed Debug build, reported exit 0 and an empty complete build log. QA did not build, install, run XCUITest, or rerun unit/integration tests.
- QA independently read installed `WaniKani.debug.dylib` SHA256 `8e3ede9244e82dcc7c571ab9f71229fcf05dc4d3d66bb274ec88a825af6eb722` at 14:35:59 UTC.
- Installed app container: `DD6452C5-63CA-4280-82DE-AF7958A2D237/WaniKani.app`.
- Device: `6477733E-EFE8-47A0-B003-E122FE2F4E22`, WaniKani Review Count QA 20261006, iPhone 17, iOS 26.0.1 / 23A8464. Portrait 402 × 874 points. All 20 original PNGs are 1206 × 2622.
- Session date: October 7, 2026. Log times are UTC. Native status-bar times are New York local time.
- Exclusive UI lease ended about 14:55 UTC. Exit state was PID 25945, long-history namespace, Dark/Accessibility Medium, unlocked annual 2025 totals 5,577 / 6. Helium remained on the public Correct Percentage URL with a blank body.
- All earlier namespaces, binaries, branches and evidence remain preserved. No reset, erasure, study answer, material save, account mutation, credential access, external submission or push occurred. Only synthetic local presentation selections changed.
- Every launch below had actual argv and the three named environment values inspected in a separate completed tool response before subsequent UI input. No other environment values were requested.

Common argv:

```text
-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario activeMidLevel -FixtureInitialProgress
-UIPreferredContentSizeCategoryName SIZE
```

Every process had `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, and its exact `WANIKANI_UI_TEST_RUN_ID`. Default SIZE was `UICTContentSizeCategoryL`; AXM was `UICTContentSizeCategoryAccessibilityM`.

| Actual PID | Fresh or preserved namespace | Additional argv | Appearance / text | Observed reconstruction scope |
|---|---|---|---|---|
| 21137 | Fresh `progress-retained-ui-retry-20261007` | `-FixtureProgressCorrectPercentage -FixtureProgressRetainedActivity refreshReadFailsOnce` | Light / Default | Initial loaded route, typed refresh error, local Retry |
| 21479 | Same retry namespace | Same | Dark / Default | Actual termination/relaunch, failure and local Retry |
| 21851 | Same retry namespace | Same | Dark / AXM, later Light / AXM appearance switch | Actual relaunch, failure and Retry, Days menus |
| 22956 | Same retry namespace | Same | Light / Default | Actual relaunch, independent Days choices restored |
| 23268 | Fresh `progress-retained-ui-long-20261007` | `-FixtureProgressLongHistory` only | Light / Default | Dense-history year navigation |
| 23953 | Same long namespace | Same | Dark / AXM, later Light / AXM switch | Actual relaunch retained annual 2025; monthly/day interactions |
| 25069 | Same long namespace | Same | Dark / Default | Actual relaunch retained February 2025; annual switch |
| 25945 | Same long namespace | Same | Dark / AXM | Actual relaunch retained annual 2025; month lock and edge Unlock |

These are distinct diagnostic contracts, not an ordinary shared-account coherence audit. The retry probe has incomplete catalog data, a fixed January 15, 2025 16:00 UTC clock and two current / one previous retained reviews. Its second repository read fails once per process; process reconstruction intentionally starts that read counter again. The long-history profile has a different August 20, 2026 reference, New York calendar and January 1, 2024 account origin. Its visible full-sync label is August 19, 2026 at 11:55 PM. Do not reinterpret its 811 recorded days or its 2025 totals using the retry probe's January 2025 clock.

## Acceptance and exact manual log

Native input was purpose-built Simulator taps/swipes. Computer Use supplied live screenshots and accessibility observations. Screenshots support, but do not replace, the steps recorded here. Stable filename prefixes were reconciled against the inventory before commit: day details use PROGRESS-024; month restoration uses PROGRESS-028. Draft prefixes conferred no acceptance.

### R1, PROGRESS-011 / PROGRESS-013, retained error and local recovery

Expected: a typed read failure keeps loaded Progress available, offers a local Retry, and recovers the same retained facts.

At 14:36–14:40, each of the first three processes opened Progress through the admitted initial-route selector. I tapped toolbar Refresh at point 350,80. The card showed `Showing the last loaded progress`, `Saved review activity is missing a completion date.`, and an enabled full-width `Retry`. I tapped the card button, not the toolbar, at 203,395 in Default and 203,548 in AXM. The error disappeared. I swiped upward through level/item cards into Today and read 2 Reviews Completed, 1 Previous Reviews, 67% Correct Percentage, 100% Previous Correct. The below-zone guidance belonged to the current period.

I repeated the failure/recovery after actual Dark/Default and Dark/AXM reconstructions. All three local-button actions passed; headings, cause and button were readable. In the larger card, normal phrase wrapping preserved complete words. Counts were observed after recovery and in the loaded accessibility content, not independently recounted from an official account.

Accessibility exposed a button labeled `Retry Progress refresh` with a retained-content retry hint. Its exposed identifier was the containing `progress-refresh-error`, not the source candidate's proposed distinct identifier. No spoken announcement, focus order, held-request concurrency or second-failure sequence was verified here.

Evidence: error/recovered pairs P01–P06 below. Website error equivalent was not induced or observed. Follow-up is the separate current/previous midnight-boundary audit, not silently covered by these non-boundary facts.

### D1, PROGRESS-016 / PROGRESS-034, menu layout, independent changes and restoration

Expected: complete readable selections at AXM, independent Void and Scene actions, unchanged recorded count, preserved choices across reconstruction.

At 14:40–14:44, I swiped through the six comparison cards to Days, then adjusted the scroll to include its count and both menus. Dark/AXM showed count 2, origin January 16, 2024, retained-coverage caveat, `Automatic` and `Matcha` on separate full-width rows. No Auto-/matic split remained.

I tapped Automatic at 130,644. Its menu visibly showed selected Automatic and Deep Space. Selecting Deep Space at 149,630 changed only Void; live AX and pixels still showed Matcha and count 2. I tapped Matcha at 130,714, read selected Matcha and Sakura, then chose Sakura at 130,698. Live pixels showed a purple background and pink scene, while live AX retained Deep Space, Sakura, count 2, origin and caveat. Deep Space fit on one line. Switching Simulator appearance to Light kept those live values and stacked controls. Actual PID 22956 reconstruction with Default text restored Deep Space/Sakura/count 2 and returned to the side-by-side menu layout.

P17 supports initial Dark/AXM preview and labels. P18/P19 show the changed Deep Space/Sakura choices together with count 2, origin, retained-coverage caveat and pink scene icons in Dark/AXM and Light/AXM. P20 supports the restored Light/Default preview, labels and caveat. An initial batch-review reading error described P18/P19 as blank previews; individual original-resolution reopening disproved that finding. Both files are unchanged, and their SHA256 values matched the independent reviewer: P18 `e76ca2f269d5718882637aabfd293ce1447c8742c4504810addc36389579c61b`, P19 `46b8508311c4514ae758912712c56064e0bd9a5159ec6d0e9b746c23d47fb919`. No capture or app defect is established by that withdrawn finding.

Both menu families opened and accepted observed choices; live AX gave their roles, current values and different purpose hints. A later point-independent tree read reported 57.33-point control heights for the same AXM menu family in the long-history namespace. That is not a complete target/contrast/VoiceOver audit. No save-failure or four-combination matrix was attempted. No fresh Days website observation was claimed; prior W3 remains the comparison prerequisite.

### H1, PROGRESS-014 / PROGRESS-028 / PROGRESS-030, annual and monthly totals

Expected: unchanged totals and semantics, with full Reviews/Lessons labels at AXM and ordinary-size neighbors.

At 14:44–14:47, I swiped to Heat Map in fresh long-history Light/Default, initially August 2026. I selected Year View at 280,258, then previous-year arrow 53,310 to 2025. A vertical swipe inside the horizontally scrolling grid did not move the outer page; a left-margin swipe did. The annual summary showed 5,577 Reviews and 6 Lessons without wrapping the words. PID 23953 reconstruction retained Year View/2025. Left-margin swipes revealed the same totals on separate readable rows in Dark/AXM, fixing the baseline Re-/views split.

I scrolled back, selected Month View at 119,290 and opened the December 2025 date menu at 200,345. Two upward menu swipes exposed January 2025; selecting it at 157,688 showed the dense month. A left-margin swipe exposed January totals 2,976 Reviews / 1 Lesson, each on its own readable AXM row.

After the day journey below, Next moved January to February 2025. It showed 0 Reviews / 0 Lessons and `No retained activity in this period.` in Light/AXM. Actual PID 25069 Dark/Default reconstruction retained that month and empty state. I scrolled back, switched Year View at 287,273, and again read 5,577 / 6 in Dark/Default. PID 25945 later retained Year View/2025 at Dark/AXM. These are actual process reconstructions, not appearance switches described as relaunches.

Evidence P07–P12 and P16. Fixed-year, menu/arrow, mode and local restoration checks passed within this sequence. Rolling Past Year, full horizontal traversal, theme combinations and all month choices were not repeated. W4 comparison below supports semantics with limited fresh pixels.

### H2, PROGRESS-024 / PROGRESS-030, day and month locks

Expected: selecting a day/month preserves its identity and totals; explicit Unlock restores period totals.

At 14:48–14:50, January's visible day 15 at 202,247 opened and scrolled to a locked summary for Wednesday, January 15, 2025: 94 Reviews / 0 Lessons. Both labels and values were readable Dark/AXM, then Light/AXM. I tapped Unlock at 320,145 and scrolled back to the monthly summary, which restored 2,976 / 1. Next then reached February as above.

At 14:53–14:54, after the final guarded AXM reconstruction, I tapped the visible annual grid heading Dec at 177,309. The locked December 2025 summary displayed 236 Reviews / 0 Lessons, readable without label splitting. A point inspection reported enabled `Unlock`, ID `progress-heatmap-unlock`, frame x278.67,y132.67,width79.33,height34.67 points. A single tap at 320,170, below that reported bottom167.33, removed the locked card. After a margin swipe, annual 2025 totals 5,577 / 6 were visible again.

This edge hit demonstrates that the reported AX frame did not delimit the actual hit area. It does not measure all edges or establish a blanket 44-point target pass. Earlier day inspection similarly reported height34.67. Whole-screen AX tools exposed Heat Map as one group without its child labels even while pixels and direct taps worked; the focused point query exposed Unlock. Keep full traversal and spoken output unverified.

Evidence P13–P15 and the unlocked-month P16. Final month-unlock result was observed live but has no additional durable PNG. No keyboard appeared or text was entered; keyboard-focus acceptance is not applicable to these tapped menus and has not been credited.

## Official Computer Use comparison

Prior discovery and baseline comparisons remain in [the preserved baseline packet](../progress-retained-history-manual-2026-10-07/README.md), product75f and evidence commit9c10d0e6. They are prior observations, not new ones. This follow-up rechecked public guidance after native implementation.

W4, https://knowledge.wanikani.com/widgets/heat-map/, 14:54:29–14:55 UTC. Helium selected the existing public Incognito Knowledge tab. Fresh pixels showed cyan site header, large white title/search area, white article, Heat Map heading and the introduction describing intensity from lesson/review activity. The rendered article AX also exposed month/annual modes, narrow-label abbreviation, four themes, rolling365 meaning, separate period totals, day/month lock behavior and date/arrow navigation. Clicking the offscreen article AX and Page Down left the viewport unchanged; the bounded coordinate follow-up returned `noWindowsAvailable`. Therefore fresh illustration and responsive-pixel comparison did not complete. Native comparison was sequential. Native retained-count caveats and explicit touch Unlock are documented adaptations; stacked AXM totals preserve category order and exact values. No live widget or official transient/error state was exercised.

W2, https://knowledge.wanikani.com/widgets/correct-percentage/, about14:55 UTC. I changed only the selected public tab's address and submitted navigation. The target title and URL resolved, but final screenshot showed a blank gray body and AX had no article. Stopped after this bounded attempt. No new Correct Percentage illustration/guidance credit is claimed; earlier W2 evidence remains prior-only.

Browser images appeared inline but the documented native Computer Use interface provided no durable export path. No shell/browser screenshot workaround or image download was used. This written route/time/structure/limitation record is the durable website evidence. Owner account tabs stayed inactive; their generic titles appeared only in browser chrome. No owner content, token, email, custom note, cookie or subscription detail was inspected, captured or committed.

## Scope and remaining checks

| Family | Light / Default | Dark / Default | Dark / AXM | Light / AXM | Remaining limit |
|---|---|---|---|---|---|
| Typed error + local Retry + recovered facts | pass | pass | pass | not run | Official error and held/double-request behavior unobserved |
| Days selected menu layout | pass after relaunch | not sampled | pass, both menus changed | pass, changed preview and labels | Four combinations and Dark/Default not run |
| Annual 2025 totals | pass | pass | pass and reconstructed | not sampled | Full annual traversal and theme matrix not run |
| Month aggregate/empty neighbor | not separately credited | empty restoration pass | January pass | January/February pass | Not a per-month matrix |
| Locked day and Unlock | not sampled | not sampled | readable day | readable day, center Unlock pass | Whole-tree children and spoken output unverified |
| Locked month and Unlock | not sampled | not sampled | readable December, lower-edge Unlock pass | not sampled | No whole-family appearance cross-product |

All eight parent IDs remain partial. The preserved 75f failure evidence remains historical evidence of the repaired behavior. Complete history, ordinary account coherence, official owner statistics, live mutation results, current/previous midnight boundaries, unsupported appearances/devices/orientations and production persistence failures are outside this packet. No exclusion is requested or approved.

Spoken iOS VoiceOver remains blocked on this Simulator/runtime. Apple's [accessibility testing guidance](https://developer.apple.com/documentation/accessibility/performing-accessibility-testing-for-your-app) directs VoiceOver testing to a physical device; no physical device/audio path was available. Host VoiceOver was not used as a substitute. Pixel inspection is a qualitative readability check, not measured contrast or a native-scale whitespace calculation.

## Evidence manifest

Every file below is an unchanged fixture screenshot, reopened from disk for review. Capture UTC is filesystem capture time, not an invented action timestamp. P labels join the log above; filename prefixes map to stable inventory items. No screenshot alone is counted as a manual test.

| Ref | Capture UTC | File | State result / limitation |
|---|---|---|---|
| P01 | 2026-10-07T14:39:34Z | [PROGRESS-011-retry-error-dark-axm.png](simulator/PROGRESS-011-retry-error-dark-axm.png) | Typed cause and actual local Retry visible |
| P02 | 2026-10-07T14:38:22Z | [PROGRESS-011-retry-error-dark-default.png](simulator/PROGRESS-011-retry-error-dark-default.png) | Typed cause and actual local Retry visible |
| P03 | 2026-10-07T14:37:12Z | [PROGRESS-011-retry-error-light-default.png](simulator/PROGRESS-011-retry-error-light-default.png) | Typed cause and actual local Retry visible |
| P04 | 2026-10-07T14:40:36Z | [PROGRESS-013-recovered-dark-axm.png](simulator/PROGRESS-013-recovered-dark-axm.png) | Recovered 2 / 1 and 67% / 100% visible |
| P05 | 2026-10-07T14:38:58Z | [PROGRESS-013-recovered-dark-default.png](simulator/PROGRESS-013-recovered-dark-default.png) | Recovered 2 / 1 and 67% / 100% visible |
| P06 | 2026-10-07T14:37:45Z | [PROGRESS-013-recovered-light-default.png](simulator/PROGRESS-013-recovered-light-default.png) | Recovered 2 / 1 and 67% / 100% visible |
| P07 | 2026-10-07T14:51:05Z | [PROGRESS-028-february-restored-dark-default.png](simulator/PROGRESS-028-february-restored-dark-default.png) | February 0 / 0 and retained-empty caveat |
| P08 | 2026-10-07T14:47:17Z | [PROGRESS-028-annual2025-dark-axm.png](simulator/PROGRESS-028-annual2025-dark-axm.png) | 2025 5,577 / 6 labels legible |
| P09 | 2026-10-07T14:52:09Z | [PROGRESS-028-annual2025-dark-default.png](simulator/PROGRESS-028-annual2025-dark-default.png) | 2025 5,577 / 6 labels legible |
| P10 | 2026-10-07T14:46:21Z | [PROGRESS-028-annual2025-light-default.png](simulator/PROGRESS-028-annual2025-light-default.png) | 2025 5,577 / 6 labels legible |
| P11 | 2026-10-07T14:50:23Z | [PROGRESS-028-february-empty-light-axm.png](simulator/PROGRESS-028-february-empty-light-axm.png) | February 0 / 0 and retained-empty caveat |
| P12 | 2026-10-07T14:48:38Z | [PROGRESS-028-january-dark-axm.png](simulator/PROGRESS-028-january-dark-axm.png) | January 2,976 / 1 legible |
| P13 | 2026-10-07T14:49:03Z | [PROGRESS-024-day-locked-dark-axm.png](simulator/PROGRESS-024-day-locked-dark-axm.png) | Jan15 94 / 0 and Unlock legible |
| P14 | 2026-10-07T14:49:21Z | [PROGRESS-024-day-locked-light-axm.png](simulator/PROGRESS-024-day-locked-light-axm.png) | Jan15 94 / 0 and Unlock legible |
| P15 | 2026-10-07T14:53:57Z | [PROGRESS-030-month-locked-dark-axm.png](simulator/PROGRESS-030-month-locked-dark-axm.png) | December236 / 0 and Unlock legible |
| P16 | 2026-10-07T14:49:41Z | [PROGRESS-030-unlocked-month-light-axm.png](simulator/PROGRESS-030-unlocked-month-light-axm.png) | January 2,976 / 1 legible |
| P17 | 2026-10-07T14:41:50Z | [PROGRESS-034-days-automatic-matcha-dark-axm.png](simulator/PROGRESS-034-days-automatic-matcha-dark-axm.png) | Days2, origin/caveat and selections visible |
| P18 | 2026-10-07T14:42:48Z | [PROGRESS-034-days-deepspace-sakura-dark-axm.png](simulator/PROGRESS-034-days-deepspace-sakura-dark-axm.png) | Days 2, origin/caveat, pink scene and changed selections visible |
| P19 | 2026-10-07T14:43:16Z | [PROGRESS-034-days-light-axm.png](simulator/PROGRESS-034-days-light-axm.png) | Days 2, origin/caveat, pink scene and changed selections visible |
| P20 | 2026-10-07T14:44:12Z | [PROGRESS-034-days-restored-light-default.png](simulator/PROGRESS-034-days-restored-light-default.png) | Days2, origin/caveat and selections visible |

## Technical Analysis

Problem: baseline manual interaction found undiscoverable retained-error recovery and word-splitting in large-text Days/annual summaries. Source changes alone could not prove the repairs.

Solution: exercise the committed installed UI in two preserved diagnostic namespaces, compare exact before/after facts, reconstruct processes, operate both menu dimensions and lock/navigation controls, and inspect every durable image. This docs-only slice records bounded passes and website/accessibility limits. The worktree and commit-work skills kept the packet isolated and staged by ownership; an unslop edit kept claims tied to observations. Automated evidence here is not run, not a substitute for manual acceptance.
