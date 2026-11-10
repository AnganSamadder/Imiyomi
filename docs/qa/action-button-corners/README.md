# Action button corners

Native bordered and prominent action buttons now use the existing eight-point card radius instead of the platform's capsule default. This covers Today's Extra Study modes, View level details and equivalent actions throughout the app, including descendant sheets, authentication and recovery.

Four custom-drawn action styles use the same radius: contextual Help, lesson usage-pattern choices, definition usage-pattern choices and Community's custom Done background. Labels, enabled states, actions, hit targets and navigation are unchanged.

Semantic tags, count badges, availability labels, avatars, the circular Wrap Up count, progress bars and native tab/toolbar presentation keep their round shapes. Existing modest rectangular controls remain as they were.

## Source and verification

The change is `f3628c9`, based on the tested Today/Review restoration `0f0d25d`. It contains five production-file edits, six added lines and five removed lines. It changes no account, persistence, transport, grading or review-serving behavior.

Native UI01-SE passed four XCTest UI methods at `f3628c9`, with focused minima 0 unit / 4 UI. Light and Accessibility XXXL Today journeys preserved the review draft across Search, Subjects and Extra Study; Review preserved prompt/count/draft across Wrap Up, History and relaunch; Dark Accessibility M Community navigation and handoff cancellation passed. The wrapper passed executed-count, result-bundle, denied-transport and runtime-warning checks. Result: `apps/ios/build/ButtonShapesUI01-SE.xcresult`. No new unit-test execution or broad-suite pass is claimed.

Changed-line SwiftLint and the adaptive foreground audit passed for five Swift files. Independent source review found no actionable defects. The existing native journeys are reused; no radius-label or implementation-mirroring tests were added.

STANDARD Debug Simulator build02 passed at the same source. Manual checks used the owned iPhone SE Simulator on iOS 26 in a fresh namespace. Forecast periods were hidden in that synthetic layout to inspect lower action rows; phone layouts were not edited.

- [Today Extra Study, light](today-extra-study-light.png): active and disabled actions use modest corners.
- [Level details, light](level-details-light.png): the action retains its label and navigates to the selected level in Progress.
- [Help, dark](help-dark.png): the custom clip and outline match, and Help opens and closes its sheet.
- [Definition selectors, dark](definition-patterns-dark.png): changing the selected Room pattern updates its example.
- [Lesson selectors, dark Sakura palette](lesson-patterns-dark-sakura.png): selected/unselected School patterns remain distinguishable; selecting the second pattern updates the example to schoolteacher. No lesson quiz was started.
- [Wrap Up, light with larger text](review-circle-light-larger.png): the circular count and native toolbar/tab presentation remain intact; toggling and cancelling work.

Dark Extra Study also opened and dismissed normally. A synthetic appearance change exercised the existing WaniKani and Sakura palettes; the final test account uses WaniKani Dark, with the Simulator system appearance/text size restored to Light/Large. Authentication/recovery presentations and the custom Community Done background were source-reviewed rather than manually exercised in this pass.

All automated and manual QA uses synthetic accounts, isolated storage and denied external transport. Personal phone screenshots are not published. These focused checks do not establish broad-suite, spoken VoiceOver, landscape, iPad or physical performance acceptance. Phone preview installation is recorded separately.
