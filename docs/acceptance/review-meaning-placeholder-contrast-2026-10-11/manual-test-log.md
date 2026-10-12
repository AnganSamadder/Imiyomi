# Review meaning prompt — bounded manual audit

October 11, 2026, 10:45–10:48 UTC. App commit
`b1d37862ff3d74ee576534bb76ae45eb445d114e`, on
`fix/review-meaning-placeholder-contrast-20261011`. StrictFixtureAudit incremental
committed build exited 0; complete quiet output is the empty
`committed-build.log`. Built and installed `WaniKani.debug.dylib` both hash to
`9185db2ac671e7f4d89054a1646138ad3cc35955f7ee2e8bf51bd1c6ce8f7c51`.

Owned iPhone 17, iOS 26.0.1/23A8464, portrait, Simulator
`67109B9F-D2FE-42FD-83E0-92AAE86306DD`. Ordinary synthetic `rateLimited`, preserved
namespace `review-queue-lesson-manual-20261011-0750`. Its previous fault was already
consumed; this audit does not re-test the refusal timer. Actual argv:
`-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario rateLimited`.
PIDs 37562 then 38539 after relaunch. Separate completed argv and
UI-testing=1/deny-all=1/exact namespace checks preceded input, appearance/text-size
changes, and termination. No owner account, token, Keychain, live review or
external mutation was used. Older stores were neither erased nor reseeded.

Computer Use supplied manual interactions. simctl installed/launched the binary,
configured the owned viewport, and exported PNGs after interaction; no XCUITest
credit. Default is `large`, larger text is `accessibility-medium`. Original capture
times below are UTC (not the later copy time). All screenshots are in `simulator/`.
Every row refers to [the sequential website comparison](comparison.md).

| UTC / appearance | IDs | Navigation and controls | Expected → observed | Screenshot |
| --- | --- | --- | --- | --- |
| 10:46:13 Light/default | REVIEW-026/027 | Guarded launch into restored meaning question; tap native field, then blank Submit | No grading/advance, readable prompt and reachable Submit → 部, 24 questions, no answers retained. Field tap displayed an AutoFill popover; Submit did not dismiss it. | `REVIEW-027-00-blank-submit-light-default.png` |
| 10:46:33 Dark/default | REVIEW-026/027 | Change owned appearance, inspect focused field/software keyboard | Prompt and Submit fit → visible, unchanged question/count; AutoFill remains. Pixel contrast gate pending. | `REVIEW-027-01-keyboard-dark-default.png` |
| 10:46:44 Dark/Accessibility Medium | REVIEW-026/027 | Increase owned text size | Count, field, Submit fit above keyboard → visible, caret visible; no clipping of prompt. AutoFill overlaps the separate caption. | `REVIEW-027-02-keyboard-dark-accessibility-medium.png` |
| 10:46:56 Light/Accessibility Medium | REVIEW-026/027 | Change owned appearance | Same larger-text hierarchy → prompt and Submit visible, question/count unchanged. | `REVIEW-027-03-keyboard-light-accessibility-medium.png` |
| 10:47:13 Light/Accessibility Medium | REVIEW-026 | Fresh AX; tap actual software Return | Dismiss keyboard without grade → keyboard and AutoFill dismissed, blank 部/24 retained. | `REVIEW-026-04-blank-return-light-accessibility-medium.png` |
| 10:47:28 Light/Accessibility Medium | REVIEW-026 | Tap Today tab by observed coordinates | Leave session safely → Today shows 3 Lessons/12 Reviews. This is navigation evidence, not a current full-dashboard parity audit. | `REVIEW-026-05-today-reentry-light-accessibility-medium.png` |
| 10:47:41 Light/Accessibility Medium | REVIEW-026 | Tap indexed Today Reviews card | Resume same question → blank 部/24, caret and software keyboard, no repeated refusal. | `REVIEW-026-06-card-resumes-blank-light-accessibility-medium.png` |
| 10:47:55 Light/Accessibility Medium | REVIEW-026 | Type `sample` with native Computer Use; do not submit | Editable answer remains ungraded → sample visible, 部/24 retained. Hardware text input hid software keys. Then six BackSpace presses restored blank prompt; no grading. | `REVIEW-026-07-unsent-sample-light-accessibility-medium.png` |
| 10:48:32 Light/default | REVIEW-020/021/026 | Restore default; guarded terminate and same-namespace relaunch; inspect through Computer Use | Restore blank question/consumed fault → 部/24, blank prompt/caret, no second429. Software keyboard remained off after prior hardware input. | `REVIEW-021-08-relaunch-blank-light-default.png` |

## Remaining gates

One independent [solid-pixel contrast audit](contrast-audit.md) passed for the
four initial captures: Light17.4975:1, Dark12.2856:1 at both text sizes. The field
and Submit AX identities are present, but no spoken VoiceOver
or complete touch-target audit was performed. Review has no visible Done accessory
in this meaning state; do not claim the separate Romaji Done behavior was tested.
Reading/conversion, answers, submissions, completion, landscape, other failures and
full route parity remain outside this bounded audit. AutoFill overlap with the
caption is retained as observed platform editing behavior, not silently removed.
No whole-ID promotion or exclusion. Live mutation intentionally not performed.

## Technical Analysis

Only the meaning placeholder's adaptive text role changed. Manual checks cover
blank input, editable unsent text, four appearance/text-size layouts, tab/card
reentry and same-namespace restoration. Independent rendered-contrast
measurement passed in all four captures; historical tests remain evidence for
their exact older commits.
