# First-lessons local behavior: manual Simulator witness

Bounded result: local selection, one correct answer/completion, remaining allowance
and study-position restoration passed. Official lesson content parity, complete
appearance/accessibility coverage and several navigation/layout checks did not.
No whole inventory item is promoted to verified; no exclusion is requested here.

## Shared metadata and safety

Root manually interacted through Computer Use, not XCUITest. App source
`5ed7d9b9`; built and installed dylib SHA-256
`88ec65622472957ad27ce34ed25f04d2f79817d54163d64b84fc38fb8764f03e` matched.
Owned iPhone 17 Simulator `67109B9F-D2FE-42FD-83E0-92AAE86306DD`, iOS 26.0.1
(23A8464). All timestamps below are October 8, 2026 UTC. Screenshots are original
Simulator captures after the stated manual actions, under `simulator/`.

Synthetic scenario `newUserFirstLessons`; namespace
`first-lessons-initial-manual-20261008-0335`, preserved throughout.
Launch arguments: `-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario newUserFirstLessons`, with appearance/text-size arguments.
Before each launch's interaction, root checked actual PID/argv, then separately
confirmed only `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1` and
`WANIKANI_UI_TEST_RUN_ID=first-lessons-initial-manual-20261008-0335`.
An initial guard-print command failed before interaction and emitted no data;
the corrected allowlisted check completed before input.

| PID | Appearance / text | Scope |
| --- | --- | --- |
| 16852 | Light / Default | Initial Today, refresh, study, picker, one quiz/completion |
| 18402 | Dark / Default | Same-account relaunch, empty Reviews, remaining study, interruption |
| 19016 | Dark / Accessibility Medium | Same-account relaunch, restored cursor, boundary controls, rotations |

Only the owned app was terminated between launches. No namespace reset, uninstall,
device erase, service/permission change, real token access, owner account mutation
or publishing occurred. Exactly one synthetic lesson was accepted locally.

## Manual log

Each row inherits the metadata above. Expected counts/order refer to the declared
synthetic fixture, not an inferred live initial account. AX observations below
are accessibility-tree observations, not spoken VoiceOver verification.

