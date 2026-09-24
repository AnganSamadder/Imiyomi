# Interrupted Extra Study offline recovery

EXTRA-014/011. The existing fixture restored an interrupted draft, retained it during held loading and an offline failure, and recovered queue availability through Retry Queue Refresh. No product change was needed for this sampled path. A later tap on Meaning's floating Done control graded the local answer; that separate interaction is preserved below and is not a dismissal pass.

## Setup

Accepted commit `746ecb84c0d71d533332de3176e4626d3ae94972`, whose product source is unchanged from `394511ced972bb6dada3152b6454893f6317a520`. Reused the build and installation verified in the [corrupt-recovery packet](../extra-study-corrupt-recovery-2026-09-24/README.md). Debug-dylib SHA-256 `8f12d81cee9b5ffb86e2b5fe497ba56a2cbdf0208279093be13314577e1086ee`. No new build or automated test ran for this evidence-only journey.

Owned iPhone 17 Simulator, iOS 26.0.1, build 23A8464, device `03AE9899-0254-48ED-A8CA-EB3A848AB955`. Fresh namespace `canonical-extra-offline-manual-20260924`. All three actual app processes, 12072, 12382 and 13141, had explicit UITesting, FixtureAccount, FixtureAccountAuthenticated, activeMidLevel and UITestingInitialSettings arguments and these guards before manual interaction:

```text
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=canonical-extra-offline-manual-20260924
```

The middle launch added `-FixtureExtraStudyReadHold -FixtureManualLoadingControl -FixtureExtraStudyReadFailure offline -FixtureExtraStudyReadFailureCount 1` and Accessibility Medium text. First/final launches used default text without fault selectors. No reset flag or raw storage edit was used. The synthetic read gate's blue Release Fixture Loads control is QA-only and visible in some screenshots; it is not website/native production UI.

## Manual interaction log

All times are September 24, 2026 UTC. All rows cover EXTRA-014/011 with the source/device/namespace above. Screenshots are raw captures following manual Simulator touch/type actions, not XCUITest output.

| Time / state | Controls and expected behavior | Observed result |
| --- | --- | --- |
| 03:38–03:40, Light/Default, process12072 | Three Settings swipes, Extra Study, Recent Mistakes. Type `room draft` into the first Room Meaning question without Submit. | Exact ungraded draft, 0 of 1 subjects and 0 of 2 questions complete [01](EXTRA-014-01-draft-light-default.png), 03:40:16. |
| 03:40–03:41, Dark/Accessibility Medium, process12382 | Terminate and relaunch the same namespace with held read and one offline failure. Seven Settings swipes, Extra Study. Scroll upward in content to inspect refresh status. | Room Meaning and `room draft` restore before refresh finishes. The loading card says the saved answer/progress remain available and identifies 1 of 1 remaining [02](EXTRA-014-02-held-refresh-dark-axm.png), 03:41:29. |
| 03:41, Dark/Accessibility Medium | Tap QA Release Fixture Loads, expect offline failure without losing the saved session. | Offline warning, stale-but-available explanation, Retry Queue Refresh and unavailable queue count appear. Completed counts remain zero [03](EXTRA-014-03-offline-dark-axm.png), 03:41:47. |
| 03:41–03:42, Dark/Accessibility Medium | Tap Retry Queue Refresh. | Offline card clears directly; Recent Mistakes count becomes 1, Room Meaning and `room draft` remain, completed counts stay 0/1 and 0/2. This exact post-retry state was observed through Computer Use but was not captured as a separate durable PNG. No second QA release was needed. |
| 03:42, Dark/Accessibility Medium | Tap floating Done intending to dismiss focus, then scroll toward exit controls. | The local answer becomes Incorrect, expected Room [04](EXTRA-014-04-local-grade-after-done-dark-axm.png), 03:42:47. Source inspection confirms Meaning's existing Done callback submits; Reading's dismisses. This is not a missed-coordinate explanation or a successful dismissal. No live submission occurred. |
| 03:43–03:44, Dark/Accessibility Medium | Explicit Try Again, retype `room draft`, End Session, Keep and Exit. Re-enter Extra Study, read Session saved, tap Resume Session. | Try Again clears incorrect feedback. Keep and Exit returns to Settings; re-entry offers explicit Resume. Resume restores the re-entered draft without feedback [05](EXTRA-014-05-resumed-draft-dark-axm.png), 03:44:10. This is a newly entered ungraded draft after the local incorrect attempt, not uninterrupted retention through Done. |
| 03:44–03:45, Light/Default, process13141 | Terminate and relaunch same namespace without fault selectors. Three Settings swipes, Extra Study. | `room draft` and Room Meaning restore ungraded with 0/1 subjects and 0/2 questions complete [06](EXTRA-014-06-relaunched-draft-light-default.png), 03:45:32. No final answer is submitted. |

The software keyboard was not visible during these text-entry checks; the Simulator typed into the visibly focused native field. Keyboard appearance/restoration is not credited. Scrolling made the status and action controls reachable at larger text. Light covers setup/final restoration; loading/offline/retry were exercised only in Dark/Accessibility Medium. No landscape, whole appearance matrix, numerical contrast or spoken VoiceOver pass is claimed.

## Official website comparison

The [public Extra Study guide](https://knowledge.wanikani.com/widgets/extra-study/) was observed through rendered Helium Incognito Computer Use immediately before this journey at approximately 03:32 and again at approximately 03:45. The visible white prose page and three-mode widget describe optional practice, retained unfinished items and counts that change with queue availability. No account is required for this reference.

Retaining the local question and draft during refresh/offline failure preserves that retention intent. The native status card distinguishes a usable saved session from unavailable queue counts and exposes Retry. The public guide does not show this exact offline transient or the floating Done control. No live account/network condition was manipulated to obtain it. Consequently the offline behavior is implemented and fixture-verified, not live-verified or an exact visual match to an observed official error screen.

The native browser API displayed inline screenshots without a documented file-export operation. This URL/time/structure record is the durable website reference. No stored website PNG is claimed.

## Technical Analysis and limits

No product, test, factory or persistence code changed. Existing read-hold and offline-once fixtures exercise the actual retained-session screen. The test namespace's network-policy violation marker was absent at 03:45:32; this supports the verified process guards, not an exhaustive network claim. No owner account mutation, credential use or private capture occurred.

The Meaning field's existing `onDismiss` path calls `submitAnswer()`, whereas Reading cancels focus. The observed Done action therefore explains the local Incorrect result. Its label/action consistency remains a separate open UX issue. This packet does not approve that behavior merely because code and runtime agree.

No new automated evidence is claimed. A historical wave113 document referenced by the inherited inventory was absent in this canonical checkout, so its reported results were not treated as a newly inspected or current pass. The retained-session manual steps above stand on their own. Dedicated Simulator accessibility inspection returned an empty application tree; Computer Use exposed only Simulator chrome. Runtime semantic reading and spoken VoiceOver remain unverified.

Independent review inspected all six captures and this report, finding no privacy or evidence blocker. It noted Done overlapping Settings and the QA release control covering lower chrome. These captures do not establish tab reachability, tab contrast or keyboard-layout acceptance. The sampled interruption/loading/offline/retry/Keep/Resume/relaunch behaviors are accepted only as described above. Whole EXTRA-014/011 remain partial. Other failures, modes, rate limits, appearance combinations, software-keyboard behavior, exact official transient and accessibility gates remain open. No exclusions or whole-item promotions.
