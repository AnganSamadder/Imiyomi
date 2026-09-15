# Review local-save recovery

REVIEW-039 has current manual evidence for the first atomic-save failure, editable draft, relaunch, retry and explicit advancement. This is scoped revalidation, not complete Review parity. No product code changed. Spoken VoiceOver is blocked on the inspected Simulator runtime; the whole requirement remains partial.

## Technical Analysis

The existing recovery path dismisses input focus when a save fails, preserves the ungraded answer and places Retry Save inside the error card. A deliberate tap restores editing. Successful retry records the answer and shows Correct with Next; it does not advance automatically.

The first attempted run used the wrong scenario selector. `reviewPersistenceFailsOnce` is a `FixtureAccountScenario`, not a legacy `UITestScenario`. The wrong flag silently selected the normal fixture and accepted the answer. That setup error is retained in capture01, not presented as an app recovery failure or pass. The corrected run used `-FixtureAccountScenario reviewPersistenceFailsOnce -UITestScenario activeMidLevel`.

## Source and isolation

All checks used the committed product tree accepted at `9c3bf6b5bfdf8c7fceeeaf30c1d55de5dc7e97d5`, equivalent to product `ab0a67ba` with documentation added. The installed debug-dylib SHA-256 was `bd108bad8db8c513ab865de3f08bf18e6bce5e6712538d7e1a402a5bef670e09`. The compatible accepted build was reused; no fresh build or automated suite ran for this evidence-only revalidation.

Device: isolated iPhone 17 Simulator, iOS 26.0.1, build23A8464. The synthetic active-mid-level data supplied one Speech radical question with an injected first atomic-write failure. Default and Accessibility Medium were explicit launch text-size overrides. Actual processes were checked before interaction for fixture/authenticated arguments, the corrected scenario, UI-testing mode, deny-all networking and the isolated run namespace. The same corrected namespace was reused only for restoration. No network-policy violation marker existed after completion at23:53UTC. No owner account, production credential or live mutation was used.

## Official website comparison

