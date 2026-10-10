# Completion header: manual result

`LESSON-023`, with bounded `LESSON-026` restoration evidence. October 8, 2026,
04:24–04:34 UTC. Product `d6b384ef571a00e95f5c82610e3dea3e9f3d7640`;
built and installed dylib SHA-256 matched:
`2c5827f768481ca6331524241eb6b9ffeae94456537655f5c477399e48e479f9`.
Owned iPhone 17/iOS 26.0.1 (23A8464), Simulator
`67109B9F-D2FE-42FD-83E0-92AAE86306DD`, upright portrait.

Root build-only job 73553 exited 0 using StrictFixtureAudit, the compatible
DerivedData, jobs 2 and signing disabled. The complete quiet [log](build01.log)
is empty. **Zero tests ran in that build.** Earlier focused nine-method/ten-execution
[GREEN](../fixture-active-allowance-restoration-2026-10-08/executed-green.md)
belongs to `c82da4a8`, not this source. No new static-label tests, full suite,
clean build or XCUITest were run for these six UI-only lines.

Before each manual launch: actual PID/argv, then only the three allowlisted guard
values were read in a separate completed response before input. All processes had
`WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, and matching
`WANIKANI_UI_TEST_RUN_ID`. Namespace `lesson-header-manual-20261008-0424`, ordinary
authenticated `newUserFirstLessons`: PID 36530 Light/default, 37187 Dark/default,
37590 Dark/Accessibility Medium, 38265 Light/default reconstruction. Replay used
new namespace `lesson-header-replay-manual-20261008-0433`, PID 38592, authenticated
`activeMidLevel`, `-FixtureLessonPronunciationReplay`, Dark/Accessibility Medium.
Only the owned app was terminated; no storage, prior namespace or device was reset.

## Ordinary completion and restoration

For the one-item Barb and Big batches, the exact preceding picker interactions
are in the [picker result](../lesson-picker-start-header-2026-10-08/manual-result.md).
Root clicked Start Lesson Quiz, clicked the answer field and typed `barb` or `big`,
clicked Submit, observed Correct, then clicked Continue. The larger-text batch
used visible Next Subject four times: Construction 1/5 → Cross 2/5 → Drop 3/5 →
Enter 4/5 → Fins 5/5, then Start Lesson Quiz. For each known synthetic answer
`construction`, `cross`, `drop`, `enter`, `fins`, root clicked the field, typed,
clicked Submit, observed Correct and clicked Continue. Every input/feedback/
transition was inspected with fresh native AX and inline screenshots.

| Capture time UTC / appearance | Expected and observed result / controls exercised | Original |
| --- | --- | --- |
| 04:26:46 / Light default | Barb completion 1/1: full Lessons hero, completion card and enabled Return visible without rescue scroll. Scoped header pass. | [Completion](simulator/LESSON-023-header-restored-light-default.png) |
| 04:27:04 / Light default | Click visible Return → Today selected, 14 recommended/24 Advanced/0 Reviews. No new lesson began. | [Returned](simulator/LESSON-023-returned-today-light-default.png) |
| 04:28:37 / Dark default | Big completion 1/1: full header/card/Return visible. Scoped header pass. | [Completion](simulator/LESSON-023-header-restored-dark-default.png) |
| 04:28:55 / Dark default | Click Return → Today selected, 13/23/0. | [Returned](simulator/LESSON-023-returned-today-dark-default.png) |
| 04:30:52 / Dark Accessibility Medium | Fins Correct feedback before final Continue retains cropped quiz heading. Feedback and Continue remain visible. **Separate feedback-heading failure, not fixed.** | [Before completion](simulator/LESSON-023-before-completion-feedback-heading-clipped-dark-axm.png) |
| 04:31:04 / Dark Accessibility Medium | Click Continue from that scrolled feedback → 5/5 completion. Full Lessons hero, progress, card and enabled Return visible without rescue scroll. Earlier completion-header failure is repaired in this sample. | [Completion](simulator/LESSON-023-header-restored-dark-axm.png) |
| 04:31:22 / Dark Accessibility Medium | Click Return → Today selected, 8/18/0. No new lesson began. | [Returned](simulator/LESSON-023-returned-today-dark-axm.png) |
| 04:32:27 / Light default | Guarded same-namespace relaunch after seven starts → Today 8/18/0 retained. Then picker selected Gun for study only; no eighth acceptance. | [Reconstructed](simulator/LESSON-026-reconstructed-seven-starts-light-default.png) |

Exactly seven local synthetic lessons were accepted: Barb, Big, Construction,
Cross, Drop, Enter and Fins. Unprovided radical glyphs still show Character
Unavailable in quiz; known fixture ordering/answers are not official content or
ordering proof. Native typing worked but software-keyboard keys were absent;
Done overlapped the Tab Bar. No keyboard, content or whole-Lesson acceptance.

## Replay neighbor

| Capture time UTC / appearance | Manual steps and observed result | Original |
| --- | --- | --- |
| 04:33:58 / Dark Accessibility Medium | Guarded replay launch shows School, Study 1/1, full visible Finish Redo Lessons footer. No answer, audio or submission action. | [Before finish](simulator/LESSON-023-replay-before-finish-dark-axm.png) |
| 04:34:12 / same | Click Finish Redo Lessons → full Lessons 1/1 hero, Redo Lessons complete card, no-progress-change message and enabled Return visible. AX retains `lesson-replay-return-to-today` and its existing hint. | [Completion](simulator/LESSON-023-replay-header-restored-dark-axm.png) |
| 04:34:28 / same | Click Return → sheet dismisses; Today selected, three lessons/twelve reviews. Counts agree with canonical fixture; pre-replay Today and receipts were not separately inspected. Navigation/layout pass, not full mutation-preservation proof. | [Returned](simulator/LESSON-023-replay-returned-today-dark-axm.png) |

## Comparison, accessibility and limits

Sequential native comparison: the retained
[failed larger-text completion](../lesson-normal-completion-return-2026-10-08/simulator/LESSON-023-complete-return-dark-axm-header-clipped.png)
at product `c82da4a8` crops Lessons; the new 5/5 larger-text original shows it fully.
This preserves information priority without changing completion actions.
Helium public incognito post-fix observation at 04:31 UTC showed official
`https://knowledge.wanikani.com/getting-started/first-lessons/` title/URL but blank
gray body/no HTML AX content. No rendered website match. Inline capture had no
documented durable export; no private extraction, reload/security/profile repair
or live lesson/review occurred.

Local completion header/card/action samples pass Light/default, Dark/default and
Dark/Accessibility Medium. No spoken VoiceOver, measured contrast/targets,
orientation, Light larger-text, other completion/failure states or full appearance
cross-product is claimed. Larger-text picker remains untested; quiz-heading and
keyboard gaps persist. Whole `LESSON-023/026` remain partial, no verdict promotion
or exclusion. No live account mutation, credential exposure or push in this slice.

## Technical Analysis

Completion had revealed the header while retaining quiz scroll offset. Requesting
the existing header anchor on entry to `.complete` restores it in the reproduced
larger-text failure and neighboring default/replay cases. Return behavior remains
intact. Manual evidence, not build success, supports these bounded layout results.
