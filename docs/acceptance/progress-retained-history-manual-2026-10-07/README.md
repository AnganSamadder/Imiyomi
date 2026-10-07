# Retained Progress activity — independent manual baseline

## Result and boundary

Partial, not parity complete. Five retained-history diagnostic modes were manually exercised on committed product `75fbe38b83c6a7aa58039a8e4fb0a9b82f518800`. Their Today comparison or empty/error state was inspected in Light/Default, Dark/Default, and Dark/Accessibility Medium. The tested missing-data boundaries preserved counts without fabricating accuracy. Toolbar Refresh recovered a typed read failure.

Three visible gaps remain:

- **PROGRESS-016/034/036:** Days Studied's Void color picker wraps “Automatic” as “Auto-” / “matic” at Accessibility Medium. The adjacent “Matcha” value did not split in the observed state.
- **PROGRESS-011/013:** the loaded-state error card has no local Retry control. Recovery was performed with the existing toolbar **Refresh**, not an invented Retry.
- **PROGRESS-014/028/030:** the annual Heat Map aggregate wraps “Reviews” as “Re-” / “views” beside the 5,577 total at Accessibility Medium.

Fresh final public comparison is incomplete: Reviews Completed's Today illustration and Days Studied's introductory semantics were reobserved, but Correct Percentage and Heat Map navigations rendered blank content. Their pre-observations remain valid; they do not count as final observations. No parent inventory verdict is promoted.

## Provenance and safety

