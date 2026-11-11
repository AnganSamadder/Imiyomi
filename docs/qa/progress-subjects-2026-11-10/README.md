# Subjects in Progress

Verified November 10, 2026 on an iPhone 18 Pro Simulator running iOS 27.2, using synthetic accounts and denied external transport. The accepted base was `4a6f8c72`.

## Accepted behavior

- Settings ends after Community. Its Study and Content heading, Subjects shortcut, and Extra Study shortcut are removed. Study preferences and Audio preferences remain available.
- Progress begins with Browse Subjects. The entry remains usable when Progress statistics fail to load and when Today's study widgets are hidden.
- Browse Subjects opens the existing catalog. Manually selected Kanji and Level 4, opened Copy, returned to the same catalog selection, and dismissed back to Progress.
- The row uses the existing card, colour, and typography tokens. Light and dark appearances were inspected. At accessibility XXXL, normal scrolling reveals the full card without truncating its text.
- Today still exposes Extra Study modes and saved practice; review completion retains its existing Extra Study route.

The level/type organization follows the existing catalog and the categories described in the official [Level Progress guide](https://knowledge.wanikani.com/widgets/level-progress/) and [public level pages](https://www.wanikani.com/level/12).

## Automated verification

The new `TodayLearningToolsUITests/testProgressSubjectsReplacesSettingsShortcuts` failed against the base because the Progress entry was absent. Both new tests then passed through `apps/ios/Scripts/test.sh` with `IOS_FOCUSED_MINIMUM_UNIT_TESTS=0` and `IOS_FOCUSED_MINIMUM_UI_TESTS=2`:

- `testProgressSubjectsReplacesSettingsShortcuts`: catalog entry/dismissal, Progress selection, hidden Today widgets, and removed Settings shortcuts.
- `testProgressSubjectsRemainsAvailableWhenProgressFails`: error-state entry/dismissal.

That final wrapper run exited zero and reported no runtime warnings. Five reused UI methods also passed in a broader run:

- `testTodayToolsPreserveStudyDraft_light`
- `testTodayToolsPreserveStudyDraft_dark`
- `testTodayToolsPreserveStudyDraft_accessibilityXXXL`
- `testDefaultTodayExtraStudyRetainsSessionWithoutDuplicateLinks`
- `testExtraStudyRedoLessonsKeepsRelatedNavigationAndRestoresPosition`

The broader run failed overall on three other Extra Study checks. The keyboard-accessory and end-confirmation checks expect `reading-keyboard-dismiss`, which is absent from the accepted base's `RomajiTextField`. The completion check exceeded its 120-second allowance during Landscape Right rotation; its baseline is unverified. These checks are not counted as passes. Their entry setup now uses the existing Extra Study fixture route rather than the removed Settings shortcut.

Adaptive-foreground, changed-line SwiftLint, and diff-whitespace checks passed. Spoken VoiceOver, Progress landscape, an authenticated website session, and physical-device behavior were not exercised.

## Screenshots

- [Progress, light](progress-light.png)
- [Progress, dark](progress-dark.png)
- [Progress, dark with accessibility XXXL after scrolling](progress-dark-large-text.png)
- [Settings, dark](settings-dark.png)
