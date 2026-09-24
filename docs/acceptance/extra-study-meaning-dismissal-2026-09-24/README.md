# Extra Study keyboard accessory dismissal

EXTRA-007/011, with EXTRA-008 Reading checks. Commit `e29b6ac9b40d7d3435de89aa803178615444317c` makes the keyboard accessory's Done action dismiss focus without grading Meaning. Reading already behaved this way. Explicit Submit and direct Return still grade. The scoped regression and manual interactions passed; software-keyboard key semantics, lower-control overlap and broader accessibility remain open.

## Source and setup

Base `281c37966585142aa7dbccb9cdb3273797ad1dd0`. Only ExtraStudyView's dismiss callback and one focused UI test changed. The shared native field, grading logic, persistence, factories and network policy are unchanged. The [prior manual baseline](../extra-study-offline-restoration-2026-09-24/README.md) and its capture04 show Meaning Done grading `room draft` as Incorrect on the preceding product.

Owned iPhone 17 Simulator, iOS26.0.1, build23A8464, device `03AE9899-0254-48ED-A8CA-EB3A848AB955`. Reused the prior manual namespace `canonical-extra-offline-manual-20260924`, retaining its ungraded `room draft`. No data reset, fault injection or raw storage edit. Actual final app processes16116 and16535 had explicit UITesting, FixtureAccount, FixtureAccountAuthenticated, activeMidLevel and UITestingInitialSettings arguments plus these verified guards before interaction:

```text
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=canonical-extra-offline-manual-20260924
```

16116 used Light/Default;16535 used Dark/Accessibility Medium. Committed-source incremental build exited0 with the existing manual-target-order warning. Built and installed debug-dylib SHA-256 matched `fd5130a7351eaea684e63c9600989dd392437b2146f5191116b3078a65664424`. The namespace's network-policy violation marker was absent at04:07:19 UTC. No full clean build/full suite claim. All screenshots below are raw manual Simulator captures. Times are September24,2026 UTC.

## Manual interaction log

| Time / IDs / state | Exact controls exercised | Observed result |
| --- | --- | --- |
| 03:55–03:56, EXTRA-007/011, Light/Default | Three Settings swipes, Extra Study, restored Meaning draft. Tap floating accessory Done with software keyboard hidden. | Accessory disappears; `room draft` remains ungraded, 0/1 subjects and 0/2 questions [01](EXTRA-007-01-floating-done-dismissed-light-default.png),03:56:14. Unlike baseline, no Incorrect appears. |
| 03:56, EXTRA-007/011, Light/Default | Tap answer to refocus. Simulator I/O → Keyboard → Toggle Software Keyboard. Inspect the visible keyboard, then tap its accessory Done above the keys. | Keyboard is visibly open before dismissal [02](EXTRA-007-02-software-keyboard-light-default.png),03:56:42. Done dismisses both keyboard and accessory; draft and zero progress remain [03](EXTRA-007-03-software-dismissed-light-default.png),03:57:03. |
| 03:57–03:58, EXTRA-007/011, Dark/Accessibility Medium | Terminate/relaunch same namespace at larger text. Seven Settings swipes, Extra Study. | Exact ungraded draft restores, with software keyboard visible [04](EXTRA-007-04-software-keyboard-dark-axm.png),03:58:18. Subject, question, draft and Submit are readable; Subject Details is partly covered below. |
| 03:58, EXTRA-007/011, Dark/Accessibility Medium | Tap accessory Done. | Keyboard/accessory disappear, `room draft` and Meaning remain without feedback [05](EXTRA-007-05-software-dismissed-dark-axm.png),03:58:43. |
| 03:58–03:59, EXTRA-007, Dark/Accessibility Medium | Tap explicit Submit Answer. | Incorrect, expected Room appears [06](EXTRA-007-06-explicit-submit-dark-axm.png),03:59:10. This is deliberate local grading, distinct from dismissal. |
| 03:59–04:00, EXTRA-007, Dark/Accessibility Medium | Try Again, type Room. Tap the blue software-keyboard key intending Return. Then send a direct Return through Computer Use to the focused Simulator. | Blue-key tap hides software keyboard but does not grade; its exact semantics are not credited. An attempted newline through the ASCII-only typing tool was rejected before input. Direct Return then shows Correct and Continue. No dedicated PNG for this intermediate Correct state. |
| 04:00–04:01, EXTRA-008/011, Dark/Accessibility Medium | Continue to Reading. Type `heya`, observe `へや`, tap floating accessory Done. | Kana draft remains ungraded, accessory disappears [07](EXTRA-008-07-reading-dismissed-dark-axm.png),04:01:10. This is the floating accessory, not a Reading software-keyboard dismissal pass. |
| 04:01, EXTRA-008, Dark/Accessibility Medium | Refocus Reading field, send direct Return. Scroll toward the progress card afterward. | Correct and Finish appear [08](EXTRA-008-08-return-correct-dark-axm.png),04:01:34. Progress reads 2/2 questions and 0/1 subjects pending explicit Finish. Finish was not tapped. |

