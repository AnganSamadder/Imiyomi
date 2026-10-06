# Independent manual acceptance

This evidence supports the bounded TODAY-003/004 shared-account repair. It does not promote either whole inventory requirement to verified.

## Provenance

- Observation: October 6, 2026, 11:13–11:17 EDT (15:13–15:17 UTC).
- Installed app commit: `3b14253605f851c04cbffc30fcef9d7cb739b58b`, as verified and handed over by the integration owner; no build, install, relaunch, reset, or appearance change during this QA lease.
- Owner-verified installed dylib SHA-256: `147b04e0a6c160d616092dfbe7b0c9243130b395d68842d752de5f558d0df98d`.
- Device: `67109B9F-D2FE-42FD-83E0-92AAE86306DD`, WaniKani Platform Gate 20260924, iPhone 17, iOS 26.0.1 (23A8464), portrait.
- Fixture: activeMidLevel, namespace `account-coherence-manual-20261006`; one accepted 部 assignment, eleven remaining assignments, current 屋 meaning draft `roof`. Fixture clock is independent of observation date.
- Launch guards and PID 12446 were verified by the integration owner before handover. This reviewer did not independently recapture process environment.
- Appearance: Dark, Accessibility Medium. This lease does not claim Light/Default, rotation, relaunch, or spoken VoiceOver validation.
- Methods: direct manual CUA actions and dedicated Simulator tap/swipe controls; `simctl io screenshot` only for durable captures. No XCUITest interaction.

## Manual log

| ID and time (EDT) | Exact navigation / controls | Expected and observed | Evidence / result |
| --- | --- | --- | --- |
| TODAY-004, 11:13 | Begin at Reviews, 屋 Kanji Meaning with `roof` draft. Cmd+K hides software keyboard. Open Last Answers using its accessibility button. | Draft stays ungraded; history shows accepted 部 reading ブ and meaning part, both correct, Apprentice II → Apprentice III. Larger text wraps without truncating the two rows. | `TODAY-004-QA-01-history-dark-axmedium.png`, captured 11:13:51. Pass for opening retained history. |
| TODAY-004, 11:14–11:15 | Tap accepted 部 Reading history row. Inspect native Part detail, then swipe upward on device from (190,700) to (190,310). Tap Last Answers back button and swipe sheet down from (190,100) to (190,700). | Correct subject detail displays Part, Department/Club, ブ/へ, and mnemonics. Lower study-material fields are reachable. Returning and dismissing sheet restores 屋 and unchanged `roof`. No Add Note/Synonym or grading action used. | `TODAY-004-QA-02-history-detail-dark-axmedium.png`, captured 11:14:12. Identity/navigation pass; separate rendering defect below. |
| TODAY-003, 11:15–11:16 | Tap Today tab at device (64,820). Tap Refresh by accessibility button. Swipe upward from (200,715) to (200,340). | Today has 3 lessons and 11 reviews before and after refresh. Forecast shows 11 available now, 3 Apprentice priority now, then 3 new/14 total at noon, 2 new/16 total at 2 PM, and AX exposes 3 new/19 total at 5 PM. Current versus future counts remain separated. | `TODAY-003-QA-03-forecast-dark-axmedium.png`, captured 11:16:34. Pass for refreshed count and visible forecast hierarchy; future 5 PM row inspected through AX, not this screenshot. |
| TODAY-004, 11:17 | Tap Reviews tab at device (131,820). | 屋 Kanji Meaning, `roof` draft, and `22 left` return unchanged. Keyboard remains hidden; no answer submitted. | Inline CUA screenshot and AX observation; no redundant durable screenshot. Pass for tab restoration. |

CUA app AX clicks worked. CUA window-coordinate taps returned `noWindowsAvailable` and its scroll/drag left the viewport unchanged; dedicated Simulator controls reached the same visible targets successfully. Those initial attempts are not counted as successful navigation.

## Post-implementation website comparison