- Device: `6477733E-EFE8-47A0-B003-E122FE2F4E22`, WaniKani Review Count QA 20261006, iPhone 17, iOS 26.0.1 / 23A8464, portrait 402 × 874 points.
- Root built and installed the committed Debug product before this lease. I independently checked installed `WaniKani.debug.dylib` SHA-256: `dfec9f86792daf66109ca6197a8c972b691e2fa6d0ff8069376e3f5133df4a9a`.
- Installed bundle: `/Users/angansamadder/Library/Developer/CoreSimulator/Devices/6477733E-EFE8-47A0-B003-E122FE2F4E22/data/Containers/Bundle/Application/5FAB6A05-D142-47B7-A2B6-E44578CDD535/WaniKani.app`.
- No build, automated test, installation, reset, namespace erasure, regular study acceptance, material save, Community mutation, owner-tab selection, or live-account write was performed by this QA slice.
- Launches used `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, and the exact namespace in `WANIKANI_UI_TEST_RUN_ID`. Actual process argv and those three allowlisted environment fields were inspected after each launch. No full environment, token, cookie, email, subscription data, or private page was recorded in this packet.
- Audit exception: for PID 6767, the guard-reading command and following swipes were in the same tool execution. All three guards and correct argv were returned, but their output was not separately reviewed before those swipes. All other launches had a separate guard-inspection response before input.
- Input was manual, using dedicated Simulator taps/swipes and Computer Use observations. Screenshots were captured from the explicit device after interactions. No XCUITest action or screenshot is claimed as manual evidence.
- This Progress diagnostic repository intentionally differs from ordinary account data. Today seen during tab navigation is not account-coherence proof. No production persistence failure or complete owner review history was tested.

## Launch ledger

All core launches used `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario activeMidLevel -FixtureInitialProgress -FixtureProgressCorrectPercentage -FixtureProgressRetainedActivity MODE`.

Default text used `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryL`; AXM used `UICTContentSizeCategoryAccessibilityM`. Appearance was changed with Simulator UI configuration, not the owner's settings. Dark/Default was an in-process appearance change, not a relaunch.

| Mode / namespace suffix | First PID, Light/Default | Same-namespace Dark/AXM PID | Date/time UTC |
| --- | --- | --- | --- |
| missingCatalog | 3670 | 4555 | 2026-10-07 07:12:32 / 07:16:13 |
| unknownCurrent | 5486 | 6767 | 07:19:05 / 07:22:44 |
| unknownPrevious | 7804 | 8734 | 07:24:49 / 07:27:52 |
| emptyLocalHistory | 9218 | 9635 | 07:29:34 / 07:30:52 |
| refreshReadFailsOnce | 9837 | 11699 | 07:31:42 / 07:38:26 |
| longHistory | 12276 | 14161 | 07:40:56 / 07:49:40 |
| originMissing | 14887 | 15110 | approximately 07:52–07:53 / 07:53:28 |

Core namespaces are `progress-retained-MODE-20261007`. The last two are `progress-retained-longHistory-20261007` and `progress-retained-originMissing-20261007`.

Long history used only `-FixtureProgressLongHistory` after the common authenticated/initial-Progress flags; missing origin used only `-FixtureProgressAccountOriginMissing`. Neither combined these with retained-activity or CorrectPercentage selectors.

Core diagnostics use January 15, 2025 16:00 UTC and UTC calculation boundaries. The visible device-formatted freshness was January 15, 2025 at 10:55 AM New York. **Long history is different:** its profile starts January 1, 2024 and references August 20, 2026 with a New York calendar; its visible freshness was August 19, 2026 at 11:55 PM. An initial concern that 811 days exceeded a January 2025 lifetime was withdrawn after this distinction was confirmed. Do not treat that concern as a defect or reinterpret long history using the core diagnostic clock.

## Manual steps and observed results

The app opened Progress through the explicit initial-route flag. On this portrait device, toolbar Refresh was tapped around (350,80), Today around (65,825), and Progress around (265,825). Vertical swipes generally ran from (280,740) to (280,250), with shorter reverse swipes to expose complete cards. Final visible state and accessibility output, not the gesture alone, determined the result.

| Case / IDs / official reference | Exact journey and expected boundary | Observed result |
| --- | --- | --- |
| missingCatalog; PROGRESS-007/012/015/016/017/023/035/036; W1–W4 | Read top coverage → swipe to Today → change Dark → scroll Days and Heat Map → toolbar Refresh → Today → Progress → terminate/relaunch same namespace AXM → scroll the same families. Expected counts survive absent subject details; neither period invents accuracy. | Today 2 / previous 1; both percentages unavailable with separate period-specific missing-question explanations. Days 2, account created Jan 16, 2024, retained-history caveat. January Heat Map reviews 3 / lessons 0, activity on 14/15. Values survived Refresh and reconstruction. AXM picker wrapping failed. |
| unknownCurrent; PROGRESS-015/017/023/031/035; W1/W2 | Read Today in Light → Dark and Refresh → scroll Days/Heat Map → Today/Progress → same-namespace AXM relaunch → scroll counts then explanation. Expected only current accuracy unavailable. | Current —, previous 100%, counts 2/1; current missing-question explanation, no fabricated current learning-zone advice. Default Dark lower Days 2 / Jan 16 origin and January Heat Map 3/0 observed inline. The Today/Progress taps were batched; only the returned Progress state was independently observed, not the intervening departure. |
| unknownPrevious; PROGRESS-015/017/023/031/035; W1/W2 | Same sequence, with Today departure separately observed; AXM scroll further to previous-period explanation. | Current 67%, previous —, counts 2/1. Current below-zone advice and separate previous missing-question explanation. Default Dark Days 2/Jan 16 origin observed; Heat Map Jan 14/15 visible, lower totals partially beneath the tab bar during that visit. |
| emptyLocalHistory; PROGRESS-009/010/012; W1/W3 | Read top and empty message Light → Dark Refresh → scroll bottom → Today then Progress → same-namespace AXM relaunch and scroll empty message. Expected an older account with no retained events, not new-user encouragement. | Level 1, “No retained activity,” explicit missing local review/lesson-start coverage; never “Ready to begin.” No fabricated Days counter or Heat Map. Study Streak unavailable below. Origin metadata is a source prerequisite, not a rendered date in this state. |
| refreshReadFailsOnce; PROGRESS-011/013/015/017/023; W1/W2 | Initial Today → toolbar Refresh → inspect retained counts → scroll top error Light then Dark → toolbar Refresh → scroll recovered counts/Days/Heat Map → Today/Progress → AXM same-namespace relaunch → Refresh to reproduce → Refresh to recover. | Initial/recovered Today 2/1 and 67%/100%; failure reads “Showing the last loaded progress” and “Saved review activity is missing a completion date.” Retained counts remain. No local Retry. Toolbar Refresh removes error; Days 2 and January 3/0 remain. This fail-once contract restarts per repository instance, so its recurrence after process reconstruction is expected, not a persisted-fault-consumption claim. |
| longHistory; PROGRESS-014/016/017/022/024/028/030/036; W1/W3/W4 | Scroll Days → Add Period → choose All Time → read card → scroll Heat Map → month menu, scroll to Jan 2025 → tap Jan 15 → inspect locked result → scroll up, next-month arrow → Dark → AXM relaunch → inspect All Time → return Heat Map → Year View and scroll annual totals. | Days 811/Jan 1,2024. All Time 10,687, no previous or accuracy tile, retained-only subtitle. January 2976 reviews/1 lesson; locked Jan 15 =94/0 with Unlock visible. February 0/0 and “No retained activity in this period.” February selection and All Time survived reconstruction. Year 2025 total 5,577/6; AXM Reviews label splits. Annual grid was horizontally positioned near December; full annual horizontal navigation and rolling Past Year were not exercised. |
| originMissing; PROGRESS-016/036; W3 | Separate fresh selector, scroll Days Light → Dark → terminate/relaunch same namespace AXM → scroll complete card. | Days 19 and “Account start date unavailable” in all three appearances; no inferred creation date. AXM Automatic wrap repeats. This is a separate legacy diagnostic, not the five core modes or long-history totals. |

No software or hardware answer entry was needed. Keyboard behavior is not verified by this slice. Add Period changed only local diagnostic widget configuration; month/day/year selection and fixture configuration restoration were the only local UI-state mutations.

## Appearance and accessibility scope

| Family | Light/Default | Dark/Default | Dark/AXM |
| --- | --- | --- | --- |
| Core missing/partial-accuracy Today cards | All three missing/partial modes | All three | All three; explanations reached with scrolling |
| Empty retained-history message | Observed | Observed | Observed |
| Typed refresh error | Observed | Observed | Observed |
| Recovered read-failure counts | Initial/retained before recovery | Recovery observed | Recovery observed after relaunch |
| Core Days / Heat Map | Not separately audited at lower position | Four nonempty modes sampled; unknownPrevious Heat Map lower edge incomplete | missingCatalog only |
| Long-history All Time | Observed | Not separately inspected | Observed after relaunch |
| Long-history calendar | Dense January and locked day | Empty February | Restored February heading and annual 2025 aggregate |
| Missing-origin Days | Observed | Observed | Observed after relaunch |

This is not a full per-mode, per-widget, per-period appearance cross-product. Six seeded period cards were scrolled through, but not every card/theme/control was independently audited. No landscape, other device size, measured minimum touch target, numeric contrast calculation, or measured whitespace pass is claimed.

Observed controls were reachable by tap/swipe; readout labels and period-specific explanations were exposed to accessibility inspection. The calendar's native accessibility tree was intermittently missing during the annual-view visit even while screenshots and dedicated Simulator gestures worked; no spoken or focus-order pass follows from those screenshots. Spoken iOS VoiceOver remains unverified: the installed Simulator path does not provide supported spoken VoiceOver testing, and Apple's physical-device requirement remains the documented blocker. Host VoiceOver was not substituted.

## Rendered official website comparison

All pages were opened read-only in Helium's existing **public Incognito Knowledge tab**, never the inactive owner Dashboard/subject tabs. No authentication or live widget/account action was used. Browser screenshots were inline observations; the documented native Computer Use interface provided no durable screenshot export, so no unsupported export or private browser capture was attempted.

| Ref | Official URL | Fresh pre-observation, 2026-10-07 UTC | Final sequential comparison |
| --- | --- | --- | --- |
| W1 | https://knowledge.wanikani.com/widgets/reviews-completed/ | 07:11–07:12: white article under cyan guide header; Today illustration large 11/current label with Yesterday 30 below divider. Rendered accessibility article lists seven periods and All Time from account creation. | After native checks, before 07:55:33: same Today illustration reobserved. Native keeps current/previous labels but places count and accuracy tiles together; All Time is explicitly retained-only and lacks previous/accuracy tiles. Attempt to click offscreen All Time image failed, so no fresh final All Time illustration claim. |
| W2 | https://knowledge.wanikani.com/widgets/correct-percentage/ | 07:11–07:12: rendered 89% This Month / previous 10% illustration and learning-zone explanation; article describes 85–95 and above/below guidance. | URL navigation succeeded but blank page persisted; fresh final visual comparison **blocked**. Native unavailable-period semantics are a data-coverage adaptation, not a live official unavailable-state observation. |
| W3 | https://knowledge.wanikani.com/widgets/days-studied/ | 07:11–07:12: green spaceship illustration 0113, Total Days Studied, Since Aug 15, 2012; article says at least one lesson/review day since account creation. | Rendered introductory article reobserved during 07:55:33–14:25:23 interval: same account-origin semantics and independent void/follower color choices. Illustration scroll attempt timed out; final illustration itself unverified. Native intentionally labels recorded days and coverage rather than complete account lifetime. |
| W4 | https://knowledge.wanikani.com/widgets/heat-map/ | 07:11–07:12: actual 2024 annual illustration, pink intensities, month columns/weekdays, Reviews 2574/Lessons 248. Rendered article describes month/year, narrow labels, last 365 days, day-lock and navigation. | Address reached Heat Map but final content remained blank at 14:25:23; fresh final comparison **blocked**. Native month selection/day lock was exercised; narrow annual adaptation and aggregate layout remain partial. |

The clock was read at 07:55:33 and then 14:25:23 around the final browser timeout/recovery sequence. Exact intermediate minutes are unknown and are not reconstructed. The browser was left on the public Heat Map URL with blank content. No browser configuration or OS security setting was changed.

The guides provide rendered reference illustrations, not live authenticated missing-catalog, corrupt-history, offline, empty-retained-history, or refresh-error states. These states were fixture-verified only. Native rounded cards, semantic tiles, retained-coverage wording, vertical scrolling, and tap-to-lock are deliberate adaptations; incomplete data and the three visual/recovery gaps prevent a parity verdict.

## Screenshot ledger

All 39 original PNGs are 1206 × 2622, from the device and product above, captured on 2026-10-07. Filename appearance/fixture suffixes map to the launch ledger. Each file was reopened and visually reviewed after capture; images were not edited. Timestamps below are the UTC shell timestamps immediately before capture, not fixture-clock dates.

| UTC | Screenshot |
| --- | --- |
| 07:16:40 | [PROGRESS-007-missingCatalog-coverage-dark-axm.png](simulator/PROGRESS-007-missingCatalog-coverage-dark-axm.png) |
| 07:13:12 | [PROGRESS-007-missingCatalog-coverage-light.png](simulator/PROGRESS-007-missingCatalog-coverage-light.png) |
| 07:31:42 | [PROGRESS-009-emptyLocalHistory-dark-axm.png](simulator/PROGRESS-009-emptyLocalHistory-dark-axm.png) |
| 07:30:17 | [PROGRESS-009-emptyLocalHistory-dark.png](simulator/PROGRESS-009-emptyLocalHistory-dark.png) |
| 07:30:00 | [PROGRESS-009-emptyLocalHistory-light.png](simulator/PROGRESS-009-emptyLocalHistory-light.png) |
| 07:39:10 | [PROGRESS-011-refreshReadFailsOnce-error-dark-axm.png](simulator/PROGRESS-011-refreshReadFailsOnce-error-dark-axm.png) |
| 07:34:13 | [PROGRESS-011-refreshReadFailsOnce-error-dark.png](simulator/PROGRESS-011-refreshReadFailsOnce-error-dark.png) |
| 07:33:45 | [PROGRESS-011-refreshReadFailsOnce-error-light.png](simulator/PROGRESS-011-refreshReadFailsOnce-error-light.png) |
| 07:33:00 | [PROGRESS-011-refreshReadFailsOnce-retained-light.png](simulator/PROGRESS-011-refreshReadFailsOnce-retained-light.png) |
| 07:32:27 | [PROGRESS-013-refreshReadFailsOnce-before-light.png](simulator/PROGRESS-013-refreshReadFailsOnce-before-light.png) |
| 07:40:01 | [PROGRESS-013-refreshReadFailsOnce-recovered-dark-axm.png](simulator/PROGRESS-013-refreshReadFailsOnce-recovered-dark-axm.png) |
| 07:36:08 | [PROGRESS-013-refreshReadFailsOnce-recovered-dark.png](simulator/PROGRESS-013-refreshReadFailsOnce-recovered-dark.png) |
| 07:48:33 | [PROGRESS-014-longHistory-dense-january-light.png](simulator/PROGRESS-014-longHistory-dense-january-light.png) |
| 07:49:40 | [PROGRESS-014-longHistory-empty-february-dark.png](simulator/PROGRESS-014-longHistory-empty-february-dark.png) |
| 07:19:05 | [PROGRESS-014-missingCatalog-heatmap-dark-axm.png](simulator/PROGRESS-014-missingCatalog-heatmap-dark-axm.png) |
| 07:15:38 | [PROGRESS-014-missingCatalog-heatmap-dark.png](simulator/PROGRESS-014-missingCatalog-heatmap-dark.png) |
| 07:37:47 | [PROGRESS-014-refreshReadFailsOnce-heatmap-dark.png](simulator/PROGRESS-014-refreshReadFailsOnce-heatmap-dark.png) |
| 07:41:51 | [PROGRESS-016-longHistory-days-light.png](simulator/PROGRESS-016-longHistory-days-light.png) |
| 07:18:34 | [PROGRESS-016-missingCatalog-days-dark-axm.png](simulator/PROGRESS-016-missingCatalog-days-dark-axm.png) |
| 07:14:57 | [PROGRESS-016-missingCatalog-days-dark.png](simulator/PROGRESS-016-missingCatalog-days-dark.png) |
| 07:37:16 | [PROGRESS-016-refreshReadFailsOnce-days-dark.png](simulator/PROGRESS-016-refreshReadFailsOnce-days-dark.png) |
| 07:51:04 | [PROGRESS-017-longHistory-allTime-dark-axm.png](simulator/PROGRESS-017-longHistory-allTime-dark-axm.png) |
| 07:43:40 | [PROGRESS-017-longHistory-allTime-light.png](simulator/PROGRESS-017-longHistory-allTime-light.png) |
| 07:48:55 | [PROGRESS-024-longHistory-locked-day-light.png](simulator/PROGRESS-024-longHistory-locked-day-light.png) |
| 07:52:17 | [PROGRESS-028-longHistory-year-dark-axm.png](simulator/PROGRESS-028-longHistory-year-dark-axm.png) |
| 07:17:07 | [PROGRESS-035-missingCatalog-today-dark-axm.png](simulator/PROGRESS-035-missingCatalog-today-dark-axm.png) |
| 07:14:03 | [PROGRESS-035-missingCatalog-today-dark.png](simulator/PROGRESS-035-missingCatalog-today-dark.png) |
| 07:13:38 | [PROGRESS-035-missingCatalog-today-light.png](simulator/PROGRESS-035-missingCatalog-today-light.png) |
| 07:24:49 | [PROGRESS-035-unknownCurrent-guidance-dark-axm.png](simulator/PROGRESS-035-unknownCurrent-guidance-dark-axm.png) |
| 07:23:50 | [PROGRESS-035-unknownCurrent-today-dark-axm.png](simulator/PROGRESS-035-unknownCurrent-today-dark-axm.png) |
| 07:20:50 | [PROGRESS-035-unknownCurrent-today-dark.png](simulator/PROGRESS-035-unknownCurrent-today-dark.png) |
| 07:20:22 | [PROGRESS-035-unknownCurrent-today-light.png](simulator/PROGRESS-035-unknownCurrent-today-light.png) |
| 07:29:34 | [PROGRESS-035-unknownPrevious-guidance-dark-axm.png](simulator/PROGRESS-035-unknownPrevious-guidance-dark-axm.png) |
| 07:29:02 | [PROGRESS-035-unknownPrevious-today-dark-axm.png](simulator/PROGRESS-035-unknownPrevious-today-dark-axm.png) |
| 07:26:16 | [PROGRESS-035-unknownPrevious-today-dark.png](simulator/PROGRESS-035-unknownPrevious-today-dark.png) |
| 07:25:35 | [PROGRESS-035-unknownPrevious-today-light.png](simulator/PROGRESS-035-unknownPrevious-today-light.png) |
| 07:54:22 | [PROGRESS-036-originMissing-dark-axm.png](simulator/PROGRESS-036-originMissing-dark-axm.png) |
| 07:53:28 | [PROGRESS-036-originMissing-dark.png](simulator/PROGRESS-036-originMissing-dark.png) |
| 07:53:06 | [PROGRESS-036-originMissing-light.png](simulator/PROGRESS-036-originMissing-light.png) |

Draft filename corrections, before first commit: missingCatalog Days files changed prefix 014→016; missingCatalog Heat Map files 015→014; refreshReadFailsOnce retained-light/error-light/error-dark files 010→011. Suffixes and image bytes stayed unchanged. PROGRESS-035 comparison captures also support 015/017/023/031; their primary 035 prefix denotes the configured Correct Percentage instances, not an isolated proof of configuration controls.

## Technical Analysis

Manual evidence supports retained-count rendering under incomplete catalog data, period-specific unavailable accuracy, explicit empty-history wording, toolbar refresh recovery, same-namespace reconstruction, and sampled lower-widget navigation. It does not prove production SwiftData reads, complete API review history, all statistical calculations, all period/theme permutations, or ordinary account coherence.

No automated tests were run by this QA agent; root's separate focused verification is not counted as manual evidence here. No product code changed. The three defects need a new committed-product manual retest. Remaining safe coverage includes final W2/W4 public rendering, full lower-widget appearance cross-product, rolling-year/annual horizontal navigation, and control-family accessibility beyond the inspected labels. Physical-device spoken VoiceOver is separately blocked.

The exclusive UI lane was explicitly released after the final observation at 14:25 UTC, before report/commit work. Last controlled native process: 15110, namespace `progress-retained-originMissing-20261007`, Dark/AXM Days card; device remained booted and all prior namespaces unchanged. Nothing was pushed.
