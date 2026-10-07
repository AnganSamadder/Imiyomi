# Review feedback and Wrap Up boundary acceptance

Scope: REVIEW-016/017. This packet follows the preserved `review-count-units-2026-10-06` manual failure evidence. Whole inventory verdicts remain partial until their remaining states and official comparisons are complete.

## Acceptance criteria

1. Single-radical prompt shows one unanswered question and Wrap Up one remaining review.
2. Incorrect `banana` feedback retains only the one future retry in the question count; Next returns that retry without changing the whole-review count.
3. Correct `Speech` feedback shows zero unanswered questions. One Next accepts the fixture review and returns to Today at the Wrap Up boundary.
4. Reopening Reviews shows completion directly, rather than stale accepted feedback. Same-namespace relaunch retains completion and two-answer/one-item totals.
5. Representative Light/Default, Dark/Default and Dark/Accessibility Medium states preserve readable labels and reachable controls/keyboard. AX inspection and spoken VoiceOver evidence are distinguished.

## Product, device and fixture provenance

Manual observation: October 6, 2026, 12:00–12:04 EDT (16:00–16:04 UTC). Installed committed product `b67530aef11ef36a4440388e12c77346c490e6b5`, dedicated clone `6477733E-EFE8-47A0-B003-E122FE2F4E22`, WaniKani Review Count QA 20261006, iPhone 17, iOS 26.0.1 / 23A8464, portrait. The integration owner built the app; this reviewer installed that bundle only on the clone and independently verified installed `WaniKani.debug.dylib` SHA-256 `57ce6e135250e4f32b9e54d0c6a0bb9bf9efa3fa2ab003e6fedaa63ca523713f`.

Fresh namespace `review-boundary-fixed-manual-20261006`. Both actual processes were inspected before any app interaction: PID 28761 (default text) and PID 29422 (Accessibility Medium). Arguments contained `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario activeMidLevel -FixtureReviewSingleRadical`, plus `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryL` or `UICTContentSizeCategoryAccessibilityM`, respectively. Each actual environment exposed the expected namespace, `WANIKANI_UI_TESTING=1` and `WANIKANI_NETWORK_DENY_ALL=1`. No reset selector. This packet stores no credentials or full process environment.

The explicit single-radical probe is intentionally independent of the seeded Today count; no Today count-change claim is made. Existing namespaces, including the unfinished roof session, remain untouched. Another device was booted by the integration owner's tests; it was not manipulated. Simulator initially selected that other window, so the Window menu was used to select the named QA clone before app interaction.

## Manual log

All interactions below were manual CUA actions except the explicit-UDID Reviews tab tap. Device screenshots were captured immediately after the observed states, not by XCUITest. Each row uses the product, fixture and device above.

| IDs / time (EDT) | Controls and exact sequence | Expected and observed | Evidence / result |
| --- | --- | --- | --- |
| REVIEW-016, 12:00 | Light/Default launch → Today Reviews action → Wrap Up → meaning field `banana` → Submit. | Initial and incorrect-feedback header both show `1 question left`; enabled Wrap Up AX value is `1 review remaining`. Incorrect feedback identifies Speech as correct. | [01](REVIEW-016-01-incorrect-one-light-default.png), captured 12:00:45. Pass: already-graded question no longer inflates retry count. |
| REVIEW-016, 12:00–12:01 | Tap Undo → empty meaning prompt; inspect Last Answers help → no answers yet. Enter `banana` again → Submit → Next. | Undo restores one unanswered question and removes the first attempt from session history. Repeated wrong feedback stays at one, and Next opens one retry. | Inline AX observations, no duplicate capture. Pass for Undo/requeue boundary. |
| REVIEW-016, 12:01 | Switch clone Dark; type `Speech`; Cmd+K until keyboard visibly appears; inspect Submit above keyboard; tap Submit. | Keyboard field and Submit are reachable. Correct feedback shows `0 questions left`, while Wrap Up still has one review pending acceptance. | [02](REVIEW-016-02-correct-zero-dark-default.png), 12:01:45. Pass. Keyboard state inspected inline before grading; capture shows feedback. |
| REVIEW-017, 12:01–12:02 | Tap Next once → Today. Tap Reviews tab at device (131,820). | Completion appears directly, with no stale Correct feedback or extra Next: Reviews cleared; Answers 2, Correct 1, Incorrect 1, Items 1. | [03](REVIEW-017-03-returned-completion-dark-default.png), 12:02:20. Pass for the repaired Wrap Up return boundary. |
| REVIEW-017, 12:02 | Terminate only clone app; relaunch same namespace with Accessibility Medium and verified guards; Today Reviews action. | Same completion and totals restored; no repeated grading or requeued accepted item. | [04](REVIEW-017-04-restored-completion-dark-accessibility-medium.png), 12:02:53. Pass for sequential relaunch retention. |
| REVIEW-017, 12:02–12:03 | Tap Return to Today → Today; open Reviews again → completion; tap Open Extra Study → native sheet; tap Done. | Both destination controls work. Extra Study displays native mode choices and a dismiss control without requiring another review answer. No mode selected or practice started. | [05](REVIEW-017-05-extra-study-destination-dark-accessibility-medium.png), 12:03:26. Destination pass. After Done, immediate AX observation was transitional/empty, so restored completion after this dismissal is not independently credited. |

