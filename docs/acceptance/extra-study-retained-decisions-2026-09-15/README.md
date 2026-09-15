# Extra Study retained incorrect-answer decisions

Incorrect feedback survives Cancel, Keep/Resume and relaunch until an explicit Try Again. This adds manual evidence for EXTRA-017/011; no product or test code changed from accepted `fa2e9a1a6bc061913a7c07b23ed162da12335a51` (product `72afe3061a64e19ae953d465205473b560efb10a`). Whole-item parity remains incomplete.

## Manual evidence

Before starting, four checks required exact incorrect-answer retention through navigation/relaunch, explicit retry, sampled Light/Default and Dark/Accessibility Medium, and a final read-only official comparison. The existing accepted binary was reused without rebuilding or reinstalling. Its debug-dylib SHA-256 remains `278a515c0fd172c7c333b8ffb04521793a3fadf073ac66b5c08cc8c88c8aba9b`.

Device: owned iPhone 17 Simulator, iOS26.0.1 build23A8464. Fresh namespace `canonical-extra-end-feedback-20260915`, activeMidLevel. Actual process arguments and all three fixture guards were checked before interaction for PID31193 (Default) and same-namespace relaunch PID32007 (Accessibility Medium). Both explicitly used UITesting, FixtureAccount, FixtureAccountAuthenticated and UITestingInitialSettings.

```text
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=canonical-extra-end-feedback-20260915
```

All times below are September15,2026, UTC. These are manual Computer Use/touch interactions and raw Simulator captures, not automated-test screenshots.

| IDs / state / time | Exact journey and expected behavior | Observed result |
| --- | --- | --- |
| EXTRA-017/011, Light/Default,16:59–17:00 | Settings three upward swipes plus one shorter swipe to reveal Extra Study clear of tabs. Tap Extra Study, Recent Mistakes. Tap meaning input, type `desk`, inspect it, explicitly Submit. | Room Meaning remains 0/1 subjects and0/2 questions, with `desk`, Incorrect / Expected: Room and Try Again: [01](EXTRA-017-01-incorrect-light-default.png),17:00:24.589. |
| EXTRA-017/011, Light/Default,17:00–17:01 | End Session, read the one-subject consequences, Cancel. Inspect draft/feedback. Reopen, Keep and Exit; re-enter Extra Study, tap Resume Session. | Cancel leaves `desk`, incorrect feedback and0/2 unchanged. Keep returns to Settings; re-entry explicitly offers Session saved/Resume. Resume returns to the same Room Meaning, `desk`, incorrect feedback and0/2. No implicit retry or grading occurs. The unchanged sheet is already captured in the [confirmation packet](../extra-study-end-confirmation-2026-09-15/README.md). |
| EXTRA-017/011, Dark/Accessibility Medium,17:02–17:03 | Terminate only the owned app; relaunch same namespace at larger text/Dark. Seven Settings swipes, Extra Study. Inspect0/1 subjects and0/2 questions, then swipe upward to reveal answer/feedback. End Session, read all choices, Cancel. | Restores `desk` and Incorrect / Expected: Room with reachable Try Again, details and End Session: [02](EXTRA-017-02-restored-incorrect-dark-axm.png),17:03:15.911. Larger-text confirmation is readable; Cancel still retains the incorrect result. |
| EXTRA-017/011, Dark/Accessibility Medium,17:04–17:05 | Tap Try Again explicitly; inspect reset. Tap input, type `room`, inspect, explicitly Submit. | Only Try Again clears the draft/incorrect feedback, leaving the same Meaning question and disabled empty Submit: [03](EXTRA-017-03-explicit-retry-dark-axm.png),17:04:19.421. Explicit corrected submission produces Correct and Continue: [04](EXTRA-017-04-corrected-dark-axm.png),17:05:18.488. No Continue or live submission was performed. |

At17:05:18 the namespace violation marker was absent in the current data container. This limited check supports the explicit process guards; it is not exhaustive network proof. No old namespace, unrelated Simulator or owner data was altered. All four captures contain synthetic fixture content. The known hidden-keyboard Done accessory remains visible in03; this journey does not accept that behavior.

## Website comparison

The [official public Extra Study guide](https://knowledge.wanikani.com/widgets/extra-study/) was inspected through rendered Helium Incognito before this journey at approximately16:58 and again afterward at17:05. The same visible white prose/three-mode widget and retention paragraph described continuing unfinished items after leaving, optional practice without SRS consequences, and category rollover. Native retained state preserves that broad intent. The guide does not depict an incorrect-answer exit confirmation or promise exact feedback persistence; those details are fixture-verified native behavior, not live-verified parity.

No live study page or action was opened. Native local Discard remains an extension, not website manual-reset parity. The browser supplied inline screenshots without a documented file-export API; this URL/time/rendered-structure record is the durable reference. No owner-account screenshot or credential was stored.

## Automated and static evidence

No new build or automated run was needed for this evidence-only journey. The unchanged product's focused End Session test passed1/0fail/skip73.769037 seconds as recorded in the [preceding packet](../extra-study-end-confirmation-2026-09-15/README.md). That test protects Cancel/Keep/Resume/draft/relaunch/Discard, but does not automate this incorrect-feedback branch. It is supporting reused evidence, not a new result.

Static inspection of `StudyHubViewModelTests.test_extraStudyEndSession_keepFromIncorrectFeedback_restoresTryAgainThenCancelAndDiscard` shows a meaningful existing in-memory contract for incorrect feedback, exact snapshot retention, explicit retry, cancellation and guarded discard. It was not rerun here; no pass is inferred from its source. Manual evidence above supplies the new branch observation.

## Technical Analysis and limits

Navigation preserves the session's answer and feedback; Try Again is the explicit transition back to an unanswered question. The manual sequence distinguishes that transition from dismissal and relaunch. No implementation repair was needed.

Independent review checked the packet and all four raw-matching captures and found no material evidence, UX or safety issue. This accepts the sampled incorrect-feedback decision journey only. Spoken VoiceOver, exact live transient comparison, numerical contrast, every appearance/text combination, save-error paths and whole navigation remain unverified. Orientation evidence is reused only for the unchanged sheet layout, not claimed for this feedback state. Protected unresolved-legacy recovery also remains incomplete: the current typed fixture factory exposes write-fails-once and corrupt-data scenarios, but no dedicated safe legacy entry was found. No ad hoc storage seed was written and no exclusion is granted.
