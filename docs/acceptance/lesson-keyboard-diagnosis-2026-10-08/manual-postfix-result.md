# Lesson keyboard and feedback: manual candidate check

October 8, 2026, 04:53–05:06 UTC. Source/app commit
`062ad9bd312516c2b13f771b4d88c844778f3127`, branch
`fix/critical-shared-account-20261008`. Built and installed debug dylib SHA-256:
`bb706d68c3b97996e30330c7ca9941ea2d27df394436a5ad354cf1a8b13500ac` (matched).
Owned Simulator `67109B9F-D2FE-42FD-83E0-92AAE86306DD`, iPhone 17,
iOS 26.0.1/23A8464, portrait. Hermetic authenticated activeMidLevel account,
namespace `lesson-keyboard-manual-20261008-0453`; deny-all external network.
No namespace reset, live-account action, credential access or Review submission.

Before each launch's input, actual PID/argv and then only the three allowlisted
guard environment values were checked in separate completed tool responses:
`WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, and the namespace above.
PIDs: 50325 Light/default, 50743 Dark/default, 51130 Dark/Accessibility Medium.
Only owned app processes were terminated for the two relaunches. Test teardown
did not reset this manual namespace.

## Exact manual journey

Computer Use native Simulator actions, not XCUITest. Starting Today showed
3 recommended/3 Advanced lessons and 12 reviews. Tap Today's Lessons; study
Ground radical 1/3, tap Next to School kanji 2/3, then Next to School vocabulary
3/3. Local silent-fixture autoplay exposed Stop Kenichi; no explicit audio
playback was tested here. Tap Start Quiz.

Tap the answer field and each visible software key G/R/O/U/N/D. Draft `ground`
remained unsubmitted; the keyboard Go arrow was distinct from the blue accessory
Done. Tap keyboard Go: Correct, full quiz heading, subject identity, feedback,
reference button and Continue were visible without a rescue scroll. Tap Continue:
School meaning 1/2, subject 2/3. Ground is now the first accepted local start.

Terminate/relaunch the same namespace in Dark/default. Today showed 2/2/12;
Today's Lessons restored School meaning 1/2. An initial keyboard transition was
partially drawn; the next no-input observation settled to full keys with field
and Submit above them. Tap S/C/H/O/O/L, then keyboard Go: Correct with full heading
and actions. Continue moved to School reading 2/2, subject 2/3.

Terminate/relaunch in Dark/Accessibility Medium. Today remained 2/2/12: meaning
alone had not accepted the kanji. Today's Lessons restored reading 2/2. An initial
keyboard transition overlapped Submit; the next no-input observation settled
with field/Submit clear of the accessory. Tap K/O/U: drafts `k`, `コ`, `コウ`.
Tap keyboard Go: Correct with the two-line heading and actions fully visible.
Tap View Reading Details: sheet contained 校/School, accepted こう, Onyomi,
mnemonic and synthetic note. Tap sheet Done: same feedback, no advance. Continue
moved to vocabulary meaning 1/2, subject 3/3; kanji is the second accepted start.

Tap field and use Computer Use typeText `learning`, then Submit. Software keys
were absent after this entry and the accessory overlapped the tab bar; the cause
is not established. Incorrect submission automatically opened Meaning Details
(the existing retry policy, not an accidental reference-button tap). Tap sheet
Done: full heading and Incorrect, Expected: School, reference and Continue.
Continue returned to the same meaning prompt with an empty draft. Enter `school`
through typeText and tap Submit: Correct, full heading/actions. This checks this
fixture's immediate retry, not official queue ordering or all accepted alternatives.

Continue to vocabulary reading 2/2. Tap field, then actual Simulator I/O > Keyboard
> Toggle Software Keyboard once; keys became visible. No hardware connection or
language setting was changed. Tap G/A/K/K/O/U: `g`, `が`, `がk`, `がっk`, `がっこ`,
`がっこう`. Keyboard Go returned Correct with full heading/actions. Continue
showed Lessons 3/3 and completion; Return to Today showed 0 recommended/0 Advanced
lessons and 12 reviews. Exactly three local starts were accepted. Offscreen AX
reported Recent Lessons 13; that offscreen list was not visually inspected.

## Audited states and original captures

All times UTC on October 8. Expected and observed results below are bounded
fixture checks; no whole inventory item is promoted. Filenames map to stable IDs.

| ID; time | Appearance/state; control exercised; expected and observed | Original |
| --- | --- | --- |
| LESSON-016/029; 04:53:36 | Light/default; software keys; `ground` unsubmitted, return arrow visible; AX label Go: pass | [draft](simulator/LESSON-016-Go-ground-unsubmitted-light-default.png) |
| LESSON-018; 04:54:04 | Light/default; Go; full Correct heading/actions: pass | [feedback](simulator/LESSON-018-bottom-feedback-light-default.png) |
| LESSON-025/026; 04:54:39 | Dark/default relaunch; Today 2/2/12 after one start: pass | [relaunch](simulator/LESSON-026-one-start-relaunch-dark-default.png) |
| LESSON-016/029; 04:55:23 | Dark/default; software keys; `school` unsubmitted, return arrow visible; AX label Go: pass | [draft](simulator/LESSON-016-Go-school-unsubmitted-dark-default.png) |
| LESSON-018; 04:55:37 | Dark/default; Go; full Correct heading/actions: pass | [feedback](simulator/LESSON-018-bottom-feedback-dark-default.png) |
| LESSON-017/029; 04:56:43 | Dark/AX Medium; restored kanji reading; software `コウ`, return arrow visible; AX label Go: pass | [draft](simulator/LESSON-017-Go-kou-unsubmitted-dark-axm.png) |
| LESSON-018; 04:57:17 | Dark/AX Medium; Go; full two-line heading/actions: pass | [feedback](simulator/LESSON-018-bottom-reading-feedback-dark-axm.png) |
| LESSON-033; 04:57:37 | Dark/AX Medium; Reading Details/Done; reference preserves feedback: pass | [reference](simulator/LESSON-018-reading-reference-dark-axm.png) |
| LESSON-019; 04:59:19 | Dark/AX Medium; wrong answer and sheet Done; full Incorrect heading/actions: pass | [incorrect](simulator/LESSON-019-bottom-incorrect-feedback-dark-axm.png) |
| LESSON-021; 05:00:05 | Dark/AX Medium; Continue, empty draft, retry `school`; Correct: pass | [retry](simulator/LESSON-021-retried-meaning-correct-dark-axm.png) |
| LESSON-017/029; 05:01:39 | Dark/AX Medium; software `がっこう` draft; return arrow visible; AX label Go: pass | [draft](simulator/LESSON-017-Go-gakkou-unsubmitted-dark-axm.png) |
| LESSON-023; 05:06:05 | Dark/AX Medium; final Continue; full completion hero/Return: pass | [completion](simulator/LESSON-023-three-complete-dark-axm.png) |
| LESSON-026; 05:06:17 | Dark/AX Medium; Return to Today; 0/0/12 after three starts: pass | [Today](simulator/LESSON-026-three-starts-today-dark-axm.png) |

## Website comparison and remaining checks

The [fresh Helium observation](website-observation.md) precedes this candidate run.
Its rendered dashboard example has lesson/review counts and separate start actions;
native Today preserves count/action hierarchy but moves Advanced inside Lessons.
Its offscreen AX prose describes study, answer submission, correctness and later
Reviews; that matches this journey's sequence, but is not a rendered quiz comparison.
Native uses iOS cards, color-coded subjects, explicit reference sheets and Continue.
Missing radical glyphs and differing picker labels remain known differences.

Keyboard field labels, stable identities, disabled answered fields and reference
help were inspected through AX. This is not spoken VoiceOver or an accessibility
audit. Software Go's submission behavior and sampled feedback layout pass;
accessory Done dismissal is blocked-verification: the provider exposes only its
toolbar container, not the button, and prior coordinate input fails
`noWindowsAvailable`. The sheet Done check does not substitute for accessory Done.
No orientation, Light/AX Medium, long feedback, submission-failure/retry, exact old
Gun reproduction, Review/Extra Study caller, or all error/loading states were
exercised here. Whole LESSON-016/017/018/019/021/023/025/026/029/033 remain partial.
No live mutation was attempted; official mutation-dependent behavior remains
fixture-verified only for the specific steps above. Follow-up: canonical Lesson
completion-fails-once profile, long-feedback/layout checks and obtainable comparison.

## Technical Analysis

The shared editor now labels its unchanged submission callback Go; accessory Done
still uses the separate dismissal callback. Only three Lesson feedback scroll
requests use bottom alignment; existing request callers retain top alignment.
The sample checks support those changes, not every route's layout. The two
canonical relaunches and terminal counts support local pairing/restoration without
proving live API acceptance or the daily allowance cap. [Focused results](automated-result.md)
protect composition/submission boundaries and width; they do not replace this walk.
