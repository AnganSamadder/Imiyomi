# Lesson entry density

Verified on 2026-11-06 against accepted base `2327903` and candidate `ff6b1c9`. All captures use synthetic accounts, isolated storage, and denied external transport. No phone install or live study action was part of this verification.

## Behavior

The study screen keeps one prominent subject identity, type, level, primary meaning, and subject position. Meaning and the first mnemonic now precede section jumps, the advanced picker, components, and Word Type. All later content remains scrollable. Loading, error, completion, quiz, footer, audio, and repository behavior retain their existing implementations.

The retained identity owns the existing top scroll anchor, so Next and Previous still return to the new subject's top. Shared AppScreen/AppCard layout and persistence formats did not change.

## Matched captures

Both Light captures use the iPhone 17 Simulator at 402 × 874 points, default text, the same three-subject lesson fixture, and the first subject without scrolling. The mnemonic's lower edge moved from 856.3 to 498.7 points; the fixed Next action still starts at 722.7. This measures placement, not performance. The regression also checks the first mnemonic for all three subjects without scrolling.

| Before | After |
| --- | --- |
| ![Previous lesson entry](before-light.png) | ![Lesson entry with earlier mnemonic](after-light.png) |

![Dark lesson entry at Accessibility Medium](after-dark-larger.png)

At larger text, the mnemonic can require scrolling and the footer stacks naturally. Fonts are not capped. On a separate iPhone SE 3 Simulator at 375 × 667 points, Dark and Accessibility Medium, manual checks reached the long reading mnemonic, expanded its hint, scrolled long Japanese/English context with explicit newlines, used a section jump, opened/cancelled the picker, and moved Previous/Next while preserving subject position. The fixed actions remained above the tabs.

| Long reading and expanded hint | Long context at the bottom |
| --- | --- |
| ![Long reading text and hint](small-long-reading.png) | ![Wrapped Japanese and English context](small-long-context.png) |

The small-screen probe uses existing `-FixtureLessonLowerContentVariant populatedLong` support. It does not establish every possible long subject identity, text size, orientation, or VoiceOver behavior.

## Focused automated evidence

Runs used the generated project, reusable DerivedData, one owned iPhone 17 Simulator, `Scripts/test.sh`, exact selectors, and truthful focused minima. Count, isolated-transport, named-bundle, failure propagation, and runtime-warning checks remained enabled. Result paths below are relative to `apps/ios/build`; local artifacts are ignored.

| Result bundle / source | Executed result |
| --- | --- |
| `s04-viewport-before` / base `2327903` | Regression failed as intended: mnemonic ended below the fixed footer. |
| `s04-fixture-contracts-02` / `42b176d` | 3 Swift Testing methods passed, including 4 refusal cases and 2 ordinary-account cases. No failures/skips. |
| `s04-navigation-04` / `76e677b` | Regular Light navigation passed. The batch also had 2 replay failures and was not green. |
| `s04-replays-06` / `1911598` | Both replay UI journeys passed. No failures/skips. |
| `s04-neighbors-07` / `d323b3d` | 3 XCTest unit and 4 UI methods passed; 4 UI methods failed. This batch was not green. |
| `s04-neighbor-repairs-08` / `ff6b1c9` | All 4 previously failing UI methods passed. No failures/skips; wrapper exited 0. |

Across these runs, 6 distinct unit methods and 11 distinct UI methods have successful evidence. This is not one green 17-test run or a broad-suite pass. Production app source is unchanged after `a0c1e95`; later changes repair selectors, viewport gestures, fixture namespaces and obsolete test expectations. Added-line SwiftLint and adaptive-foreground audit passed across all 8 changed Swift files.

The three XCTest methods cover accessibility footer layout, read-only replay mutation counters, and reconstruction at the requested subject. UI coverage includes all three default mnemonic viewports; regular related-definition navigation in Light, Dark and larger text; headers; adaptive glyph/action contrast; loading/error/Retry; and wrong-answer Details.

Each replay UI journey enters through its real presenter, opens related cards 201, 202 and 102, recursively opens component 101, checks native Back within five points, Previous/Next, interactive dismissal, reopening, cold relaunch at subject 2/3, Finish and immediate reopening at 1/3. Exact scroll return is an in-process assertion, not durable pixel restoration across process death. Regular lessons also exercise edge Back.

## Replay fixture and remaining scope

The explicit `-FixtureLessonRelatedReplay` flag admits only the authenticated canonical activeMidLevel account and rejects mixed legacy/fault selectors. It supplies the existing lesson definitions to Today Recent Mistakes and Extra Study Redo Lessons. Contract checks retain an unfinished ordinary lesson and require unchanged account projection, ordinary lesson session/queue/allowance, accepted review IDs, protected bytes, and exact mutation records after replay. Ordinary seeds are unchanged.

Reviews History currently opens Details. A separate requested change will add lesson replay there; the two replay passes in this PR are Today Recent Mistakes and Extra Study Redo Lessons, not History acceptance. Review action clarity and Today default/reset ordering remain separate S04 slices.

Independent source reviews found no actionable production defect. Final manual checks supplemented the focused results. Existing broad-suite failures remain recorded in [the test-foundation inventory](../test-foundation/known-broad-failures.md). Shared material-refresh and adjacent-definition behavior reuse [related-navigation evidence](../lesson-subject-navigation/README.md); accepted off-main/bootstrap work remains in [screen-transition evidence](../screen-transition-performance/README.md). No new hardware, physical accessibility, audio-output, latency, or authenticated website parity claim is made.
