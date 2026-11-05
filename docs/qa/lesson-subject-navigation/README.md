# Lesson definition navigation

Lesson Examples and component cards open the existing native subject definition. Related definitions can be opened recursively. Back returns to the lesson; linked definitions omit Previous/Next Subject controls.

The detail factory comes from the existing app container for regular lessons and both lesson replay entry points. The study-material card retains its measured height during same-subject refresh so a temporary loading indicator does not move a bottom-scrolled lesson. Measurements are keyed by subject identity.

## Verification

- Before implementation, the focused UI journey failed because the example card was not a tappable control.
- The initial linked candidate exposed a return-position regression of 88 points at default text and 122.67 points at larger text. Reserving the study-material card height fixes that regression; the original lesson footer is unchanged.
- `LessonSubjectNavigationUITests` passed in light, dark, and Accessibility Medium. Each journey covers the absolute bottom boundary, an exact return-position assertion, kanji examples, radical components, vocabulary examples, recursive definitions, native Back, and Previous/Next lesson controls. One neighboring layout-policy unit test also passed.
- A final light journey passed after keying the material-card measurement by subject. Subsequent lint-only edits extracted test helpers and formatted the navigation hint.
- The test wrapper passed executed-test minima, denied-transport checks, and runtime-warning inspection. Selected unit sources were generated through a temporary local project because the repository's full unit target has unrelated retired-type compilation failures; canonical project generation was restored afterward. No project configuration change ships.
- Manual dark-mode Extra Study completion opened Redo Lessons in its sheet; the footer stayed reachable and Next/Previous worked. That synthetic replay contained no related cards, so replay-sheet definition taps were not manually exercised.
- Independent source review found the missing Extra Study replay injection and an equal-height measurement-ownership edge. Both were fixed; final review found no remaining actionable source issues.

All fixtures use synthetic accounts and denied external transport. Screenshots show the final light journey: [native definition](native-definition.png) and [lesson after returning](lesson-return.png). Portrait navigation is covered; spoken VoiceOver and rotation were not tested for this change.
