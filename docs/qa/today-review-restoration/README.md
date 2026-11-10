# Today and Review layout restoration

Today uses its original widget defaults and forecast card. Search is a compact icon beside Customize. Subjects and Extra Study are compact links below the first two configured layout items. These links stay outside the configurable groups, including when the Extra Study widget is hidden. Existing saved layouts are not rewritten.

Reviews restores the clock, active Wrap Up count, and checkmark-circle History icons. The added Wrap Up explanation row is removed. History lesson replay, accessible action names and hints, and the larger-text question-count layout remain available. Review serving, grading, answer persistence and Undo are unchanged.

## Source and acceptance

The reference is accepted pre-remediation commit `4771cde`. Production changes are in `1a94fb9`, based on `d7a352e`; later commits repair UI-test scrolling only. Source comparison confirms that Dashboard configuration matches the reference exactly. Other header callers retain their existing appearance through an optional secondary action. Accepted Progress breakdown PR #228 is integrated at `c0ebb45`; all ten restoration-file blobs match the reviewed pre-integration candidate.

Synthetic iPhone SE, iOS 26, portrait captures:

- [Today, light](today-light.png)
- [Today, dark with larger text](today-dark-larger.png)
- [Lower study links, dark with larger text](study-links-dark-larger.png)
- [Review icons, light](reviews-light.png)
- [Active Wrap Up, dark with larger text](reviews-dark-larger.png)

Manual STANDARD Debug acceptance used an isolated synthetic account with denied external transport. Search returned one Room result, opened its definition, and native Back retained the query and result. Subjects and Extra Study opened and dismissed. The original Wrap Up icon changed to a count of ten, History showed an empty attempt list, and cancelling Wrap Up returned to the clock. Search and Customize fit together at larger text, and the lower links remained reachable by scrolling. No live study, account, synonym or Community writes were performed.

## Automated verification

- The restored-default regression first failed on the previous order, then passed with the implementation.
- Native unit GREEN02: 13 XCTest methods passed, including configuration compatibility, fresh defaults, forecast presentation, explicit Reset, and failed-save retry. Focused minima were 13 unit / 0 UI; result, denied-transport and runtime-warning guards passed.
- UI10-SE at `ee99c9b`: three UI methods passed, with focused minima 0 unit / 3 UI and all wrapper guards. These cover light and Accessibility XXXL Today tool navigation/draft retention, plus largest-text header and lesson controls.
- Integration11-SE at `c0ebb45`: four UI methods passed after integrating accepted main, focused minima 0 unit / 4 UI, with all wrapper guards. These cover normal/dark headers, the largest-text journey, review draft/prompt/count across Wrap Up, History and relaunch, and wrong feedback with Undo. Combined with UI10, six distinct UI methods passed; the largest-text header method was repeated at integration.
- STANDARD Debug Simulator builds 08 and 12 passed. Build12 at `c0ebb45` was installed in place on the isolated Simulator, freshly launched under denied transport, and Today/Review were visually checked again. The final light captures use build12; dark/larger captures use build08 with identical restoration production files.
- Changed-line SwiftLint and adaptive foreground audit passed for 10 Swift files. Independent actual-diff review found no actionable defect.

Historical visual references are [the large shortcut row](../today-learning-tools/light.png), [text toolbar actions](../review-action-clarity/toolbar-after-light.png), and [the original icon toolbar](../review-action-clarity/toolbar-before-light.png). These reference captures predate this restoration.

Earlier attempts are retained as failure evidence: the original Simulator failed before any UI test entered because its accessibility service did not load. On the isolated SE, the UI tests exposed obsolete lazy-result and reopened-screen scrolling assumptions. Long AX forecast/Progress coverage text also required larger bounded scrolling budgets. Those helpers were repaired without changing production Search or removing route, result, draft, prompt, count, practice-retention, relaunch or Undo assertions.

These are focused checks. They do not establish a broad-suite pass, spoken VoiceOver, landscape, iPad, physical notification behavior or phone performance. Physical installation is recorded separately after merge.
