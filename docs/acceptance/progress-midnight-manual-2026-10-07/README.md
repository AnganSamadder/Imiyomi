# Midnight boundary, manual acceptance

The committed native UI assigns the two synthetic reviews to separate adjacent days: Today shows **1 review / 50%**, and the previous period **1 review / 100%**. These facts survived Refresh, tab return and process reconstruction in the sampled appearances. This is bounded fixture/domain evidence, not proof of website previous-24-hour equivalence, ordinary-account coherence or complete Progress parity.

## Product, fixture and safety

- Executed product: `7183dfd40ff25b15d9427aa3ebe5212d8846f0f0`. Docs-only branch `test/progress-midnight-manual-20261007` starts at integration evidence head `a1177f2f`.
- Installed dylib independently SHA256-checked before first input: `0bfa04e396eed57d5b975158442b0eeaa232317ac1e321b9fadc8bf9a15b50b8`.
- Bundle container: `A0F11FEA-9C32-4552-8876-303EDD0E53D7/WaniKani.app`.
- Device: `6477733E-EFE8-47A0-B003-E122FE2F4E22`, iPhone 17, iOS 26.0.1 / 23A8464. Portrait 402 × 874 points. Eight original screenshots are 1206 × 2622.
- Fresh namespace `progress-retained-midnight-20261007`, reused without reset for every reconstruction below.
- Diagnostic fixed clock: January 15, 2025 16:00 UTC. The [integration record](../progress-retained-history-integration-2026-10-07/README.md#exact-midnight-calculation-and-manual-diagnostic) identifies events at UTC day start and one second earlier. Native full-sync text showed January 15 at 10:55 AM in the device's New York display zone; calculation boundaries remain the fixture's UTC calendar.
- No build, install, XCUITest or unit/integration test ran in this QA slice. Root supplied the committed build and owns the separate nine-method / sixteen-execution focused result linked above.
- No owner account, credential, live queue or live write was used. No study answer, note, synonym, Community action or account setting was submitted. The only app configuration change was adding the fixture's native All Time period.
- All older namespaces, binaries and evidence remain preserved. No push, reset or erasure occurred.

Common actual launch arguments:

```text
-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario activeMidLevel -FixtureInitialProgress
-FixtureProgressCorrectPercentage
-FixtureProgressRetainedActivity midnightBoundary
-UIPreferredContentSizeCategoryName SIZE
```

For every launch, actual PID/argv and only these three allowlisted environment values were inspected in a separate completed tool response before UI input: `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, `WANIKANI_UI_TEST_RUN_ID=progress-retained-midnight-20261007`.

| PID | Guard-check UTC, October 7, 2026 | SIZE | Appearance | Reconstruction |
|---|---|---|---|---|
| 30695 | 15:10:36 | UICTContentSizeCategoryL | Light | Fresh namespace |
| 31775 | 15:11:59 | UICTContentSizeCategoryL | Dark | Actual termination/relaunch |
| 32482 | 15:13:25 | UICTContentSizeCategoryAccessibilityM | Dark | Actual termination/relaunch |
| 34079 | 15:16:23 | UICTContentSizeCategoryL | Light | Actual termination/relaunch after adding All Time |

The diagnostic supplies deliberately incomplete catalog data. Its zero item-spread counts and ordinary Today-tab 3/12 queues are not credited as shared-account coherence. No synthetic data was changed to match those unrelated surfaces.

## Exact manual interaction log

Inputs used purpose-built Simulator taps/swipes, with observed pixels and representative AX inspection. Coordinates below are device points. Screenshots do not replace the recorded interactions.

| IDs / time UTC | Steps and controls | Expected and observed | Evidence / result |
|---|---|---|---|
| PROGRESS-007/013/023, 15:10–15:11 | Fresh Light/Default launch opens Progress at top. Two upward swipes from about 195,719 to 195,182 reveal the Today comparison. Tap toolbar Refresh at 358,83. Tap Today tab at 64,816, observe that route, then Progress at 270,817. | Today comparison shows 1 Reviews Completed, 1 Previous Reviews, 50% Correct Percentage, 100% Previous Correct. Refresh and tab return preserve all four values and the in-process scroll location. Below-zone guidance is explicitly for this period. | M1. Bounded pass. Today-tab statistics are not part of the assertion. |
| PROGRESS-007/013/023, 15:11–15:13 | Terminate/relaunch Dark/Default, verify guards, then swipe down the page. Swipes initially overshoot to Past 7 Days; read it, then swipe downward from 195,260 to 195,670 to return to Today. Tap Refresh; switch Today → Progress. | Relaunch starts at the top, so scroll position is **not** restored across process reconstruction. Today remains 1/50% versus 1/100%. Past 7 Days is 2 reviews/67%, previous 0/unavailable, with an explicit no-retained-reviews explanation. Refresh/tab return again preserve the Today values. | M2–M3. Bounded fact-restoration pass; no process scroll-restoration claim. |
| PROGRESS-007/013/023, 15:13–15:14 | Actual Dark/Accessibility Medium relaunch, verify guards. Four upward swipes through level/item-spread sections reach Today; a short downward adjustment exposes the four values. Tap Refresh, then Today → Progress. | Same 1/50% versus 1/100%. Labels wrap at word boundaries; numeric values remain fully visible. Current-period guidance continues below the viewport and is reachable by scrolling. Today heading is partly above the final screenshot viewport, not a claim that the entire card fits at once. | M4. Bounded pass. |
| PROGRESS-022/016/036, 15:14–15:15 | Scroll upward to Add Period. First tap at 115,580 misses after scroll settling; no state change. Tap the visible control at 115,602, read the native Reviews Completed extension menu, and select All Time at 108,576. Swipe down through the configured periods to All Time and then Days. | All Time appears as a native extension with 2 Reviews Completed and no invented previous percentage. Days shows 2 Recorded Days Studied, Account created Jan 16, 2024, and a retained-history caveat. Adding the period does not change the history facts. | M5–M6. Dark/AXM pass; no official All Time semantics inferred. |
| PROGRESS-014, 15:15 | Continue downward through the streak explanation to January Heat Map; use a left-margin swipe at x30 to reveal the aggregate beneath the grid. | Jan 14 and Jan 15 are highlighted. January 2025 aggregate is 2 Reviews / 0 Lessons; full labels and retained-activity wording are readable. No day was locked or studied in this slice. | M7. Dark/AXM bounded pass. |
| PROGRESS-022/016/036, 15:16 | Actual Light/Default reconstruction, verify guards. Seven upward swipes reach Days; a downward adjustment from 195,260 to 195,599 exposes All Time above it. | Added All Time survives reconstruction with 2 Reviews Completed; Days remains 2 with the same account-origin/caveat. No additional period is added. Scroll again starts from the top. | M8. Bounded configuration/fact-restoration pass. |

No keyboard appeared or text was entered in the native journey. Software/hardware keyboard behavior receives no credit. The add-period menu opened through a visible touch control; all target bounds and focus order were not measured. AX exposed the Today and All Time headings, theme/reorder/remove roles and period-specific guidance, plus the complete Days count/origin/caveat. Heat Map was exposed as an opaque group in the whole-tree inspection. Those observations do not prove its child traversal or spoken output.

Spoken iOS VoiceOver remains unverified: the available Simulator/runtime does not provide the physical-device VoiceOver path described by [Apple's accessibility guidance](https://developer.apple.com/documentation/accessibility/performing-accessibility-testing-for-your-app). Host VoiceOver was not substituted. Contrast and target sizes were not quantitatively measured.

## Official Helium observations and comparison limit

Only the existing public Incognito Knowledge tab was used. Owner Dashboard/subject tabs stayed inactive; generic titles appeared in chrome, but no owner page content, credentials, email, private notes or subscription data were inspected or captured.

- **W2, before native comparison, approximately 15:10 UTC:** [Correct Percentage](https://knowledge.wanikani.com/widgets/correct-percentage/). The selected page had only browser chrome/URL in AX. One Reload followed by an AX/pixel observation left a blank gray article body. No new article or illustration credit.
- **W1, final attempt, approximately 15:17 UTC:** [Reviews Completed](https://knowledge.wanikani.com/widgets/reviews-completed/), a known public URL read from the existing observation record. Entered it in the selected public tab's address field and pressed Return. The final title/URL resolved to Reviews Completed, but both pixels and AX still lacked article content. Stopped without further browser recovery.

The [earlier rendered guide record](../progress-retained-history-integration-2026-10-07/website-observations.md) remains prior evidence. Fresh sequential visual comparison could not be completed in this slice. The native labels, hierarchy and values were inspected, but their exact midnight attribution is fixture/domain verification, not official live statistics or website previous-24-hour equivalence.

Browser observations were inline only; the documented native Computer Use interface supplied no durable export path. This URL/time/action/result record preserves the limitation without a browser-configuration change or capture workaround. No live mutation was attempted to manufacture boundary events.

## Evidence manifest

All eight unmodified fixture PNGs were reopened from disk and reviewed. UTC capture times come from file timestamps. Draft filename prefixes were corrected against the inventory before commit: period comparisons use PROGRESS-023, All Time uses PROGRESS-022; no credit was assigned to the earlier draft prefixes.

| Ref | Capture UTC, October 7 | File | Visible fact |
|---|---|---|---|
| M1 | 15:11:31 | [PROGRESS-023-midnight-light-default.png](simulator/PROGRESS-023-midnight-light-default.png) | Today 1/50%; previous 1/100%, Light/Default |
| M2 | 15:12:35 | [PROGRESS-023-seven-days-dark-default.png](simulator/PROGRESS-023-seven-days-dark-default.png) | Retained two-review neighbor, previous empty |
| M3 | 15:13:16 | [PROGRESS-023-midnight-dark-default.png](simulator/PROGRESS-023-midnight-dark-default.png) | Today 1/50%; previous 1/100%, Dark/Default |
| M4 | 15:14:09 | [PROGRESS-023-midnight-dark-axm.png](simulator/PROGRESS-023-midnight-dark-axm.png) | Four complete values and word-wrapped labels |
| M5 | 15:15:28 | [PROGRESS-022-alltime-days-dark-axm.png](simulator/PROGRESS-022-alltime-days-dark-axm.png) | All Time2 and Days2 |
| M6 | 15:15:31 | [PROGRESS-016-midnight-days-dark-axm.png](simulator/PROGRESS-016-midnight-days-dark-axm.png) | Days2, origin and complete coverage caveat |
| M7 | 15:15:55 | [PROGRESS-014-midnight-january-dark-axm.png](simulator/PROGRESS-014-midnight-january-dark-axm.png) | January2/0 and highlighted Jan14/15 |
| M8 | 15:16:49 | [PROGRESS-022-restored-alltime-light-default.png](simulator/PROGRESS-022-restored-alltime-light-default.png) | Added All Time2 and Days2 after reconstruction |

The comparison family received Light/Default, Dark/Default and Dark/AXM checks, including Refresh and tab return in each. All Time/Days received Dark/AXM and reconstructed Light/Default checks; January received Dark/AXM only. This is not a full per-family appearance matrix.

## Handoff and remaining scope

Exclusive Simulator/Helium lease was released at approximately 15:17 UTC, before report writing. Device remained on PID34079, Light/Default, All Time/Days in the preserved midnight namespace. Helium remained on the public Reviews Completed URL with a blank article body.

All associated parent IDs remain partial. Website comparison, full remote history, production persistence, spoken accessibility, orientation/device coverage and ordinary-account coherence remain outside this bounded acceptance. No exclusion or full-parity completion is claimed. The pre-fix bug is established by the separate automated RED, not an invented pre-fix manual run.

## Technical Analysis

Problem: an inclusive upper boundary could place a review at midnight in both adjacent native comparison periods.

Solution: the integrated half-open filter was exercised through the installed UI using the closed two-event diagnostic. This docs-only change records manual refresh/reconstruction and appearance evidence; it changes no product code. Worktree and commit-work skills kept evidence isolated. Automated results remain separately attributed, and blocked website/VoiceOver checks remain explicit.
