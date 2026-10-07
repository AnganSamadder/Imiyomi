# Shared active-account fixture acceptance

Scope: TODAY-003/004 and the supporting Review queue contract. This packet follows the preserved September 24 failure. Whole requirements remain partial pending their full route/state audits. No live account is used.

## Acceptance criteria

1. Fresh activeMidLevel Today shows twelve due reviews; its Reviews action opens twelve distinct assignment/subject pairs, IDs10–21, rather than one repeated subject.
2. Completing both halves of one fixture kanji removes only that assignment. Refreshing Today shows eleven; the future forecast remains intact.
3. Same-namespace relaunch restores the exact eleven remaining pairs and the matching Today count. Subject details and responses resolve by assignment, including a nonfirst item.
4. Unknown assignments fail before any mutation record or accepted state. Dedicated single-radical probes preserve Speech51/151 and their one-item behavior.
5. Priority-zero assignment transforms are shared by Dashboard and Reviews. Historical rows without identities cannot be reinterpreted as the first kanji in a multi-item account.

## Observation and execution status

October 6, 2026: the public Reviews widget guide was inspected through rendered Helium Incognito at https://knowledge.wanikani.com/widgets/reviews/. The white article below the cyan knowledge header displays an illustrated Reviews card, due-count badge15 and Start Reviews button. The article explains total due-item count and optional Apprentice priority count. No account prerequisite or live study action. This is an official rendered guide, not an authenticated dashboard. Screenshot inspected inline; no durable browser screenshot export is available through the documented native control API, so the written observation is retained. Independent post-implementation comparison at11:17 EDT is in [the QA packet](qa/README.md).

## Product and isolation boundary

Manually exercised product: `3b14253605f851c04cbffc30fcef9d7cb739b58b`, branch `fix/fixture-account-review-coherence`. Existing owned device `67109B9F-D2FE-42FD-83E0-92AAE86306DD`: iPhone 17, iOS 26.0.1 / 23A8464, portrait. The old device, worktrees and retained fixture namespaces were preserved; no erasure or shared-service reset.

