# Review history visibility and readability

Scope: REVIEW-015 session history and REVIEW-027 accessibility. The bounded visibility/readability repair passes the checks below; both whole requirements remain partial. No requirement verdict is promoted.

## Source and safety

Candidate: `7aa3cefded8d1b714465701052ca7f9bc554ed1f`, based on `3378bb968b6af3dcd73e730fcc4fbc6b8e491bc0`. The patch keeps completed local history visible, uses the theme's readable secondary text, and removes the redundant custom disclosure indicator. Completion permits saved-snapshot navigation only. Repository reads, enrichment, audio and writes retain the original closed presentation-effect policy. Cooldown rows are unchanged and are not accepted by this repair.

All interactions use synthetic fixtures on the owned iPhone 17 Simulator, iOS26.0.1, build23A8464. No live lesson/review, owner credential, private endpoint or account mutation is used. Fixture arguments and all three process environment fields are checked after launch. Raw logs and result bundles remain in the ignored `.local/project-ops/review-history-readability` directory.

## Official website observation

Computer Use in Helium, September15 2026, 00:20–00:21UTC: [official Last Answers guide](https://knowledge.wanikani.com/wanikani/review-buttons/#last-answers). This is a public rendered guide, not an authenticated live Review session. The visible illustration groups colored subject cards beneath the answer bar. Cards show subject characters, submitted meanings/readings, correct/incorrect marks and SRS outcomes. The text describes opening Last Answers with a checkmark and following an item to its subject page.

The native adaptation uses a vertically scrolling sheet and native detail navigation rather than a browser card strip and a new tab. It must retain answers, correctness, SRS information and subject identity. The guide does not prove a live completed-session or local-save-error state. Live mutation-dependent behavior is implemented and fixture-verified only; live mutation is intentionally not performed. The browser image was inspected inline through Computer Use; its native-app screenshot interface did not provide a file-save operation, so this URL/timestamp/structure observation is the durable website reference.

Final sequential comparison: the same rendered guide was inspected again at00:37UTC after the native walkthrough. The repaired native rows preserve submitted answers, distinct correctness symbols, SRS transition text and item navigation. Larger text wraps rather than truncates, and the sheet uses one native disclosure indicator. Differences remain: native history lists individual attempts instead of the guide's grouped subject cards, and does not reproduce the subject-type color strip. Full grouped/paired history and hydrated completed-subject details are not certified; the repaired completion path displays retained subject data without reopening effects. This is not a complete visual parity verdict.

## Before evidence

The [previous recovery packet](../review-save-recovery-2026-09-14/README.md) capture11 shows faint answer/pending-SRS information and duplicate chevrons. A focused guarded baseline test then failed its contrast audit with “Contrast nearly passed”; the issue attachment did not identify a unique text child. Its screenshot independently matches those visual findings.

After the styling change, the focused test exposed a separate completion failure. Manual reproduction at00:18–00:20UTC used the style-only uncommitted baseline, dylib SHA256 `eddf6f5c2a53520025eb4040a48e835d4eb9b5c5f71fbecc4e407bdc5d08f1e0`: Today → Reviews; tap software keys `speech` → Return; observe Correct; tap Next; observe Reviews cleared with1answer/1correct/1item; open Last Answers. The [sheet was blank](REVIEW-015-00-before-completed-empty.png). The underlying cause was a false choice between effects-enabled history and cooldown history after normal completion disabled effects.

## Automated checks

| Check | Result | Source/result evidence |
| --- | --- | --- |
| Original guarded contrast baseline |1failed,0passed,0skipped;32.965s | `history-guarded-before.xcresult`; original focused history method; actual fixture launch fields verified |
| Intermediate style-only execution |1failed after completion;45.191s | `history-after.xcresult`; runner used older launch arguments/line offsets, so not accepted as guarded-launch evidence; manual reproduction independently established the defect |
| Final pending/completed history journey |1passed,0failed,0skipped;47.713889956s; completed00:21:38UTC | `history-completion-after.xcresult`; `test_reviewsLastAnswersFixture_pendingAndCompletedHistoryRemainReadableAndOpenDetails`; candidate-equivalent source |

The final focused test opens pending history, checks its SRS explanation, dismisses it, explicitly advances to completion, opens committed history, checks the SRS transition and opens native details. Both history states pass the unfiltered selected accessibility audits: contrast, hit region, sufficient element description, clipped text and trait. This is automated evidence, not manual interaction or spoken VoiceOver. The actual app process had explicit fixture/authenticated arguments, `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, and a unique run namespace.

Full quiet build/test outputs and result summary/tree/activity records were read. An earlier run was deliberately stopped when its legacy factory omitted the explicit deny-all environment field; architecture still selected the hermetic fixture boundary, but that run is not acceptance. No test tolerance or audit filter was weakened. Existing closed-policy and mid-fetch revocation tests were inspected, not rerun or included in new pass totals. No full suite was run for this bounded view repair.

## Manual committed-candidate log

Every row below uses candidate `7aa3cefded8d1b714465701052ca7f9bc554ed1f`, the owned iPhone17/iOS26.0.1 Simulator, and the public guide comparison above. Dates are September15 2026 UTC. All rows map to REVIEW-015/027. They are manual Computer Use/Simulator interactions, not XCUITest screenshots.

The committed `StrictFixtureAudit` app build passed (exit0, complete quiet output empty), then was installed. Built and installed dylib SHA256 both equal `fb7913e6940958ced7321474469a93c48abd5854749c1ccc829002b7f40b561e`. This build is separate from the focused test instrumented artifact, SHA256 `801207445fe1207ea7aa64da519aa570bcab54356d3cd09e6247cf602aac83f5`; both use the candidate source. No clean build or full suite is claimed.

Default partition `canonical-history-manual-default-20260915`, PID31630, and larger-text partition `canonical-history-manual-axm-20260915`, PID32950, both used explicit fixture/authenticated arguments, `-UITestScenario activeMidLevel`, and all three verified isolation environment fields. The larger-text launch adds `UICTContentSizeCategoryAccessibilityM`; Default uses `UICTContentSizeCategoryL`. Current data-container resolution and both violation-marker checks were repeated after install at00:37UTC; both markers were absent. The earlier check against the previous installation's data path was not used as final evidence.

| State | UTC | Appearance/text | Exact navigation and controls | Expected and observed result | Screenshot |
| --- | --- | --- | --- | --- | --- |
| Empty history |00:28 |Light/Default |Today → Reviews → toolbar checkmark before answering; swipe sheet down. |“No attempts yet.” appears; dismissal restores the same question. Empty-message contrast was not included in the new audit and remains unverified. A first-use Simulator keyboard tip then appeared; Continue dismissed it. |[01](REVIEW-015-01-light-default-empty.png) |
| Pending correct attempt |00:29 |Light/Default |Visible software keys `speech` → Return; observe Correct; open Last Answers. |One correct Speech meaning row, full pending-SRS explanation and one disclosure. |[02](REVIEW-015-02-light-default-pending.png) |
| Pending appearance |00:29 |Dark/Default |Switch Simulator appearance while history stays open. |Same answer and pending information remain readable; no content loss. |[03](REVIEW-015-03-dark-default-pending.png) |
| Pending details |00:29–00:30 |Dark/Default |Tap history row; inspect meaning/mnemonic; Back; swipe history down. |Native Speech details open. Back/history dismissal restores unchanged Correct feedback and explicit Next. |[04](REVIEW-015-04-dark-default-pending-details.png) |
| Completed history |00:30 |Dark/Default |Tap Next; observe Reviews cleared1answer/1correct/1item; open Last Answers. |One retained row now shows Apprentice I → Apprentice II instead of a blank sheet. |[05](REVIEW-015-05-dark-default-completed.png) |
| Completed appearance |00:30 |Light/Default |Switch appearance with completed history open. |Same committed information remains visible and readable. |[06](REVIEW-015-06-light-default-completed.png) |
| Completed snapshot details |00:30–00:31 |Light/Default |Tap row; collapse Details; inspect collapsed state; expand; Back. |Meaning/mnemonic render from the stored snapshot. Details disclosure works. Study-material actions are absent with effects closed. |[07](REVIEW-015-07-light-default-completed-details.png) |
| Incorrect pending attempt |00:32 |Light/Accessibility Medium |Fresh larger-text partition; Today → Reviews; visible keys `tree` → Return; observe Incorrect/Correct:Speech; open history. |One incorrect row, red cross, full pending explanation wrapping to two lines without clipping. |[08](REVIEW-015-08-light-axm-incorrect-pending.png) |
| Incorrect pending appearance |00:32 |Dark/Accessibility Medium |Switch appearance with history open. |Same incorrect answer/feedback and full wrapped explanation remain readable. |[09](REVIEW-015-09-dark-axm-incorrect-pending.png) |
| Larger pending details |00:32–00:33 |Dark/Accessibility Medium |Tap row; inspect details; swipe through content; Back; dismiss history. |Meaning/mnemonic and fixture study-material controls fit. Scroll reaches the content boundary; no clipped final control. Dismissal restores unchanged Incorrect feedback. No note/synonym action was submitted. |[10](REVIEW-015-10-dark-axm-pending-details.png) |
| Larger completed history |00:33–00:34 |Dark/Accessibility Medium |Next requeues Speech; visible keys `speech` → Return; observe Correct; Next; observe2answers/1correct/1incorrect/1item; open history. |Two attempts remain in newest-first order, with distinct correctness symbols and full wrapping transition text. The transition is the deterministic fixture response, not validation of live SRS calculation. |[11](REVIEW-015-11-dark-axm-completed.png) |
| Larger completed appearance |00:34 |Light/Accessibility Medium |Switch appearance with the two rows visible. |Both attempts remain readable, with no clipped answer/SRS text or duplicate disclosure. |[12](REVIEW-015-12-light-axm-completed.png) |
| Landscape history |00:34–00:35 |Light/Accessibility Medium, Landscape Left |Device → Orientation → Landscape Left. |Both completed rows fit the wider sheet and preserve answer/correctness/SRS information. |[13](REVIEW-015-13-light-axm-landscape-history.png) |
| Landscape snapshot details |00:35 |Light/Accessibility Medium, Landscape Left |Tap the correct history row. |Native meaning/mnemonic fit and remain readable; no extra effect-dependent controls appear. |[14](REVIEW-015-14-light-axm-landscape-details.png) |
| Reverse rotation details |00:35–00:36 |Dark/Accessibility Medium, Landscape Right |Switch appearance; Device → Orientation → Landscape Right. |Same snapshot content remains readable with the opposite safe-area arrangement. |[15](REVIEW-015-15-dark-axm-landscape-right-details.png) |
| Reverse rotation history |00:36 |Dark/Accessibility Medium, Landscape Right |Tap native Back. |Both retained attempts remain visible and readable. |[16](REVIEW-015-16-dark-axm-landscape-right-history.png) |
| Completion restoration |00:36 |Dark/Accessibility Medium, Portrait |Device → Orientation → Portrait; swipe history down. |Same2answer/1correct/1incorrect/1item completion summary returns; no extra attempt or advancement. |[17](REVIEW-015-17-dark-axm-dismissed-completion.png) |

All screenshots are unmodified. Landscape captures preserve the Simulator's raw image orientation. Keyboard entry uses visible software keys; navigation uses native app clicks and direct Simulator touch swipes. One stale host-menu element ID failed without changing app state; refreshing the Simulator app binding exposed the correct menu. No service/device reset was performed.

## Independent review and remaining limits

Independent source review confirmed that completed history passes the unchanged effect policy into details. Complete remains effect-disabled; cooldown pending/reconciliation states and account-effect leases remain unchanged. This supports the safety of local history visibility, not full hydrated detail parity.

Independent evidence review read this complete packet and all18screenshots. It found no material claim, clipping or privacy issue and confirmed the scoped outcomes without promoting either requirement. The repair's manual appearance/large-text/rotation checks and final sequential comparison are complete. Spoken VoiceOver was unavailable in the current Simulator Settings/Features interfaces, as documented in the previous recovery packet; it remains unverified. Empty and cooldown informational styling, grouped meaning/reading history, hydrated completed details, multiple subject types and full Review states remain open. No exclusion is approved. Neither REVIEW-015 nor REVIEW-027 is newly marked verified.