| UTC | Inventory ID | Navigation / controls and expected behavior | Observed behavior / result | Screenshot under `simulator/` |
| --- | --- | --- | --- | --- |
| 03:35:41 | AUTH-012 | Launch fresh authenticated fixture; expect 15 recommended, 25 available, no reviews | Today showed 15 Lessons, 0 Reviews, recommendation/Advanced guidance and no upcoming reviews. Scoped pass. Card AX calls 15 “available”; wording remains a gap. | [startup](simulator/AUTH-012-first-lessons-startup-light-default.png) |
| 03:35:52 | TODAY-016 | Tap visible Refresh; expect unchanged fixture counts | Counts/guidance unchanged. No transient loading capture. Scoped pass. | [refresh](simulator/TODAY-016-first-lessons-refresh-light-default.png) |
| 03:36:20 | LESSON-001 | Tap Today’s Lessons; expect five-subject batch | Barb, Study 1/5, Name, Advanced Picker, disabled Previous and enabled Next. Slug replaces unprovided glyph. Scoped queue pass, content partial. One stale index failed; fresh AX resolved the action. | [first batch](simulator/LESSON-001-first-batch-light-default.png) |
| 03:36:49 | LESSON-002, LESSON-034 | Tap Advanced Picker; expect 25 selectable subjects | Sheet showed Cancel, Select All, Interleave on, Level 1 Radicals, top rows, configured-batch footer and Batch Please. AX reported 0/25, not a visible fraction. Scoped pass. | [picker](simulator/LESSON-002-picker-initial-light-default.png) |
| 03:37:22 | LESSON-002 | Select Barb; use exposed Form ScrollDown twice; expect selection retained at bottom | Visible `1 selected`, bottom Power through Woman and batch controls; AX reported 1/25, not a visible fraction. Scoped pass. | [bottom](simulator/LESSON-002-picker-bottom-selected-light-default.png) |
| 03:37:34 | LESSON-002 | Form ScrollUp once; expect middle and retained selection | Cross through Person visible; 1 selected retained. Top/middle/bottom names observed, not official queue order. Scoped pass. | [middle](simulator/LESSON-002-picker-middle-selected-light-default.png) |
| 03:38:15 | LESSON-002 | Tap Batch Please; expect only selected Barb | Study 1/1 in AX and Start Quiz visible. Settled parent offset leaves a small hero strip; Name visible. Selection pass, scroll/layout partial. | [selected batch](simulator/LESSON-002-selected-batch-light-default.png) |
| 03:38:34 | LESSON-015, LESSON-016, LESSON-029 | Tap Start Quiz; expect one radical name question, empty input, disabled Submit | Subject 1/1 and Radical Name 1/1, Character Unavailable, input caret and disabled Submit. Done overlaps Tab Bar region; no software-key grid. Transition/input-state pass, keyboard partial. | [quiz start](simulator/LESSON-016-quiz-start-light-default.png) |
| 03:39:17 | LESSON-018 | Click input, type `barb`, tap enabled Submit; expect fixture-correct feedback | Visible typed answer, Correct, Your Answer Accepted, View Meaning Details and Continue. Scoped local answer pass; no reading/alternative/incorrect-answer claim. | [correct](simulator/LESSON-018-correct-local-answer-light-default.png) |
| 03:39:43 | LESSON-023 | Tap Continue; expect one completion | 1/1 Lesson Session Complete. No Return Today button; Tab Bar has no child buttons in AX. Coordinate tap on visible Today failed `noWindowsAvailable` before input. Completion pass, return navigation blocked. | [completion](simulator/LESSON-023-one-local-completion-light-default.png) |
| 03:40:48 | LESSON-026 | Terminate owned app, relaunch same namespace Dark/Default; expect 14/24/0, no recount | Today showed 14 recommended, 24 Advanced and 0 Reviews. Scoped reconstruction pass. | [restored count](simulator/LESSON-026-accepted-start-restored-dark-default.png) |
| 03:41:03 | REVIEW-019 | Tap Reviews; expect genuine empty queue; then Return Today | Empty Reviews, explanatory reason, disabled Wrap Up; enabled Return to Today. Return to Today restored unchanged 14/24/0 (inline witness). No upcoming time is fixture policy, not official scheduling. Scoped pass. | [empty reviews](simulator/REVIEW-019-after-one-lesson-dark-default.png) |
| 03:42:09 | LESSON-001, LESSON-003 | Tap Lessons; expect completed Barb absent | Big, Study 1/5; full header and Name. Scoped remaining-queue pass, official ordering unverified. A stale index failed; immediate fresh AX resolved it. | [remaining batch](simulator/LESSON-001-remaining-batch-dark-default.png) |
| 03:42:56 | LESSON-014, LESSON-025 | Next→Construction 2/5, Previous→Big 1/5, Next→Construction; then terminate | Visible subject/cursor followed each action. Interruption baseline saved. Scoped pass. | [before interruption](simulator/LESSON-025-study-before-interruption-dark-default.png) |
| 03:43:18 | AUTH-012 | Relaunch same namespace Dark/Accessibility Medium; expect retained counts and readable guidance | Today 14/24/0 and fully wrapped guidance. Refresh below fold not exercised. Scoped count/layout pass. | [AXM startup](simulator/AUTH-012-first-lessons-restored-dark-axm.png) |
| 03:43:57 | LESSON-026 | Tap visible Lessons; expect Construction 2/5 restored | Construction 2/5 restored; full hero and vertical Previous/Next labels. Name/material below fold not visually examined. Scoped cursor pass. | [restored cursor](simulator/LESSON-026-study-position-restored-dark-axm.png) |
| 03:44:16 | LESSON-014 | Previous→Big 1/5; expect disabled first-boundary Previous; then Next | Full disabled Previous label and enabled Next visible; Next returned Construction 2/5. Scoped boundary pass. | [first boundary](simulator/LESSON-014-first-boundary-dark-axm.png) |
| 03:45:15 | LESSON-026, LESSON-030 | Simulator Rotate once; inspect landscape island-right | Construction 2/5 retained, hero and horizontal actions readable. Generic scroll failed `noWindowsAvailable`; lower content unexamined. Scoped controls pass, scrolling blocked. | [landscape right](simulator/LESSON-026-study-restored-dark-axm-landscape-island-right.png) |
| 03:45:46 | LESSON-014 | In landscape tap Next→Cross 3/5, then Previous | Visible Cross 3/5, then Construction 2/5. Scoped control pass; lower content not examined. | [landscape Next](simulator/LESSON-014-next-dark-axm-landscape-island-right.png) |
| 03:46:25 | LESSON-026 | Rotate a second time; inspect reverse portrait | Bezel/island rotated to bottom but app content remained sideways landscape. Layout failure, cause unknown; not an accepted orientation adaptation. | [rotation failure](simulator/LESSON-026-rotation-two-retained-landscape-dark-axm.png) |
| 03:46:41 | LESSON-026 | Rotate a third time; inspect opposite landscape | Island-left landscape, Construction 2/5 and readable actions. Scoped retained-state pass. | [landscape left](simulator/LESSON-026-study-restored-dark-axm-landscape-island-left.png) |
| 03:47:29 | LESSON-026 | Rotate fourth time; expect upright portrait restored | Upright Construction 2/5 and vertical full labels. Scoped pass. Fresh binding to the same owned Simulator followed; one scroll retry still failed `noWindowsAvailable`, with no further repair. | [portrait](simulator/LESSON-026-study-portrait-restored-dark-axm.png) |

