# Extra Study input and lower-control reachability

EXTRA-007/008/011. Manual checks on accepted source `dc2adeb8af088ed244ae2e8ce70f98a4cc6990db` found Subject Details and End Session reachable by scrolling above the software keyboard at Accessibility Medium. Deliberate taps on the visible software Return key graded Meaning and Reading correctly. No product change was needed. The earlier ambiguous tap remains historical, not retroactively passed.

## Source and isolation

This evidence-only journey reuses the committed app from [the dismissal repair](../extra-study-meaning-dismissal-2026-09-24/README.md), product `e29b6ac9b40d7d3435de89aa803178615444317c`, whose product tree is present in accepted source above. Installed debug-dylib SHA-256 remains `fd5130a7351eaea684e63c9600989dd392437b2146f5191116b3078a65664424`. No new build, automated run or full-suite pass is claimed.

Owned iPhone 17 Simulator, iOS26.0.1/build23A8464, `03AE9899-0254-48ED-A8CA-EB3A848AB955`. Preserved namespace `canonical-extra-offline-manual-20260924`; no reset, fault injection or raw storage edit. Actual processes16535 (Dark/Accessibility Medium) and19954 (Light/Default relaunch) had explicit UITesting, FixtureAccount, FixtureAccountAuthenticated, activeMidLevel and UITestingInitialSettings arguments. Before interacting, all actual process guards were verified:

```text
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=canonical-extra-offline-manual-20260924
```

The namespace's network-policy violation marker was absent at04:16:06 UTC. All grading and completion below were synthetic local actions. No live account mutation or credential exposure occurred.

## Manual interaction log

All times are September24,2026 UTC. Images are raw manual Simulator captures, not automated screenshots.

| Time / IDs / state | Controls exercised | Expected and observed behavior |
| --- | --- | --- |
| 04:10, EXTRA-011, Dark/Accessibility Medium | Scroll retained Reading Correct state downward; tap Finish, then Back to Practice Modes, then Recent Mistakes. | Explicit Finish completes one synthetic subject/two questions. Mode return and a new Room Meaning prompt work. No automatic completion or live SRS write. These setup transitions were observed inline without extra PNGs. |
| 04:11–04:12, EXTRA-007/011, Dark/Accessibility Medium | Type Room. Use Simulator I/O → Keyboard → Toggle Software Keyboard. Swipe upward in the content above the keys. | Subject Details and End Session move fully above the still-visible keyboard [01](EXTRA-007-01-scrolled-keyboard-controls-dark-axm.png),04:12:01. Initial partial coverage is scrollable, not an unreachable control. Draft remains ungraded. |
| 04:12, EXTRA-007/011, Dark/Accessibility Medium | Tap Subject Details, then sheet Done. Dismiss the Simulator's first-use slide-typing tip with Continue. | Native Room detail opens [02](EXTRA-011-02-detail-sheet-dark-axm.png),04:12:12; returning restores Room and input focus. The keyboard tip is system UI, not an app error. No draft loss or grading. |
| 04:12, EXTRA-007, Dark/Accessibility Medium | Tap the visible blue checkmark Return key at the lower right of the software keyboard, not accessory Done. | Room grades Correct and Continue appears [03](EXTRA-007-03-software-return-correct-dark-axm.png),04:12:44. Keyboard/accessory disappear. This new explicit key tap is distinct from the prior packet's ambiguous tap and direct hardware Return. |
| 04:12–04:13, EXTRA-008/011, Dark/Accessibility Medium | Continue to Reading, type heya. Software keyboard was hidden after typing; explicitly show it with Simulator Cmd+K, then swipe upward in content. | Kana draft is へや. Submit, Subject Details and End Session are visible above the keys [04](EXTRA-008-04-scrolled-keyboard-controls-dark-axm.png),04:13:38. No automatic keyboard-visibility claim is inferred from the typing tool. |
| 04:13–04:14, EXTRA-008/011, Dark/Accessibility Medium | Tap accessory Done above the visible keys. Tap Today, then Settings. | Done dismisses keyboard/accessory without grading; tabs become unobscured and Today opens. Returning to Settings restores the Reading route, へや draft and visible keyboard [05](EXTRA-011-05-tab-return-draft-dark-axm.png),04:14:16. |
| 04:14–04:15, EXTRA-008/011, Light/Default | Terminate only the owned app. Relaunch the same namespace at Default text/Light appearance; verify process guards; four Settings swipes, Extra Study. | Ungraded Reading へや restores, with visible software keyboard and Subject Details above it [06](EXTRA-008-06-restored-keyboard-light-default.png),04:15:24. No fixture reseed or data clearing. |
| 04:15–04:16, EXTRA-008/011, Light/Default | Tap Subject Details, then sheet Done. Tap the visible software Return key. | Detail opens and returns with the draft intact. Software Return grades Reading Correct; Finish, Subject Details and End Session remain reachable [07](EXTRA-008-07-software-return-correct-light-default.png),04:16:06. This second session's Finish was not tapped. |

## Rendered website comparison

The [official Extra Study guide](https://knowledge.wanikani.com/widgets/extra-study/) was observed read-only through Helium Incognito Computer Use at04:01 before this journey and again at04:16 afterward. The final rendered view shows the widget above a spacious white prose section explaining retained unfinished progress and category counts. No account is required. Native practice preserves progress across closing/reopening, while adapting input and subject information to native fields and a sheet.

The guide does not show this native keyboard, accessory or transient focus behavior. It supports retention semantics, not a pixel-level keyboard comparison or live quiz verification. No live study session was started. Inline browser screenshots had no documented file-export API; this URL/time/structure record is the durable reference. Native capture paths above are durable.

## Technical Analysis and remaining gates

No implementation or test changed. Manual scrolling distinguishes temporary viewport coverage from unreachable controls. The existing focused dismissal regression in the preceding packet remains supporting evidence for unchanged code; it is not a new automated result for this journey. Keyboard Return and accessory Done are separate controls with separate outcomes.

The floating accessory still overlaps part of Settings while the software keyboard is hidden and the field is focused. Dismissal restores tab access; this does not certify the focused floating layout. No complete keyboard/device/orientation matrix, numerical contrast, runtime accessibility semantics or spoken VoiceOver pass is claimed. The app's accessibility tree was not available through the current Computer Use surface. Full EXTRA-007/008/011 remain partial, with no exclusion or verdict promotion.

Independent review of this report and all seven captures found no blocker or sensitive data. Acceptance is limited to the recorded interactions; whole-item verdicts remain unchanged.
