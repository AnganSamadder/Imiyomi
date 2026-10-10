# Manual Review queue recovery audit — partial

October10,2026 UTC22:50–23:01. App commit
`3565b7b53f2447da1cdb114a5874cb52f11bb48f`, product`4c77a5df`.
Owned iPhone17, iOS26.0.1/23A8464, portrait, device
`67109B9F-D2FE-42FD-83E0-92AAE86306DD`. Reused/reinstalled the existing strict
binary, SHA256`2c8dd01f6cfe1d6d9914d743e00f5ddd33aa586dc0f6d90ebab839e184d0de28`.
No new build/test. The separate focused automated packet remains16methods/26
executions passing, not manual credit.

## Safety and method

Synthetic `rateLimited`; namespace`review-queue-main-manual-20261010-2251`.
Launch arguments: `-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario rateLimited`. Before every native input/appearance change
and owned termination, separate completed checks confirmed actual PID/arguments,
`WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1` and the exact run-ID.
InitialPID4547; guarded termination/relaunch in the SAME namespace produced11041.
No old namespace/store was deleted/reset. No answer was entered or graded.

Computer Use supplied taps, focus, tab navigation and software Return. `simctl`
only installed/launched the admitted fixture, changed owned appearance/text size,
and exported native screenshots after interaction. Default=`large`; larger=
`accessibility-medium`. LD=Light/Default, DD=Dark/Default, LA=Light/Accessibility
Medium, DA=Dark/Accessibility Medium. UTC times below are capture mtimes, not
exact input times. Each filename is relative to `simulator/`.

Common website reference for every row: [comparison](comparison.md). Read-only
incognito Helium rendered official Rate Limit documentation and First Reviews
guide before native interaction at~22:50, then the quiz illustration after at
23:00. No authenticated session or live mutation-dependent transient was inspected.

## Manual states

| UTC / mode | IDs | Exact navigation/controls | Expected → observed / result | Screenshot |
| --- | --- | --- | --- | --- |
| 22:51:30 LD | REVIEW-029/030, AUTH-007/008 | Launch guarded fixture; close retained Features menu using its advertised Cancel action | Queue fault belongs to Reviews, not startup sync → Unable to start reviews, expired-window guidance, enabled Retry. Scoped pass; initial disabled3seconds missed. | `REVIEW-030-00-expired-rate-limit-light-default.png` |
| 22:52:17 DD | REVIEW-030 | Change owned appearance dark | Warning/guidance/Retry fit → visible. Scoped layout pass. | `REVIEW-030-01-expired-rate-limit-dark-default.png` |
| 22:52:30 DA | REVIEW-030 | Increase owned text size | Retry remains visible → visible. Scoped layout pass. | `REVIEW-030-02-expired-rate-limit-dark-accessibility-medium.png` |
| 22:52:40 LA | REVIEW-030 | Switch light | Warning/guidance/Retry fit → visible. Scoped layout pass. | `REVIEW-030-03-expired-rate-limit-light-accessibility-medium.png` |
| 22:53:19 LA | REVIEW-001/002/004/016/029 | Tap enabled Retry | Load blank queue, no automatic answer → 部 Kanji Meaning,24 questions left. Scoped pass. | `REVIEW-029-04-retry-loaded-blank-light-accessibility-medium.png` |
| 22:53:47 LA | REVIEW-026 | Tap Submit with blank answer | No grade/advance → blank question unchanged,24 remain. Scoped pass. | `REVIEW-026-05-blank-submit-no-advance-light-accessibility-medium.png` |
| 22:54:25 LA | REVIEW-026 | Tap answer field; use I/O→Keyboard→advertised Toggle Software Keyboard | Show editable field/software keys and reachable Submit → visible above keys, AX return control. Scoped pass; placeholder contrast open. | `REVIEW-026-06-software-keyboard-light-accessibility-medium.png` |
| 22:54:40 DA | REVIEW-026 | Switch dark with keyboard visible | Field/Submit/keys fit → visible. Scoped layout pass. | `REVIEW-026-07-software-keyboard-dark-accessibility-medium.png` |
| 22:54:53 DD | REVIEW-026 | Restore default text | Field/Submit/keys fit → visible. Scoped layout pass. | `REVIEW-026-08-software-keyboard-dark-default.png` |
| 22:55:10 LD | REVIEW-026 | Switch light | Field/Submit/keys fit → settled exported PNG shows Submit label. Scoped layout pass; immediate CUA animation frame was not final evidence. | `REVIEW-026-09-software-keyboard-light-default.png` |
| 22:55:27 LD | REVIEW-026 | Tap actual software Return with blank field | No grade/advance → keyboard dismissed, blank question and24 retained. Scoped pass; this Review key is return, not Lesson go. | `REVIEW-026-10-empty-return-dismissed-no-advance-light-default.png` |
| 22:55:44 LD | REVIEW-029 | Tap Today tab at[150,1540] | Account counts unchanged →3 recommended/3 Advanced/12 Reviews. Scoped pass. | `REVIEW-029-11-today-preserved-counts-light-default.png` |
| 22:56:00 LD | REVIEW-029 | Tap Progress tab at[485,1540] | Account level/progress unchanged →level4,8/17 radicals,3/8 kanji. Scoped pass, not full Progress audit. | `REVIEW-029-12-progress-preserved-level-light-default.png` |
| 22:56:25 LD | REVIEW-029/030 | Tap Today tab; tap Reviews card | Resume queue without second fault →blank部,24, focused software keyboard, no429. Scoped pass. | `REVIEW-029-13-today-card-return-no-second-rate-limit-light-default.png` |
| 22:56:45 LD | REVIEW-020/021/030 | Guarded terminate4547, relaunch same arguments/namespace; verify11041; inspect current screen through Computer Use | Preserve one-shot consumption/session →blank部,24, keyboard, no429. Scoped pass. | `REVIEW-021-14-relaunch-blank-24-no-rate-limit-light-default.png` |
| 22:59:47 LD | REVIEW-021/026/029 | Tap software Return; tap Today tab | No empty answer grade, counts retained →3/12. Scoped pass. | `REVIEW-021-15-today-counts-after-relaunch-light-default.png` |
| 23:00:01 LD | REVIEW-021/029/030 | Fresh AX; tap Today Reviews card | Restore blank24 without repeated fault →blank部,24, focused keyboard. Scoped pass. | `REVIEW-021-16-today-card-restored-blank-24-light-default.png` |

## Accessibility and limits

Observed AX exposes question kind, subject, remaining questions, answer field,
Submit, Retry, Today card count, Wrap Up and Last Answers hints. Actual keyboard
focus and empty Return behavior were exercised, not inferred from a screenshot.
Placeholder text looks low contrast in light/dark; no formal contrast ratio or
touch-region measurement was performed. No spoken VoiceOver pass. The earlier
Features menu observation lacked a VoiceOver control; that alone does not prove
VoiceOver is unavailable by every supported workflow. No host accessibility or
security settings were changed. Orientation remains portrait-only.

The retained menu obscured the initial3-second disabled Retry window. Escape,
menu clicks/rebinding did not close it; the advertised Cancel action did. No
fixture reset or artificial cooldown extension was used. Disabled cooldown has
only focused automated evidence. Loading, server/offline errors, answer
normalization, correctness, submission result and completion are outside this
bounded manual packet. Live mutation intentionally not performed, not live-verified.
Whole requirements remain partial, follow-up commit pending; no approved exclusion.
