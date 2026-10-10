# Lesson software keyboard: bounded diagnosis

`LESSON-016`, neighboring `LESSON-018/026`. October 8, 2026, 04:41–04:44 UTC.
Product `d6b384ef571a00e95f5c82610e3dea3e9f3d7640`; evidence parent
`f52f6e097a77cbffbbd6b10f27e497651d06b205`. Same installed dylib SHA-256
`2c5827f768481ca6331524241eb6b9ffeae94456537655f5c477399e48e479f9`.
Owned iPhone 17/iOS 26.0.1 (23A8464), Simulator
`67109B9F-D2FE-42FD-83E0-92AAE86306DD`, portrait, Dark/Accessibility Medium.
Authenticated `newUserFirstLessons`, preserved namespace
`lesson-header-manual-20261008-0424`.

Root terminated only the owned replay app and relaunched ordinary fixture PID
40210. Actual PID/argv were inspected. `launchctl procinfo` refused without root
privileges; no privilege escalation followed. The separate successful guard
response printed only `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, and
matching `WANIKANI_UI_TEST_RUN_ID` before Computer Use input. No storage or device
reset. No build, automated test or live-account operation in this diagnosis.

## Manual interactions and originals

| UTC | Exact steps / expected and observed result | Screenshot |
| --- | --- | --- |
| 04:41:24 | Relaunch Today retained 8 recommended/18 Advanced/0 Reviews. Click visible Today’s Lessons → preserved Gun Study 1/1, full subject and Start Lesson Quiz. Scoped interruption/restoration pass; no new start. | [Restored](simulator/LESSON-026-Gun-study-restored-dark-axm.png) |
| 04:41:44 | Click Start Lesson Quiz, then actual answer field. Empty Radical Name field and disabled Submit visible; no software keys; accessory Done overlaps Tab Bar. Reproduced prior keyboard absence. | [Before](simulator/LESSON-016-focused-no-software-keys-dark-axm.png) |
| 04:42:00 | Open owned Simulator I/O menu; inspect Keyboard submenu; click actual Toggle Software Keyboard once. Keys now visible, editable field and full Submit above keys/accessory; Tab Bar hidden under keyboard. No Connect Hardware Keyboard, language or other device setting changed. | [Keys shown](simulator/LESSON-016-software-keys-visible-dark-axm.png) |
| 04:42:16 | Click actual G, U and N software keys, fetching fresh AX after each: `g` → `gu` → `gun`. Submit enabled. Draft unsubmitted at this capture. | [Typed draft](simulator/LESSON-016-software-gun-unsubmitted-dark-axm.png) |
| 04:42:36 | Click keyboard key exposed as `done`/`Done`, intending dismissal. It instead submits: Correct, Your answer was accepted, View Meaning Details and Continue visible; keys dismissed. Quiz heading cropped to tiny punctuation. **Unexpected submission semantics and separate heading failure, not passes.** | [Actual result](simulator/LESSON-016-done-submitted-feedback-clipped-dark-axm.png) |
| 04:43:54 | After recording the unexpected synthetic answer, click Continue → complete 1/1/full Lessons header. Click Return to Today → visible 7 recommended/17 Advanced/0 Reviews. AX-only offscreen Recent Lessons value is eight items; that section is not in this PNG. Eight local starts now total; Gun is the eighth. | [Today](simulator/LESSON-026-eight-starts-today-dark-axm.png) |

All interactions used Computer Use fresh native AX controls and inline screenshots,
not XCUITest. `simctl io screenshot` retained the original pixels only. The keyboard
toggle is a Simulator display action, not an app code repair. Native keys and
editable draft work in this sample; prior absence does not prove the app failed
to provide a keyboard. The accessory was not manually activated: its AX exposes
only a Toolbar container, unlike the keyboard return key. No rescue scroll was
performed. Generic scrolling remains limited by the existing provider failure.

## Comparison, scope and follow-up

Sequential comparison of the retained before/after originals shows keyboard input,
answer and Submit fully visible when keys are enabled; the quiz heading moves
above the viewport. Feedback retains the older larger-text heading failure.
Official comparison reference is the existing
[public First Lessons observation](../lesson-completion-header-2026-10-08/manual-result.md):
post-source Helium at 04:31 showed its title/URL but blank body, not a rendered
website match. No repeated blank polling or new official observation is claimed.
Exact live lesson keyboard behavior remains intentionally unobserved.

Static inspection finds shared `RomajiTextField.returnKeyType = .done` with
`textFieldShouldReturn` invoking `onSubmit`; its separate accessory Done invokes
`onDismiss`. Root owns a proposed return-label correction; Lesson worker owns the
feedback layout diagnosis. Neither repair is implemented or verified by this
packet. Dark/larger-text sample only: Light/default, Dark/default, spoken VoiceOver,
orientation, measurement of contrast/touch targets and error/retry keyboard states
remain unverified here. No whole inventory item is promoted or excluded.

## Technical Analysis

One targeted Simulator command resolved the missing-key observation. Manual key
entry exposed a distinct ambiguous return label and preserved a separate feedback
scroll failure. The unexpected submission was confined to the default-deny local
fixture; no owner token, account, network mutation or credential was accessed.
Eight starts replace the prior seven-start state only in this owned namespace.
Nothing was pushed in this slice.