At 11:17 EDT, this reviewer inspected the rendered public [Reviews widget guide](https://knowledge.wanikani.com/widgets/reviews/) in the existing Helium Incognito window, sequentially after the native flow. No account prerequisite or live account action. The cyan knowledge header sits above a white article, Reviews heading, illustrated card with a 15-item badge, explanatory text, and a Start Reviews button. The article's accessible text defines the badge as items in the due pile and the optional second count as Apprentice-stage items.

The native Today card preserves the title and item-count semantics and makes the whole card actionable, with native tab navigation. Its synthetic count is 11 after one accepted item; the website's illustrative 15 is not an expected fixture value. Native forecast presents Apprentice priority separately. The compact tappable card, dark palette, and larger text are deliberate visual differences. The native review session still says `22 left` without a unit; that ambiguity remains on the installed commit and is not validated as fixed by this packet.

The guide screenshot was viewed inline through CUA. A durable browser capture was omitted because no documented native screenshot export mechanism was available to this reviewer. This written record preserves URL, timestamp, visible structure and limitations. The public guide is not an authenticated dashboard or live review session, so it cannot verify live queue mutation or review-page visual parity.

## Accessibility and open defects

- AX supplies descriptive Last Answers and Wrap Up buttons; history rows include subject, question type, answer, correctness and SRS transition. Today Reviews exposes value `11 available`; forecast rows expose new, priority and total counts.
- History and the inspected forecast/detail text remain readable at Accessibility Medium. Detail requires scrolling, which succeeds. Contrast was visually inspected, not instrument-measured.
- Open defect: Reviews → Last Answers → accepted 部 Reading → Part detail renders `Other: None` with a pink pitch-accent diagram over `N o n e`. AX also exposes the individual letters. QA-02 preserves this misleading empty-state rendering. This is separate from shared-account identity/count acceptance and needs a focused repair plus final manual recheck.
- I/O and Features menus were inspected read-only. They expose keyboard/audio and appearance/text-size controls, but no VoiceOver toggle. No audio speech observation occurred. Spoken VoiceOver remains unverified; AX inspection is not a substitute.
- No production/live submission, grading, undo, Finish, settings mutation, external link action, credential access, or owner-account change occurred during this lease. The fixture draft and prior accepted state were preserved.

## Static and automated evidence boundaries

Static inspection of `UITestDashboardRepository.fetchDashboardSummary`, `fetchDashboardAssignments`, `UITestReviewSessionRepository.startReviewSession`, and `acceptedReviewAssignmentIDs` confirms the Dashboard projections and queue consult the same submitted-ID ledger. Manual checks above prove only the exercised UI behavior.

Independently read the complete `xcresulttool get test-results summary` and `test-results tests` outputs for the integration worktree's `.local/project-ops/account-coherence-final-20261006.xcresult`: seven passed, zero failed/skipped/expected failures, finish `1791298987.935` (15:03:07.935 UTC). The seven methods cover strict host admission, all typed root factories, shared due identities/accepted progress, priority-zero stages, legacy pending identity, later subject identity, and unknown-assignment rejection. This QA lease runs no tests and does not reclassify those results as manual evidence. The parent packet's updated seven-state manual log and explicit partial verdict were reviewed; no contradictory count claim was found. Its earlier failed result is preserved and correctly labeled failed.

## Screenshot integrity

All three unmodified device captures were opened and visually reviewed; they contain synthetic study content and no credentials or personal account data.

| File | SHA-256 |
| --- | --- |
| TODAY-004-QA-01-history-dark-axmedium.png | `84033cae29d4976968b1a060895358b5e0676a9fa65bb13e075f8a5e00ad8900` |
| TODAY-004-QA-02-history-detail-dark-axmedium.png | `2ab95765d54a0557815b58099563e32b76717d23830227f0ef94e1df079392c5` |
| TODAY-003-QA-03-forecast-dark-axmedium.png | `0c77640a17187b6e50d08cc4042fcf082378f4a1b3e2d634c89c81c47d8fe57e` |

## Technical Analysis

Problem: independent Dashboard and Review fixture seeds previously disagreed, while current detail presentation also exposes an unrelated bogus pitch diagram for an absent reading.

Result: independent manual navigation confirms the repaired accepted-item count remains eleven through refresh, history/detail navigation, and tab restoration on the committed build. This evidence commit contains no product changes. Full route parity, live behavior, and spoken VoiceOver remain unproven. Exclusive UI/Simulator/build lease was released at 15:17 UTC.