These steps pass the bounded repair criteria. The extra wrong attempt was undone; the final two-answer total correctly contains only the retained wrong answer and correct retry. No fixture storage was reset or edited to produce the result.

## Post-implementation official comparison

At approximately 12:03–12:04 EDT, selected the existing public [Reviews widget guide](https://knowledge.wanikani.com/widgets/reviews/) in Helium Incognito and inspected rendered content. The cyan knowledge header, white Reviews article and illustrated card with due-item badge and Start Reviews button match the retained earlier reference. Accessible article text distinguishes total due items from optional Apprentice priority items. Native question units and Wrap Up review units preserve this semantic distinction. The native completion summary explicitly distinguishes answers from items.

Helium initially presented an existing signed-in Dashboard tab. No account control was clicked, no screenshot was taken of it, and no account values are retained in this packet. The public guide tab was selected immediately. No live lesson/review, note, setting, Community action or credential operation occurred.

An attempt to reach the tutorial index returned the public [Extra Study guide](https://knowledge.wanikani.com/widgets/extra-study/); its accessible content describes optional practice and retained progress. A subsequent address-field action did not change the page. Neither attempt supplies review-session visual evidence. The Reviews guide screenshot was inspected inline; no documented native CUA export was available, so the URL, timestamp, structure and limitation are recorded here. The live session's feedback/Wrap Up/completion surfaces remain unobserved. No live mutation was attempted to reach them.

## Appearance and accessibility limits

Light/Default incorrect feedback, Dark/Default correct feedback and immediate completion, and Dark/Accessibility Medium restored completion/destination were visually inspected. Text remained readable and tested controls reachable in portrait, with no sampled clipping. This is representative coverage, not every state in every appearance or orientation. Contrast was visually inspected, not measured numerically.

AX exposes explicit question counts, Wrap Up review count, Undo/Next, completion metrics and destination actions. Keyboard visibility and Submit reachability were directly observed in Dark/Default. Spoken VoiceOver remains unverified: no audible observation or supported VoiceOver control was established, and the previous same-runtime menu limitation remains applicable. No host accessibility/security setting was changed.

No automated tests were run during this manual lease. The integration owner separately reports focused automated verification; that report is not recast as manual evidence. Full REVIEW-016/017 verdicts remain partial pending broader required states, live-reference limits and accessibility gates. No new blocking product defect was found in this bounded recheck.

## Capture integrity

Five unmodified 1206×2622 device PNGs were reopened and visually checked after capture. They contain only synthetic study content.

| File | SHA-256 |
| --- | --- |
| REVIEW-016-01-incorrect-one-light-default.png | `83ce3b02967cfb06fa7dd76fde97cfe5eaeae78f41e4a944e2f8a094879c98da` |
| REVIEW-016-02-correct-zero-dark-default.png | `fb64375e5e427b68236e9c5736fc5444753208eff1a1cf9a55ccdae5f65284b5` |
| REVIEW-017-03-returned-completion-dark-default.png | `c08b380e46f0f189951103379eabb20ccf99b61612a2665677cefb71fff72360` |
| REVIEW-017-04-restored-completion-dark-accessibility-medium.png | `f6f32b04db09491e5d810aaaa1e006df431dc4fec602d8e1648667f301cf0904` |
| REVIEW-017-05-extra-study-destination-dark-accessibility-medium.png | `c204ba963aeddbce5c8497e30cb2c7a1e29405c6b07f4c46d34c9c455dc24a18` |

## Technical Analysis

Problem: graded feedback previously counted the current question again, and Wrap Up left accepted feedback in the session when returning to Today.

Result: committed product now shows only unanswered questions during feedback and exposes completion immediately after the accepted Wrap Up boundary. Manual Undo/retry, navigation and same-namespace relaunch verify this bounded result. This commit contains evidence only. The exclusive UI/Simulator/Xcode/Helium lease was released at approximately 16:04 UTC; the clone remained booted with guarded PID 29422 and all namespaces preserved. Nothing was pushed.