Fresh synthetic namespace: `account-coherence-manual-20261006`, without a reset selector. Every manual launch supplied `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario activeMidLevel`. Actual processes10957,12188,12446 were separately inspected: `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, and the expected run namespace. Default text used `UICTContentSizeCategoryL`; larger text used `UICTContentSizeCategoryAccessibilityM`. Built and installed debug dylib SHA256 matched: `147b04e0a6c160d616092dfbe7b0c9243130b395d68842d752de5f558d0df98d`.

These are local fixture submissions, not live-account writes. No real credentials, authenticated website pages, or owner study actions were used.

## Manual Simulator log

Interaction was through Computer Use of Simulator, not XCUITest. PNGs were captured immediately afterward with Simulator screenshot capture. Times below are capture times, Eastern Daylight Time on October6; preceding taps are part of that state's sequence. All rows use the product/device/fixture above and the official Reviews widget guide observation above. Accessibility notes are inspected labels and layout, not spoken VoiceOver passes.

| IDs / capture time | Exact navigation and controls | Expected / observed | Appearance, evidence, accessibility |
| --- | --- | --- | --- |
| TODAY-003,11:05:51 | Launch; inspect Today cards and forecast | Twelve available reviews /12 shown, alongside3 lessons | Light/Default; [01](TODAY-003-01-active-light-default.png). Metric buttons exposed through accessibility. |
| TODAY-004,11:06:31 | Click Reviews metric | Corresponding multi-item queue /部 Kanji Meaning opened,24 prompt halves remaining | Light/Default; [02](TODAY-004-02-review-questions-light-default.png). Legacy badge says24 left, ambiguous unit; REVIEW-016 remains open. |
| TODAY-003/004,11:09:13 | Meaning field→part→Submit→Correct; Details→inspect Part and alternatives→Next; Reading field→bu→ブ→Submit→Correct→Next; tap Today tab; Refresh | Accept only部; next屋; Today decrements once /11 shown before and after Refresh; future forecast groups remain visible | Light/Default; [03](TODAY-003-03-accepted-eleven-light-default.png). Both explicit Submit controls exercised; subject detail inspected. |
| TODAY-004,11:10:04 | Terminate/relaunch same namespace; inspect Today11; click Reviews metric | Accepted item absent, next exact subject retained /屋 Kanji Meaning,22 prompt halves | Light/Default; [04](TODAY-004-04-restored-next-subject-light-default.png). Navigation restores the remaining queue rather than reseeding accepted部. |
| TODAY-004,11:10:35 | Switch Simulator appearance Dark; click meaning field; type roof; show software keyboard with Cmd+K; do not Submit | Editable ungraded draft and reachable Submit /roof retained, Submit visible above keyboard | Dark/Default; [05](TODAY-004-05-draft-keyboard-dark-default.png). No second review accepted. |
| TODAY-003,11:11:35 | Terminate/relaunch same namespace with Accessibility Medium; inspect Today | Eleven remains at larger text /11 and wrapped card labels shown | Dark/Accessibility Medium; [06](TODAY-003-06-restored-dark-accessibility-medium.png). More scrolling required; no sampled card text clipping. |
| TODAY-004,11:12:07 | Click Reviews metric after larger-text relaunch; inspect field/keyboard | Same屋 and ungraded roof draft /retained,22 prompt halves; Submit still reachable | Dark/Accessibility Medium; [07](TODAY-004-07-retained-draft-dark-accessibility-medium.png). Keyboard/focus inspected; no Submit. |

Observed result: the bounded fresh→one accepted item→refresh→relaunch journey passes. Manual interaction does not prove the complete twelve-item identity set; the focused contract test checks that set separately. [Independent QA](qa/README.md) confirms history/detail navigation, Refresh11, tab/draft retention, and final rendered-guide comparison. Its baseline None diagram remains failure evidence, not a final pitch pass.

## Focused automated evidence

Local retained result paths are repository-relative and ignored; raw diagnostics are not committed. Complete quiet outputs, summaries and test trees were read.

- Preserved September24 regression at `7f3ce457`: intentionally failed Today/Review pairing/count assertions; see the preceding account-coherence failure packet. Not relabeled as a pass.
- `.local/project-ops/account-coherence-green-20261006.xcresult`: Failed,3 passed/2 failed/0 skipped; finished14:59:28.953 UTC (10:59:28.953 EDT). Despite its filename this is failed evidence. Two root-reconstruction tests trapped at the duplicate in-process admission registry, before their relaunch assertions. Tests now call the existing `prepareFixtureProcessRelaunch(runID:)` helper; it clears admission bookkeeping, not persistent fixture state. No production guard was weakened.
- `.local/project-ops/account-coherence-final-20261006.xcresult`: Passed,7 passed/0 failed/0 skipped/0 expected failures; started15:02:10.458 UTC, finished15:03:07.935 UTC. `WaniKani-LocalLegacyAudit`, StrictFixtureAudit, selected integration tests only, parallel testing disabled. Source blobs match committed product `3b142536`.
- `.local/project-ops/account-coherence-committed-build-20261006.log`: committed incremental build exit0, empty quiet output. Not a fresh clean build/full suite.

Selected passing tests:

1. `HermeticFixtureRootAdmissionTests/strictHostIsFixtureBeforeExplicitRuntimeConstruction()`.
2. `RootFactoryScenarioIsolationTests/strictHostAdmitsOnlyTheActualFixtureRootGraph()` — actual construction/exercise of31 root surfaces, not empty-ledger inference.
3. `activeAccountDashboardAndReviewsShareDueAssignments()` — exact twelve pairs, one acceptance, eleven after same-namespace reconstruction, future forecast timing/counts retained.
4. `activeAccountPriorityZeroSelectorKeepsReviewStagesCoherent()` — assignment/subject/stage triples match after priority transform.
5. `legacyPendingReviewRequiresUnambiguousFixtureIdentity()` — identity-less historical row rejected for multi-item fixture, restored for explicit single-radical probe.
6. `activeAccountLaterReviewPreservesSubjectIdentity()` — nonfirst subject detail, response and accepted record resolve to the chosen assignment.
7. `activeAccountRejectsUnknownReviewAssignmentWithoutMutation()` — unknown assignment rejected before mutation recording, including reconstruction.

No current XCUITest pass is claimed for the updated single-radical UI consumers. Their selector-only compatibility changes still require focused neighboring execution.

## Comparison and remaining gates

The official public guide presents due-item count and an action to enter Reviews. Native Today preserves those semantics with a tappable metric card and native tabs rather than browser widget chrome. Review question progress counts prompt halves, not due subjects; the ambiguous24/22 left wording is a separately assigned REVIEW-016 repair. The guide does not expose the authenticated queue or owner-specific forecast, so neither is live-verified here. Website and native comparison is sequential; written observation replaces a website image because documented Helium native control offers no durable screenshot export.

TODAY-003/004 remain **partial**, not fully verified. This packet does not cover all loading/empty/error states, all forecasts, all subject types, full session completion, every appearance/device/orientation, numerical contrast or spoken VoiceOver. High-workload and fault-profile account coherence remain open. At this product boundary, independent QA found synthetic mnemonic/None reading data and a guessed pitch contour; the follow-up below repairs unsupported contour presentation, not official content parity. There are no approved exclusions. Live study mutation was intentionally not performed.

## Follow-up: explicit question units and supported pitch only

IDs: REVIEW-016/017 count semantics; REVIEW-013 accepted-subject detail, supporting SUBJECT-014/017 reading presentation. Neither the entire Subject browser nor a whole inventory item is certified by a Review history detail.

Question wording product `06292746`: committed incremental build exit0; `.local/project-ops/review-progress-units-build-20261006.log` was empty and read completely. Device, namespace and flags match the manual log. Actual16509 larger-text and17401 default-text launch guards were checked1/1/runID. This code changes only the unit wording, not count/requeue/Wrap Up calculations.

| ID / capture time (EDT) | Manual steps and expected / observed | Evidence / outcome |
| --- | --- | --- |
| REVIEW-016,11:22:05 | Install/relaunch retained namespace in Dark/Accessibility Medium; manually tap Today Reviews metric | [08](REVIEW-016-08-questions-dark-accessibility-medium.png): 屋, ungraded roof and22 questions left; longer badge fits. Initial CUA AX and window-coordinate clicks failed; dedicated Simulator tap reached the card. Failed attempts are not interaction passes. |
| REVIEW-016,11:24:11 | Relaunch same namespace with Default text; manually tap Reviews metric | [09](REVIEW-016-09-questions-dark-default.png): same22 questions left and roof, Dark/Default. |
| REVIEW-016,11:24:22 | Switch appearance Light while remaining on current Review | [10](REVIEW-016-10-questions-light-default.png): unit/count/draft retained, Light/Default. No answer submitted. |

Pitch acceptance criteria: absence of enrichment never creates a contour; supplied primary-reading patterns cannot be reused for a secondary/placeholder reading; compatible supplied kana patterns remain available; disclosure/scroll/Back/dismissal preserve the current draft.

Pitch product `a7e41ea0`: `.local/project-ops/pitch-committed-build-20261006.log` exit0, empty quiet output fully read. Subsequent `45107fb7` changes only the test-plan selector, not app code. Built/installed debug dylib SHA256 `a15913ae42feba3399e5979c2aaa2d862021559861d7c111d8656c948ee45695`. Actual20237 Default and21268 Accessibility Medium processes had1/1/exact retained namespace guards. No reset.

| ID / capture time (EDT) | Manual steps and expected / observed | Evidence / outcome |
| --- | --- | --- |
| REVIEW-013,11:34:38 | Light/Default Today→Reviews→Last Answers→accepted部 Reading→Part | [11](REVIEW-013-11-reading-without-guessed-pitch-light-default.png): Part, ブ/へ/None remain source text; no unsupported contours. Before opening history, Wrap Up was toggled on/off; whole-item badge10 appeared while22 questions remained. No grading. |
| REVIEW-013,11:34:48 | Switch same detail to Dark/Default; collapse and reopen Details; swipe up to lower study-material fields; Back and swipe-dismiss history | [12](REVIEW-013-12-reading-without-guessed-pitch-dark-default.png): readings remain plain; disclosure and scrolling work. Return restores 屋/roof/22 questions. No Add Note/Synonym used. |
| REVIEW-013,11:36:14 | Relaunch retained namespace Dark/Accessibility Medium; Today→Reviews→Last Answers→部 Reading; swipe lower content, Back and dismiss | [13](REVIEW-013-13-reading-without-guessed-pitch-dark-accessibility-medium.png): no bogus None graph, labels wrap, lower fields reachable. AX exposes a single None text label rather than N/o/n/e contour letters. Return retains ungraded roof. Spoken VoiceOver not exercised. |

Focused `.local/project-ops/selector-pitch-strict-20261006.xcresult`: Passed,14 methods/42 parameterized executions,0 failures/skips/expected failures; finished15:29:10.095 UTC. Seven selector methods validate28 supported profiles and malformed/missing/duplicate rejection; five pitch methods check missing data, primary-vs-secondary attribution, hira/kata equivalence, placeholders and invalid patterns; two strict actual-host/root gates pass. Complete summary/tree and quiet output read. The earlier `.local/project-ops/selector-pitch-focused-20261006.log` exited65 before any execution because XcodeGen removed an undeclared local scheme. One targeted repair used the declared `WaniKani-StrictFixtureAudit` scheme; that failed attempt is not a test pass or expected red.

Selector root adoption is committed `cfa47c2d`, with source/test registration in project.yml. Independent review found no actionable defect. Invalid root-launch ordering was inspected statically; helper rejection tests are not a malformed Simulator subprocess launch. Shared test-plan unsupported signedOut value was corrected to supported unsigned newUser in `45107fb7`; its main-target neighboring execution is still pending.

Official subject comparison limitation: Helium Incognito opened https://www.wanikani.com/kanji/%E9%83%A8 at approximately11:28 EDT. URL/title matched Part, but the rendered body stayed blank after one Reload and a later full AX/screenshot inspection. No subject labels, readings or content could be observed. Browser settings/extensions/security were not changed. This is **unverified website comparison**, not a matched blank/empty subject state. The public Reviews guide works; it cannot substitute for the Part page. A usable Helium tab was requested from the user while other work continues.

Result: scoped count-unit layout and unsupported-contour suppression pass the recorded manual/focused checks. REVIEW-013/016/017 and SUBJECT-014/017 remain partial. The None placeholder/mnemonics are synthetic fixture data; no official content match, contour algorithm accuracy, supplied-pattern manual state, spoken VoiceOver or complete appearance/state matrix is claimed. Subsequent [single-unit/retry/Wrap Up manual QA](../review-count-units-2026-10-06/README.md) verifies retry restoration and completion totals but finds two defects: already-graded feedback is included in questions left, and Wrap Up returns to Today before advancing the retained feedback. Those findings are not count-semantic passes. Neighboring automated consumers remain pending.

## Technical Analysis

Problem: independent Dashboard and Review seeds produced twelve due kanji versus one Speech radical. Acceptance did not update Dashboard availability.

Repair: explicit typed account entries, per-assignment subject/response lookup, and Dashboard projection from the same fixture acceptance ledger. Single-radical probes are explicit. Focused contracts and the manual journey support this bounded repair, not complete parity. Ending stages retain deterministic fixture behavior rather than claiming official SRS calculations. Sequential relaunch retention is proven; crash-atomic persistence of the pre-existing two-key acceptance ledger is not.
