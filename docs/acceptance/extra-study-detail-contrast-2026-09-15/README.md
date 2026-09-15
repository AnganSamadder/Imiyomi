# Extra Study Subject Details navigation contrast

The final native sheet keeps its title and Done readable at the top and after scrolling. Manual Done and swipe dismissal preserve the ungraded Reading draft. This is scoped evidence for EXTRA-006 and EXTRA-011, not complete subject-content or Extra Study parity.

## Source and acceptance

Base `db089fc26c87bd4d385917941bc262210fb68864`. Initial product `026638fb8fa6c8ebe7f026a00190fd884b799774` adds three view-local navigation appearance modifiers. Manual scrolling then exposed white Done text on a pale button. Final product `f89d86c7` adds `Color.primary` to that button. Test-only `fe4e03c8` requires the detail identity to disappear after Done, because underlying study elements can remain discoverable while a sheet is open.

The four checks written before editing were: readable title/Done across sampled appearance and text sizes; reachable scrolled content and landscape navigation; Done/swipe/relaunch preserving an ungraded draft; and a meaningful detail-navigation neighbor in the existing critical chart UI journey. The [prior dark-title failure](../extra-study-tab-contrast-2026-09-15/EXTRA-011-03-subject-sheet-dark-title-gap.png) applies to the unchanged base detail view.

## Fixture safety

Manual testing used only the owned iPhone17 Simulator, iOS26.0.1 build23A8464, synthetic `activeMidLevel`, namespace `canonical-extra-detail-20260915`. Actual process arguments included `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario activeMidLevel -UITestingInitialSettings`. Each manual launch had these allowlisted guards checked before interaction:

```text
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=canonical-extra-detail-20260915
```

PID3141 ran the initial candidate at Accessibility Medium. PID4702 ran the correction at that size; PID5820 relaunched the same partition at Default. The corresponding content-size arguments were `UICTContentSizeCategoryAccessibilityM` and `UICTContentSizeCategoryL`. No partition was reset. Initial built/installed debug-dylib SHA-256 matched `79fe6384489873abb881d487bf5fe5789ae72d9eeda95f1c064d28338626928d`; final matched `ff7a69aa6c25eb3b29b64d6228c29411c99e37481d4eedd84b4261ec68a3fe2d`.

The freshly resolved manual-partition network-policy marker was absent at15:43:19 UTC. This limited check is not exhaustive network proof. No real token, private endpoint or owner-account write was used. Appearance changes affected only this Simulator. Root/shared infrastructure, grading, storage and transport are unchanged.

## Official comparison