Helium Computer Use observed the public [Reviews widget guide](https://knowledge.wanikani.com/widgets/reviews/) and [Review controls guide](https://knowledge.wanikani.com/wanikani/review-buttons/) at23:42 to23:43UTC on September14,2026. The widget shows a count and Start Reviews action, with optional priority counts. The controls guide groups Wrap Up, Last Answers, Item Info, Kana Chart and Play Audio around the answer bar.

At23:56UTC, after the native walkthrough, Helium rendered the [Last Answers section](https://knowledge.wanikani.com/wanikani/review-buttons/#last-answers). Its illustration shows subject-colored items, entered answers, correctness and SRS results. The guide says history items open subject pages. Sequential comparison with native capture11 confirms the Last Answers label, answer/correctness information and pending-SRS explanation. The native adaptation is a sheet with list rows instead of the browser's horizontal cards. Subject-detail navigation is a separate pending check here.

No live Review session was opened. These public pages do not expose a local-device atomic-save failure. The error/retry interaction is therefore fixture-verified, not live-verified or visually matched to an observed website error. Official transient-state observation remains unavailable without prohibited live actions. Website screenshots were displayed through Computer Use; its native-app API did not expose a durable save operation. URLs, times, visible structure and limitations are retained instead. Mobile website layout was not checked in this slice.

## Manual test log

All times below are UTC on September14,2026. Unless labeled invalid setup, rows use the committed source, device and corrected fixture above. Screenshot numbers map directly to REVIEW-039 filenames in this directory.

| State | Time | Appearance | Navigation and controls exercised | Observed result | Evidence |
| --- | --- | --- | --- | --- | --- |
| Invalid setup, not acceptance | 23:43 to23:45 | Light/Default | Today → Reviews; I/O → Keyboard → Toggle Software Keyboard; visible keys `speech` → Return. | Normal fixture accepted the answer because the selector was wrong. No recovery claim. | [01](REVIEW-039-01-scenario-did-not-fail.png) |
| First local-save failure | 23:46 | Light/Default | Relaunch in a fresh corrected namespace; Today → Reviews; visible keys `speech` → Return. | Keyboard dismissed. Same Speech meaning question, one remaining item, editable draft, complete save error and one Retry Save. No Correct or Next yet. | [02](REVIEW-039-02-light-default-error.png) |
| Error editing | 23:46 | Light/Default | Tap draft; software Backspace then `h`. | Same ungraded `speech`; full error and Retry remain above keyboard. | [03](REVIEW-039-03-light-default-error-edit.png) |
| Error appearance | 23:47 | Dark/Default | Toggle appearance with draft focused. | Same draft/error/retry remain readable in the settled Dark state. | [04](REVIEW-039-04-dark-default-error-edit.png) |
| Error restoration | 23:47 | Dark/Accessibility Medium | Terminate and relaunch with the same namespace and larger text; Today → Reviews. | Draft and failure restore without grading. Keyboard starts dismissed; entire recovery card is visible. | [05](REVIEW-039-05-dark-axm-restored.png) |
| Deliberate recovery scroll | 23:48 | Dark/Accessibility Medium | Tap draft; touch swipe upward through the card. | Keyboard opens; lower message initially extends below it. Deliberate scrolling exposes the full error and Retry together. This is not automatic full-card reveal. | [06](REVIEW-039-06-dark-axm-scrolled-error.png) |
| Larger-text Light | 23:48 | Light/Accessibility Medium | Toggle Light at the same scrolled position. | Draft, complete error and one Retry remain readable above the keys. | [07](REVIEW-039-07-light-axm-scrolled-error.png) |
| Landscape investigation | 23:49 to23:51 | Light/Accessibility Medium, Landscape Left | Select Device → Orientation → Landscape Left. Initial swipes and native-app drag/scroll do not move content. Escape dismisses keys. Map touch coordinates to the tool's portrait coordinate system; swipe, return to draft, show software keyboard again. | Capture08 shows the obscured starting position, not a pass. Corrected touch coordinates move the content. Initial nonmovement was an input-tool limitation, not an established app defect. | [08](REVIEW-039-08-light-axm-landscape-obscured.png) |
| Landscape action reachability | 23:51 to23:52 | Light/Accessibility Medium, Landscape Left | With keys visible, mapped touch swipes scroll past the error into the action position. | Retry Save is fully visible and tappable above the keys. The short viewport requires separate error-reading and action positions; the entire card does not fit at once. | [09](REVIEW-039-09-light-axm-landscape-retry.png) |
| Successful retry | 23:52 | Light/Accessibility Medium | Tap Retry Save once in landscape; select Portrait. | Correct `speech`, one remaining item, Undo and explicit Next. No automatic advancement. | [10](REVIEW-039-10-light-axm-retry-feedback.png) |
| One recorded attempt | 23:52 to23:53 | Light/Accessibility Medium | Tap toolbar checkmark to open Last Answers; inspect row; touch-swipe sheet down. | Exactly one successful Meaning attempt. Pending-SRS explanation is present. Faint secondary information and duplicate disclosure are separate REVIEW-015/027 follow-ups, not a visual pass. | [11](REVIEW-039-11-light-axm-single-history-attempt.png) |
| Explicit advancement | 23:53 | Light/Accessibility Medium | Tap Next after dismissing history. | Reviews cleared: one answer, one correct, zero incorrect, one item. No live submission occurred. | [12](REVIEW-039-12-light-axm-explicit-completion.png) |
| Assistive capability check | 23:54 to23:55 | Simulator Settings | Home → previous Springboard page → Settings. Settings reopened Accessibility. Inspect Vision and other groups; also inspect Simulator Features menu. | No VoiceOver action in either interface. App accessibility tree is empty through Computer Use although Settings/Springboard expose theirs. Spoken VoiceOver and manual semantic traversal remain unverified. No accessibility setting changed. | [13](REVIEW-039-13-simulator-accessibility-limits.png) |

Portrait touch swipes use the device's usual coordinates. For Landscape Left, the successful tool gesture moves along portrait x at fixed y. Final keyboard-visible action checks used `(230,600) → (330,600)` and `(265,610) → (320,610)`. Capture09 proves the resulting action position, not that every failed earlier gesture worked. All captures are unmodified; landscape images retain Simulator orientation.

## Automated and static evidence

No new automated test ran in this evidence-only slice. The focused existing regression is `test_relaunch_fromLocalSaveFailure_restoresDraftAndFailureWithoutInventingAttempt` in `apps/ios/WaniKaniTests/ViewModelTests/ReviewSessionViewModelTests.swift`. It checks restored answering phase, draft and error with no invented attempt or Review submission. Its source was inspected, not rerun or newly certified here. The inherited REVIEW-039 inventory lists earlier unit/integration results under their original checkpoints.

Source inspection confirmed the injected failure in AppContainer's `UITestReviewSessionRepository.persistReviewAnswer`, the correct `FixtureAccountScenario` selector, and ReviewSessionView's draft/error/focus behavior. These inspections are distinct from the manual interactions above. Existing root isolation tests remain recorded in the [native-root packet](../native-root-2026-09-14/README.md); no new isolation-test total is claimed.

Independent evidence review read this complete log and all thirteen screenshots. It found no additional claim or privacy blocker, confirmed the scoped recovery results and retained the two history-row findings. That review does not certify full Review parity.

## Remaining limits

REVIEW-039 remains partial. This slice does not prove every pending-mutation/queue cleanup failure, every device/orientation combination, current full-suite results, or spoken VoiceOver. VoiceOver needs a supported device/runtime with observable assistive interaction. Live mutation stays prohibited; the local failure has no directly observed official error-screen counterpart. No exclusion was requested or approved.

REVIEW-015/027 retain the history-row findings from capture11. The row is enabled, its pending-SRS text explicitly uses tertiary styling, and a custom chevron appears beside the NavigationLink disclosure. Those are separate from the successful local-save recovery and remain open until fixed and rechecked.

No branch protection, CI, account setting, real credential or parked worktree changed. This evidence does not complete the parity goal.