The floating accessory overlaps Settings before dismissal, as it did in the baseline. The software keyboard partly covers lower Subject Details content at larger text. Neither layout is accepted wholesale by this callback repair. No rotation, complete keyboard matrix, numerical contrast, runtime semantic reading or spoken VoiceOver pass is claimed. Computer Use continued to expose only Simulator chrome.

## Focused automated evidence

Exact test `WaniKaniUITests/test_extraStudyFixture_keyboardAccessoryDismissal_neverGradesDrafts()`. It targets accessory identifier `reading-keyboard-dismiss`, not the separate keyboard Return key. Test namespaces are unique UUIDs and distinct from manual storage. Full quiet logs, summaries and test trees were read; raw bundles remain local under `.local/project-ops/extra-study-meaning-dismissal/`.

- `accessory-red-20260924.xcresult`: exit65,1failed/0passed/skipped,20.165499seconds,finished03:52:25.620. Expected assertion: `The keyboard accessory must dismiss, not grade the draft.` Actual app15323 had explicit fixture argv and all guards.
- `accessory-green-20260924.xcresult`: exit0,1passed/0failed/skipped,52.476307seconds,finished03:54:11.227. Actual app15741 had all guards. Meaning Done preserves draft/progress, including after relaunch; explicit Meaning Submit grades; Reading Done preserves kana/progress; Return grades Reading. Accessory disappearance alone is not a software-keyboard layout assertion.

## Official website comparison

The [public Extra Study guide](https://knowledge.wanikani.com/widgets/extra-study/) was observed through rendered Helium Incognito Computer Use before this repair at approximately03:45 and again after manual validation at approximately04:01. Its white prose page and three-mode widget describe optional practice and retained unfinished progress. No account is required.

Native dismissal preserves an unfinished answer rather than silently grading it. The website guide does not depict this iOS keyboard accessory, so the change is a native interaction correction, not an exact official Done-button visual match. Explicit answer submission remains separate. No live quiz or account mutation was used to obtain a reference. The browser supplied inline screenshots without a documented file-export API; this URL/time/structure record is the durable reference, not a stored website PNG.

## Technical Analysis and remaining gates

Meaning's dismiss callback previously called `submitAnswer()`. It now cancels queued focus requests and clears SwiftUI focus, matching Reading, Lessons and Reviews. The field's `onSubmit` callback remains unchanged. Draft binding, local persistence and grading guards are untouched. All grading in this packet occurred only in the isolated fixture; no live account mutation or credential exposure occurred.

Independent source/test review and final review of this report and all eight images found no blocker or sensitive data. Scoped dismissal behavior passes in the sampled states; whole EXTRA-007/008/011 remain partial. Exact official accessory behavior, the ambiguous software-key tap, floating/lower-control overlap, untested appearance/device combinations and accessibility gates remain open. No exclusions or whole-item promotions.