## Official website comparison

Official sources: [First Lessons](https://knowledge.wanikani.com/getting-started/first-lessons/),
[Level 1](https://www.wanikani.com/level/1) and the previously retained Item Lists
guide. Public incognito Helium only; no live study action was started.
At 03:29–03:30 the titles/URLs were present but bodies were blank with no HTML AX.
After this implementation/manual walkthrough, the Level 1 recheck around 03:50
and First Lessons Back navigation at 03:54 again showed blank gray bodies/no HTML
AX; First Lessons displayed a loading line. These are attempted post-change
observations, **not rendered-content visual comparisons**. Earlier rendered
Level 1 name/slug observations at 02:28 remain separate provenance in the plan.
Computer Use displayed the browser screenshots inline; its documented native API
does not provide a durable repository export here. Capture omission is recorded
instead of using a private filesystem/browser extraction workaround.

The native queue exposes public radical names plus synthetic local ordering,
batch/daily allowance and local IDs. No glyph/images, mnemonics, readings, examples,
audio, relationship material, API IDs, official lessonPosition, full initial live
queue or live availability schedule have been established. Unprovided material
is not evidence that the official website omits it. Native selection feedback,
disabled boundary controls and large vertical buttons are observed adaptations;
information/content/priority equivalence remains unverified.

## Remaining acceptance gaps

The appearance matrix is incomplete: no Light/Accessibility Medium or new-persona
Dark quiz/completion/picker witness. No spoken VoiceOver, measured contrast,
runtime hit-region measurement or representative accessibility audit ran in this
segment. Visible AX roles/labels/help and enabled/disabled input/control states
were observed; offscreen AX nodes are not credited as manual visibility.
Software-key grid, Tab navigation and generic scrolling remain blocked; reverse
portrait is a recorded failure. No manual loading/offline/server/rate-limit,
incorrect/requeue/submission-failure or pending-mutation scenario ran here.
Whole IDs remain partial (or blocked for the specifically unobtainable check),
not excluded or verified. The focused [automated GREEN](executed-green.md) is
separate evidence and cannot close these gaps.

## Technical Analysis

The shared fixture now permits a genuine local study→picker→quiz→completion→relaunch
journey without changing the existing no-work new-user persona. Counting one
acceptance once and restoring a study cursor are witnessed behaviors. Missing
official material and current Computer Use/Simulator limitations prevent product
parity acceptance. Preserve the namespace and failures for follow-up; do not
interpret the 22 captures or passing tests as 22 verified inventory requirements.
