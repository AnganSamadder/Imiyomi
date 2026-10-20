# Review appearance verification

Verified October 20, 2026 against combined source `3868fb3` on an isolated iPhone 17 Simulator, iOS 26.0. Every app launch used synthetic account data and denied external transport.

The related cards restore the layout in `dc779fe^`: one muted subject background, natural headline and caption sizing, 8-point padding, and no chevron or bright inner rectangle. Native definition links and their accessibility labels and hints remain. The review toolbar contains Wrap Up and Last Answers. Saved Work opens from a text row in Last Answers.

## Automated checks

`Scripts/test.sh` passed all three selected `WaniKaniUITests/ReviewSubjectNavigationUITests` cases, with zero failures or skips:

- `test_relatedDefinitions_swipeBackPreservesReviewAndUndo_dark`, 135.126 seconds.
- `test_relatedDefinitions_swipeBackPreservesReviewAndUndo_light`, 133.030 seconds.
- `test_savedWork_opensFromHistoryWithCompactToolbar_atLargerText`, 22.529 seconds, Accessibility Medium.

The wrapper passed its transport marker, result-count, and runtime-warning checks. Local result: `apps/ios/build/ReviewAppearanceUI04.xcresult`. The focused scheme retained canonical app/Core/UI sources and settings, selected only the UI test target, and set matching fixture run IDs with denied transport. Focused minima were unit 0 and UI 3. Recursive navigation uses a bounded 240-second allowance, preserving every assertion; its original two-minute allowance expired during a progressing saved-note journey.

The default scheme did not execute tests because unrelated account unit tests reference unavailable types, including `AccountTransitionParticipant` and `AccountEffectFamily`. Removing only the scheme target list still inherited that default test plan. The successful focused scheme uses no broad test plan. A duplicate command-line timeout override was rejected before execution. These attempts are retained locally and are not passes.

## Manual and visual checks

Inspected [dark](cards-dark.png) and [light](cards-light.png) screenshots from the passing tests. Manually entered an incorrect synthetic answer at Accessibility Medium, expanded Details, tapped Part, observed its native Kanji definition, and returned to the same feedback, question count, and expanded cards. [Larger text](cards-large-light.png) remains readable. The toolbar box and card arrows are absent.

Checked the public [Engineer vocabulary page](https://www.wanikani.com/vocabulary/工学者) in the rendered browser and the official [Review Buttons guide](https://knowledge.wanikani.com/wanikani/review-buttons/). The earlier native source defines the requested styling.

VoiceOver, rotation, and physical hardware were not retested for this appearance change. No phone installation or live account actions were performed.
