# Focused keyboard checks

Source `062ad9bd312516c2b13f771b4d88c844778f3127`; October 8, 2026.
`WaniKani-StrictFixtureAudit`, StrictFixtureAudit configuration, owned iPhone 17
Simulator 67109B9F-D2FE-42FD-83E0-92AAE86306DD, iOS 26.0.1/23A8464.
Default-deny fixture environment; run namespace `lesson-keyboard-focused-20261008-0449`.
Serial testing, jobs 2, compatible DerivedData; no XCUITest or full-suite run.

First invocation used the wrong only-testing target `WaniKaniTests`. Exit 70,
zero tests: [complete log](automated/focused01.log),
[unknown/zero summary](automated/focused01-summary.json). This is an admission
failure, not a behavior RED. One targeted correction selected the existing class
in the strict scheme (8d7bc1db), regenerated with XcodeGen and used the actual target.

Rerun selected `WaniKaniIntegrationTests/RomajiTextFieldCompositionTests`.
Job 32781 exited 0; 04:49:22.370–04:51:10.184 UTC, observer 23.702 seconds.
Three methods/three executions passed; zero failed, skipped or expected failures:

- keyboardEdit_pendingNSelectionAndUnicodeCaret_stayAtomic, 0.078742 s.
- keyboardReturn_pendingNAndMeaning_useUnchangedSubmissionBoundary, 0.003094 s.
- longDraft_keepsNativeEditorWithinAvailableWidth, 0.034143 s.

Exact retained outputs: [complete log](automated/focused02.log),
[summary](automated/focused02-summary.json), [complete test tree](automated/focused02-tests.json).
The complete outputs were read, not just the exit status. Local original xcresults
remain under ignored `.local/project-ops/lesson-keyboard-diagnosis-20261008/`.
The test build supplied the exact installed candidate used in the
[manual walkthrough](manual-postfix-result.md).

## Technical Analysis

These existing meaningful tests protect Unicode/caret composition, pending-n and
Return submission boundaries, and editor width. They do not prove the rendered Go
label, accessory dismissal, final Lesson feedback layout, website parity or spoken
VoiceOver. Manual evidence separately covers sampled Go and feedback behavior;
remaining gates stay unverified. No new static-label test was added.