Rendered [部屋 vocabulary](https://www.wanikani.com/vocabulary/%E9%83%A8%E5%B1%8B#meaning) was inspected read-only with Helium Computer Use on September15, 2026, before implementation around15:26–15:27 UTC and again after manual validation at15:42 UTC. The final view remained at the Meaning anchor and visibly included Reading; an attempted offscreen Reading-link activation did not establish a new anchor and is not credited as navigation.

Observed public content: large gray Meaning/Reading headings, thin separators, primary Room, noun, explanatory prose with pink/purple emphasis, readingへや and two labeled pronunciation controls. The accessibility structure also exposes context, usage-pattern tabs, common combinations, sentences and kanji composition. Those lower sections were not all visually exercised in this slice. Existing inventory already tracks usage patterns; no new feature ID was needed.

The native sheet preserves visible section hierarchy using stacked cards, a persistent title and Done instead of browser page navigation. It separates mnemonics and puts parts of speech below them. Fixture Room is level1, with shortened synthetic explanations, different alternatives and one synthetic context sentence; it is not an exact official dataset match. This Extra Study snapshot omits official note/synonym actions, usage patterns and composition navigation. That is an open full-parity gap, not an approved native adaptation or exclusion.

The existing signed-in browser session exposes persistent account navigation. No account values or browser capture are stored in this packet. A Restore pages popover also obscured the upper-right region, which is not credited. The URL/time/public-structure record substitutes for a raw website PNG. No live Extra Study session, audio, note, synonym or account control was activated. The exact live practice detail interaction and website dark/mobile states remain unobserved.

## Manual interaction log

All times are September15, 2026, UTC. Captures are manual Simulator images, not automated attachments. Eight durable images retain the rejected button state and distinct final states; diagnostic01 remains local.

| IDs/state/source | Manual steps and expected behavior | Observed result/evidence |
| --- | --- | --- |
| EXTRA-006/011, initial026638fb, Dark/Accessibility Medium,15:30–15:34 | Settings, seven touch swipes, Extra Study, Recent Mistakes. Prepare a draft and open details. | Meaning Done submitted rather than merely dismissing: the initial fast multi-key entry produced Incorrect, and a repeated single `r` did too. Source explicitly makes Meaning Done submit; Reading Done dismisses. The first fast entry's grading result was not isolated. Retry, type `room`, explicit Submit gave Correct. Continue, type `he` toへ, Reading Done, Subject Details: draft remained ungraded. Initial title is readable in [02](EXTRA-006-02-detail-dark-axm.png),15:34:17. CUA text entry hid software keys and left the existing accessory; this is not clean hardware-keyboard acceptance. |
| EXTRA-011, initial026638fb, Dark/Accessibility Medium,15:34 | Swipe upward once through detail content. Expect readable persistent Done. | Failed: white Done text on a pale background remained across two observations. [03](EXTRA-011-03-scrolled-done-contrast-gap.png),15:34:43. |
| EXTRA-006/011, finalf89d86c7, Dark/Accessibility Medium,15:36–15:37 | Relaunch preserved partition, Settings seven swipes, Extra Study. Verifyへ, dismiss Reading input, open details and repeat upward swipe. Expand Meaning Hint. | Reading restores without grading. Done now has dark text on the pale button; title remains readable. [04](EXTRA-011-04-final-done-dark-axm.png),15:37:40. Hint expands and its text is visible. |
| EXTRA-006/011, final, Light/Accessibility Medium,15:38 | Change device to Light; swipe farther down. Inspect reading mnemonic, parts of speech, context and final pronunciation button. | All are reachable; title and Done stay readable. [05](EXTRA-006-05-bottom-light-axm.png),15:38:05. Pronunciation is visible but not played. |
| EXTRA-011, final, Light/Accessibility Medium/Landscape Left,15:38–15:39 | Simulator Device > Orientation > Landscape Left. Touch swipe100,600→300,600 to bottom, then tap Done. Scroll parent to its answer. | Bottom content and Done are reachable in [06](EXTRA-011-06-bottom-light-axm-landscape.png),15:38:39. Done closes the sheet. Parent shows progress1/2 and ungraded Readingへ; rotation/dismissal changed scroll position, not study data. |
| EXTRA-011, final, Light/Accessibility Medium/portrait,15:39 | Restore Portrait, reopen details, swipe downward from device200,100→200,700. | Gesture dismisses; same Readingへ and progress1/2, no feedback. [07](EXTRA-011-07-swipe-dismissed-draft-light-axm.png),15:39:48. |
| EXTRA-006/011, final, Light then Dark/Default,15:40–15:41 | Relaunch same partition at Default. Settings three swipes, Extra Study, inspect restoredへ; Reading Done, open details. Change Dark and swipe to bottom. | Light top navigation/content in [08](EXTRA-006-08-detail-light-default.png),15:41:00; Dark bottom in [09](EXTRA-011-09-bottom-dark-default.png),15:41:20. Both title and Done remain readable. Yellow warning text on the Light white card remains a separate contrast concern. |
| EXTRA-011, final, Dark/Default,15:41–15:42 | Simulator Home, inspect Springboard, tap WaniKani icon, then Done. | Same scrolled sheet returns. Done dismisses to Readingへ, progress1/2, no Correct/Incorrect feedback. No extra capture duplicates09. |

App accessibility inspection exposed Simulator chrome but no app elements. Spoken VoiceOver is unverified; static grouping/labels and automated element discovery do not replace it.

## Automated checks

Both incremental product builds exited0; their complete quiet logs contain only the existing manual-target-order warning and dependency notes. No clean/full build or full suite is claimed.

The focused existing `WaniKaniUITests.test_extraStudyFixture_kanaChartEditsAndRestoresReadingWithoutGrading` adds only detail open/identity, Done/disappearance and retained Correct/progress checks after its existing chart/restoration/answer flow. It does not assert color. The run passed one test, zero failed/skipped,159.62146604061127 seconds, xcodebuild exit0, finished15:45:55.938 UTC. The complete quiet log, result summary and test tree were read. An early result-reader attempt while the bundle was still being written returned unavailable metadata; it was not a test failure. Final product fingerprint remained unchanged.

Its actual app launch was observed at15:43:18 UTC with explicit fixture arguments and all three guards, namespace `extra-kana-test-277CF03E-2E2D-4EB5-BFE5-DFA41643F3BB`. This credits that observed launch, not every launch in the test.

Raw captures, build logs and `detail-ui.xcresult`/`detail-ui.log` are retained locally under `.local/project-ops/extra-study-detail-contrast/`. No new domain test was needed for this presentation-only change.

## Remaining limits and Technical Analysis

The view's navigation bar now explicitly uses its effective color scheme and screen background. Done uses semantic primary foreground, matching the existing chart pattern, so its foreground follows the rendered button context. Item-driven presentation, dismissal assignment, audio cleanup, answer state and persistence are unchanged. Independent combined review found no material issue, confirmed all eight images match their raw counterparts without visible private data, and independently verified the focused test result. Its source review required the stronger dismissal assertion. The review accepts only the sampled navigation checks, not automated contrast or whole parity.

This closes sampled navigation-chrome/dismissal checks only. Meaning Done's grading semantics, the unexplained first fast-entry result, Light warning-label contrast, exact live Extra Study behavior, full subject content/actions, VoiceOver, numeric contrast, other devices/runtimes, opposite landscape and complete hardware-keyboard behavior remain unverified or partial. Previously recorded End Session clipping and forced-hidden-keyboard accessory remain open. No inventory verdict is promoted and no exclusion is granted.
