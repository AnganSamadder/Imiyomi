# Manual Lesson Return/header/Go audit

Observed October 10, 2026, UTC22:25–22:47. App commit
`b6a18bc2fa2587658995b6ca94f95c883f6bf0e8`; product `667edd6c` and strict
registration `4e43a64c`. Reinstalled the existing StrictFixtureAudit binary;
installed/built debug dylib SHA256
`15813bb5239a06c8f23f45cc0fbeb07133c9a7b925914e2e41604478c343e7c6`.
No new build or automated test was run during this manual audit.

## Environment and safety

Every row below uses the owned iPhone 17 Simulator, iOS26.0.1/23A8464,
`67109B9F-D2FE-42FD-83E0-92AAE86306DD`, portrait, synthetic
`newUserFirstLessons`, namespace `lesson-return-header-go-manual-20261010-2053`.
The corrected launch used `-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario newUserFirstLessons`; the earlier unverified
`-UITestDefaultText` argument was omitted. Before every Simulator input, appearance
change and process termination, a separate completed check confirmed the current
PID/arguments and `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, plus the
exact namespace. PID98078 was terminated only for the recorded restoration check;
the same namespace relaunched as PID1164. No store was erased or reset.

Computer Use performed the interactions. `simctl` installed/launched the admitted
fixture, changed only owned Simulator appearance/text size, and exported native
screenshots after interactions. These are manual observations, not XCUITest.
Default text means the Simulator `large` category; larger text means
`accessibility-medium`. LD=Light/Default, DD=Dark/Default, LA=Light/Accessibility
Medium, DA=Dark/Accessibility Medium. Capture timestamps below are screenshot file
timestamps, following the stated interaction, not exact input timestamps.

Website comparison reference for every row: [comparison](comparison.md), public
[First Lessons guide](https://knowledge.wanikani.com/getting-started/first-lessons/),
observed through incognito Helium at UTC22:26–22:28, 22:36–22:38 and 22:45–22:47.
No authenticated lesson/picker/quiz was opened or mutated. Lesson answers and the
single completion affected only the local synthetic account. Live lesson behavior
is implemented and fixture-verified where stated; live mutation intentionally not
performed, never live-verified.

## State-by-state interaction record

Each screenshot is under `simulator/`. IDs are granular requirements, not a
whole-route verdict. Common commit/device/fixture/comparison fields above apply
to every row. Expected and observed behavior are separated below. Scoped pass
does not close appearance, accessibility or content checks not actually exercised.

| Capture UTC / mode | Inventory IDs | Navigation and controls exercised | Expected → observed / result | Screenshot |
| --- | --- | --- | --- | --- |
| 22:28:48 / LD | LESSON-001 | Corrected fixture launch; inspect Today | New-user counts15 recommended/25 Advanced/0 Reviews → visible. Scoped pass. | `LESSON-001-00-today-light-default.png` |
| 22:28:58 / LD | LESSON-001/002/014 | Tap Today Lessons card | Open first batch at full Barb1/5 header → visible. Scoped pass. | `LESSON-002-01-study-header-light-default.png` |
| 22:29:13 / LD | LESSON-002/034 | Tap Advanced Lesson Picker | Open available list, Select All and Interleave → 0/25, Interleave On, radical rows. Scoped pass. | `LESSON-002-02-picker-light-default.png` |
| 22:29:28 / LD | LESSON-002/034 | Tap Cancel; inspect settled screen | Preserve cursor and return to readable header → Barb1/5 retained in AX but header cropped. Partial; CANCEL-CROP follow-up. | `LESSON-002-03-cancel-retained-cursor-cropped-header-light-default.png` |
| 22:29:47 / LD | LESSON-002/034 | Reopen picker; select Barb | One selected → 1/25 selected. Scoped pass. | `LESSON-002-04-picker-one-selected-light-default.png` |
| 22:30:04 / LD | LESSON-002/034 | Tap Batch, Please; inspect settled state | Same-subject selected batch resets scroll to header → full Barb Study1/1 visible. Scoped pass; immediate transition frame was not used as final verdict. | `LESSON-002-05-same-subject-header-restored-light-default.png` |
| 22:30:30 / LD | LESSON-015/016/029 | Tap Start Lesson Quiz | Meaning prompt, focused empty field, disabled Submit → present; software keys absent and accessory Done covers Settings. Partial; KEYBOARD-DONE and FIXTURE-CONTENT follow-ups. | `LESSON-016-06-quiz-focused-no-software-keyboard-light-default.png` |
| 22:31:10 / LD | LESSON-029 | Inspect I/O keyboard menu; use advertised Toggle Software Keyboard | Software keys and submission action → visible; AX identifies go, pixels show blue arrow. Scoped visibility pass, not a literal-Go pixel claim. | `LESSON-029-07-software-keyboard-go-light-default.png` |
| 22:31:44 / LD | LESSON-016/019/029/033 | Type wrong; refocus; press hardware Return | Grade once and show mistake/details policy → automatic Meaning Details sheet. Source onChange intentionally opens it after incorrect answer. Scoped pass. | `LESSON-019-08-return-wrong-meaning-details-light-default.png` |
| 22:31:55 / LD | LESSON-019/021/033 | Tap Meaning Details Done | Dismiss sheet and show wrong/requeue feedback → expected Barb, retry explanation, Meaning Details and Continue visible. Scoped pass. | `LESSON-019-09-wrong-feedback-visible-light-default.png` |
| 22:32:34 / DD | LESSON-019/021 | Change owned Simulator to dark; inspect same feedback | Full feedback/actions readable → visible. Scoped appearance pass. | `LESSON-019-10-wrong-feedback-dark-default.png` |
| 22:32:49 / DA | LESSON-019/021 | Increase text to Accessibility Medium | Same feedback/actions remain reachable → visible. Scoped appearance pass. | `LESSON-019-11-wrong-feedback-dark-accessibility-medium.png` |
| 22:33:15 / LA | LESSON-019/021 | Switch light; inspect settled feedback | Same feedback/actions remain readable → visible. Scoped appearance pass; transient blank Continue label was absent in settled capture. | `LESSON-019-12-wrong-feedback-light-accessibility-medium.png` |
| 22:34:32 / LA | LESSON-021/029 | Tap Continue; toggle software keys; individually tap b, a, r, b with fresh AX between taps | Same question requeues blank; entered answer remains editable → barb and go AX control visible. Scoped pass. | `LESSON-029-13-actual-keys-barb-go-light-accessibility-medium.png` |
| 22:34:45 / LA | LESSON-018/029 | Tap actual software go control | Correct feedback without premature advancement → Correct, disabled answer, keyboard dismissed, Continue visible. Scoped pass. | `LESSON-018-14-go-correct-feedback-light-accessibility-medium.png` |
| 22:35:06 / LA | LESSON-022/023 | Tap Continue | Accept one local lesson and show complete header/Return → Lessons1/1 and Return to Today visible. Scoped pass. | `LESSON-023-15-completion-header-return-light-accessibility-medium.png` |
| 22:35:32 / DA | LESSON-023 | Switch dark at larger text | Completion header/Return remain visible → visible. Scoped appearance pass. | `LESSON-023-16-completion-header-return-dark-accessibility-medium.png` |
| 22:35:44 / DD | LESSON-023 | Return text size to default | Completion header/Return remain visible → visible. Scoped appearance pass. | `LESSON-023-17-completion-header-return-dark-default.png` |
| 22:35:56 / LD | LESSON-023 | Switch light | Completion header/Return remain visible → visible. Scoped appearance pass. | `LESSON-023-18-completion-header-return-light-default.png` |
| 22:36:16 / LD | LESSON-001/023/026 | Tap new Return to Today | Return without starting another lesson; reduced counts →14/24/0, Recent Lessons1. Scoped pass. | `LESSON-026-19-returned-today-counts-light-default.png` |
| 22:39:05 / LD | LESSON-001/014/026 | After Helium observation, refresh native AX and tap Today Lessons | Exclude accepted Barb → remaining batch starts Big1/5. Scoped pass. A stale pre-browser AX click failed without action; fresh AX was used. | `LESSON-026-20-remaining-big-light-default.png` |
| 22:39:23 / LD | LESSON-014/025 | Tap Next Subject | Advance to Construction2/5 with full header → visible. Scoped pass. | `LESSON-025-21-construction-before-interruption-light-default.png` |
| 22:39:46 / LD | LESSON-026 | Guarded terminate98078; relaunch identical fixture/namespace; verify1164 then inspect Today | Preserve one accepted lesson/counts →14/24/0. Scoped restoration pass. CLI launch alone is not manual navigation proof. | `LESSON-026-22-relaunch-counts-light-default.png` |
| 22:40:01 / LD | LESSON-025/026 | Manually tap Today Lessons after relaunch | Restore prior subject cursor → Construction Study2/5. Scoped pass. | `LESSON-025-23-restored-construction-light-default.png` |
| 22:40:14 / DD | LESSON-025/026 | Switch dark; inspect restored study | Header and Previous/Next readable → visible. Scoped appearance pass. | `LESSON-025-24-restored-study-dark-default.png` |
| 22:40:31 / DA | LESSON-025/026 | Increase text | Header and stacked Previous/Next remain readable → visible; lower content not shown. Partial content-reachability check. | `LESSON-025-25-restored-study-dark-accessibility-medium.png` |
| 22:42:34 / LA | LESSON-025/026/030 | Switch light; inspect restored study; subsequently attempt scroll and swipe | Reach lower Name/study material → header/footer readable but scroll/swipe did not move visible content. Partial; LARGE-STUDY-REACHABILITY follow-up. | `LESSON-025-26-restored-study-light-accessibility-medium.png` |
| 22:43:19 / LA | LESSON-002/014/034 | Tap Previous →Big1/5; tap Advanced picker via AX | Available list excludes completed Barb →0/24, Big first; full AX list has no Barb. Scoped pass. | `LESSON-002-27-remaining-picker-light-accessibility-medium.png` |
| 22:43:38 / LA | LESSON-002/034 | Select Cross via its AX button | Selection changes once →1/24 and Cross checked; list scrolls selected row into view. Scoped pass. | `LESSON-002-28-cross-selected-light-accessibility-medium.png` |
| 22:43:49 / DA | LESSON-002/034 | Switch dark | Selected row/selection count/Batch reachable → visible. Scoped appearance pass; synthetic construction slug wraps. | `LESSON-002-29-cross-selected-dark-accessibility-medium.png` |
| 22:43:59 / DD | LESSON-002/034 | Return text size to default | Preserve selection/readability →1 selected, Cross checked. Scoped appearance pass. | `LESSON-002-30-cross-selected-dark-default.png` |
| 22:44:10 / LD | LESSON-002/034 | Switch light | Preserve selection/readability →1 selected, Cross checked. Scoped appearance pass. | `LESSON-002-31-cross-selected-light-default.png` |
| 22:44:23 / LD | LESSON-002/034 | Tap Batch, Please; inspect settled screen | Different-subject batch restores full header →Cross Study1/1, Start Lesson Quiz. Scoped pass; Cross was not answered or accepted. | `LESSON-002-32-changed-cross-header-light-default.png` |

## Accessibility, limits and follow-ups

Observed AX labels include subject identity/question kind, progress, selected
picker rows, selection count, disabled Previous/Submit, navigation hints,
Meaning Details, Continue and Return. Actual software submission is supported by
the recorded tap and resulting feedback, not by the blue-arrow screenshot alone.
No formal contrast measurement, touch-region measurement or spoken VoiceOver
pass is claimed. At UTC22:44–22:45 the Simulator Features menu exposed appearance,
text-size and contrast options but no VoiceOver control. No host VoiceOver or
security setting was changed. Spoken VoiceOver remains unverified; menu absence
alone is not proof that every possible accessibility workflow is unavailable.

Bounded accepted behavior: same/different-subject Batch header restoration,
completion header and ordinary Return, wrong feedback readability across four
appearance combinations, actual software go grading followed by explicit Continue,
and one synthetic completion/cursor persistence. Known open issues:

- CANCEL-CROP: Cancel retains cursor but still crops the subject header (03).
- KEYBOARD-DONE: accessory Done overlaps Settings when software keys are absent
  (06); no fix or broader keyboard/rotation pass claimed.
- LARGE-STUDY-REACHABILITY: attempted Computer Use scroll/swipe did not reveal
  lower large-text study material (26). AX access to an offscreen button is not
  proof of ordinary touch/scroll reachability.
- FIXTURE-CONTENT: synthetic slugs and Character unavailable do not prove radical
  glyphs, mnemonics, images or Examples. New-user content platform repair remains
  separate; the official guide visibly requires more than these fixture fields.
- VO/ORIENTATION/TRANSIENTS: spoken VoiceOver, all supported orientations,
  remaining account/error/empty/loading/submission states and exact authenticated
  responsive/transient behavior remain open. No exclusion was approved.

No inventory verdict is promoted. All affected whole requirements remain partial.
Follow-up commits are pending; this report pins the audited app commit above.
