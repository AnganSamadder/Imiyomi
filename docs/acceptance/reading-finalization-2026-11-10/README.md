# Submitted reading finalization

Typing `shin` for an on'yomi Review previously graded correctly while feedback,
attempt history and restored feedback still showed `シn`. Graded readings now
finalize the displayed answer before creating the durable feedback record.
Lessons and Extra Study use the same conversion at their grading boundaries.

Review and Extra Study correction hints retain the editable draft. Meaning
answers and keyboard dismissal keep their existing behavior. Queue scheduling,
network requests and persisted formats are unchanged.

WaniKani documents automatic final-`n` conversion in its
[input guide](https://knowledge.wanikani.com/japanese/double-n/) and treats
Enter and Submit alike in its
[first-review guide](https://knowledge.wanikani.com/getting-started/first-reviews/).
The native app retains its existing katakana presentation for on'yomi.

## Verification

- Before the fix, `ReadingSubmissionTests` executed five test methods and
  reported 52 assertion failures, including `shin` feedback/history/restoration.
- After the fix, 58 native unit-test methods passed with no failures or skips.
  The wrapper also passed result-count, transport-isolation and runtime-warning
  checks. The selected suites cover the new submission matrix, converter,
  UIKit text-field bridge, answer checker, Review feedback/recovery, lesson
  reading restoration/retry and Extra Study saved-session projection.
- Typed cases cover `shin`, `shinn`, `gen`, `nn`, `kanpai`, `onnna`, `nya`,
  `gakkou` and mixed kana with pending `n`, in hiragana and katakana.
  Paste cases cover uppercase, mixed kana, finalized kana and repeated `n`.
- Correct and incorrect readings, meaning preservation, unfinished clusters,
  meaning-in-reading guidance, failed saves, retry, durable history, relaunch
  and Undo are exercised. Lesson and Extra Study tests cover both scripts,
  correct/incorrect answers and restored feedback.
- Two UI tests passed on iPhone 18 Pro Simulator, iOS 27.2: light appearance
  with keyboard Return; dark appearance with Accessibility Medium text and
  the Submit button. Both assert editable `ほn`, Correct feedback containing
  `ほん`, and Undo returning to an empty reading prompt.
- Hands-on Device-panel inspection confirmed reading submission, correction
  recovery and Undo using the same synthetic Book fixture.
- All study checks used isolated synthetic state with external transport denied.
  No live account study operation was performed.

Focused native command: `apps/ios/Scripts/test-unit.sh` with explicit
`-only-testing:WaniKaniTests/...` selectors and unit/UI minima of 40/0.
UI command: `apps/ios/Scripts/test.sh
-only-testing:WaniKaniUITests/ReadingSubmissionUITests`, minima 0/2.
Both used one owned Simulator and reusable DerivedData.

The full suite, VoiceOver, landscape and physical-phone study submission were
not exercised. Website documentation was read; rendered website comparison was
unavailable because Computer Use returned "The browser access host is unavailable".

## Synthetic UI captures

| Light, keyboard Return | Dark, larger text, Submit |
| --- | --- |
| ![Correct feedback showing ほん in light appearance](light.png) | ![Correct feedback showing ほん with larger text in dark appearance](dark-large.png) |
