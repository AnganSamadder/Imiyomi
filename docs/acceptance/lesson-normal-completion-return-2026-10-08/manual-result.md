# Normal Lesson completion: manual return witness

October 8, 2026, 04:05–04:20 UTC. Inventory boundary `LESSON-023`; adjacent
`LESSON-026` relaunch counts are bounded observations, not whole-item acceptance.
Committed product `c82da4a8`, built/installed dylib SHA-256
`5f6d6e9cab346837a4972066d063ac04819ff5336156d2f35b0f5cbb598c0ce8` matched.
Owned iPhone 17, iOS 26.0.1 (23A8464), Simulator
`67109B9F-D2FE-42FD-83E0-92AAE86306DD`, upright portrait. Root used native
Computer Use clicks and typing, not XCUITest.

Fixture namespace `lesson-completion-return-manual-20261008-0406` uses
`newUserFirstLessons`. Each launch's actual PID/argv was read, then only the three
allowlisted guards were read in a separate completed response before any input:
`WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, and
`WANIKANI_UI_TEST_RUN_ID` equal to that namespace. PIDs: 29224 Light/default,
29686 Dark/default, 32088 Dark/Accessibility Medium. Only this app was terminated
between launches; fixture storage and all previous namespaces were preserved.

## Exact journeys and results

| Time UTC / appearance | Manual steps and observed result | Original capture |
| --- | --- | --- |
| 04:05–04:06:36 / Light default | Today 15 recommended/25 Advanced/0 Reviews → Lessons → Barb 1/5 → Advanced picker → select Barb → Batch Please (one) → Start Quiz → click answer field, type `barb` → Submit: Correct → Continue. Completion 1/1 and full enabled Return to Today were visible. | [Completion](simulator/LESSON-023-complete-return-light-default.png) |
| About 04:07:00 / Light default | Click the visible Return to Today, not the Tab Bar. Today became selected, 14 recommended/24 Advanced/0 Reviews; no new lesson began. | [Returned Today](simulator/LESSON-023-returned-today-light-default.png) |
| 04:07–04:08:35 / Dark default | Relaunch same namespace retained 14/24/0. Lessons → Big 1/5 → picker → select Big → Batch Please (one) → Start Quiz → click field/type `big` → Submit: Correct → Continue. Completion 1/1 and full Return to Today were visible. | [Completion](simulator/LESSON-023-complete-return-dark-default.png) |
| About 04:08:53 / Dark default | Click Return to Today. Today selected, 13/23/0; no new lesson began. | [Returned Today](simulator/LESSON-023-returned-today-dark-default.png) |
| 04:10–04:14:02 / Dark Accessibility Medium | Relaunch retained 13/23/0. Lessons → Construction 1/5 → Next: Cross 2/5 → Drop 3/5 → Enter 4/5 → Fins 5/5 → Start Quiz. For each of `construction`, `cross`, `drop`, `enter`, `fins`: click answer field, type, Submit: Correct, then Continue. Reached 5/5 completion with readable completion card and full enabled Return to Today. **Lessons header was cropped: layout FAIL.** | [Completion failure](simulator/LESSON-023-complete-return-dark-axm-header-clipped.png) |
| 04:14:20 / Dark Accessibility Medium | Click visible Return to Today. Today selected, 8 recommended/18 Advanced/0 Reviews; no new lesson began. | [Returned Today](simulator/LESSON-023-returned-today-dark-axm.png) |

Exactly seven local synthetic lesson starts were accepted in this namespace:
Barb, Big, Construction, Cross, Drop, Enter and Fins. Return navigation itself
did not consume another lesson. Cross-appearance reconstruction retained counts;
this does not prove every interruption state. The five-subject quiz order was
checked against fixture source, not established as official website ordering.
Unprovided radical glyphs show Character Unavailable; this is not subject-content
parity. Picker success also retained a cropped hero on both default appearances;
that separate failure remains open.

## Accessibility and interaction limits

Completion buttons were visible and enabled in all three samples. AX exposed
`lesson-complete-return-to-today` and its navigation hint; actual activation
returned to Today. Larger-text feedback and Continue were readable, but the
completion header failed. Software keyboard keys did not appear despite successful
native field focus/typing, and Done overlapped the Tab Bar in the larger-text quiz.
No spoken VoiceOver, measured touch regions/contrast, Light larger-text, landscape,
incorrect/requeue or network-error checks are claimed here.
The offscreen Advanced picker at larger text was not activated or credited.

## Replay neighbor

At 04:19 UTC root terminated only PID 32088, preserving its seven-start namespace,
then launched the same committed installed product as PID 34478 in a new namespace
`lesson-replay-return-manual-20261008-0423`: authenticated `activeMidLevel`,
`-FixtureLessonPronunciationReplay`, Dark/Accessibility Medium. Actual argv, then
the same three allowlisted guard values were read separately before input.
An initial terminate attempt used the wrong case in the bundle identifier and
returned “found nothing to terminate”; the verified lowercase target then exited
successfully. No unrelated process or storage was touched.

At 04:19:59 the replay sheet showed School vocabulary, Study 1/1, and a fully
visible Finish Redo Lessons footer. Root clicked that actual footer, not an
offscreen action. At 04:20:13 the completion card read Redo Lessons complete and
stated that progress was not changed. The full enabled Return to Today exposed
the retained `lesson-replay-return-to-today` ID and exact existing hint. Root
clicked it; the sheet dismissed and Today was selected, showing three lessons
and twelve reviews. This agrees with the canonical active fixture, but there
was no manually captured pre-replay Today count or direct receipt inspection;
this is navigation/layout evidence, not a complete mutation-preservation proof.
No quiz answers, audio playback or local start/review submission occurred in
this replay journey. Its completion header was fully visible at larger text.

Originals: [before finish](simulator/LESSON-023-replay-before-finish-dark-axm.png),
[completion](simulator/LESSON-023-replay-complete-return-dark-axm.png),
[returned Today](simulator/LESSON-023-replay-returned-today-dark-axm.png).

## Website comparison and verdict

Helium public incognito revisited the official First Lessons guide after this
implementation at about 04:14 UTC:
`https://knowledge.wanikani.com/getting-started/first-lessons/`.
Computer Use showed the title/URL but a blank dark-gray body and no HTML AX content.
This is an attempted observation, **not a rendered completion comparison**.
Inline browser capture could not be retained through a documented durable export;
no private browser extraction was used. No owner lesson/review was started.

Return-control behavior passed the three recorded local appearance samples.
Whole `LESSON-023` remains partial: official completion comparison,
larger-text header, VoiceOver and other completion states remain unverified or failed.
No exclusion or inventory promotion. No live account mutation or credential exposure
occurred in this slice. Original PNGs contain only synthetic fixture data.

## Technical Analysis

The existing root navigation callback now appears at normal completion instead of
being replay-only. Manual activation proves it returns to Today without accepting
another local lesson. Revealing the header after quiz does not reset its scroll
offset; the larger-text failure is retained for a separate bounded repair.
